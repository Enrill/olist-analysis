USE olist;

-- [질문 6] 낮은 리뷰는 배송 결과별로 어디서 나오고, 지연을 줄이면 얼마나 줄어드나?
--          분모: 리뷰가 있는 전체 주문 98,673건 (배송 미완료 포함)

-- 6-1. 배송 결과별 주문 비중 · 낮은 리뷰 비율 · 낮은 리뷰 중 비중
SELECT CASE
         WHEN o.order_status <> 'delivered'
           OR o.order_delivered_customer_date IS NULL THEN '3) 배송 미완료'
         WHEN DATEDIFF(o.order_delivered_customer_date,
                       o.order_estimated_delivery_date) >= 1 THEN '2) 지연'
         ELSE '1) 정시'
       END                                                 AS grp,
       COUNT(*)                                            AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)  AS order_pct,
       SUM(r.review_score <= 2)                            AS n_low,
       ROUND(AVG(r.review_score <= 2) * 100, 1)            AS low_pct,
       ROUND(SUM(r.review_score <= 2) * 100.0
             / SUM(SUM(r.review_score <= 2)) OVER (), 1)   AS share_of_low
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
GROUP BY grp
ORDER BY grp;


-- 6-2. 배송 미완료 주문은 어떤 상태에서 멈췄나
SELECT o.order_status,
       COUNT(*)                                  AS n_orders,
       ROUND(AVG(r.review_score <= 2) * 100, 1)  AS low_pct
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
WHERE o.order_status <> 'delivered'
   OR o.order_delivered_customer_date IS NULL
GROUP BY o.order_status
ORDER BY n_orders DESC;


-- 6-3. shipped(배송 중) 주문은 아직 오는 중인가, 이미 늦었는데 기록이 없는 것인가
--      예정 배송일이 데이터의 마지막 도착일보다 앞이면 → 이미 늦었는데 도착 기록 없음
SELECT COUNT(*)                                            AS n_shipped,
       SUM(o.order_estimated_delivery_date < m.last_date)  AS past_estimate,
       MIN(DATE(o.order_purchase_timestamp))               AS first_purchase,
       MAX(DATE(o.order_purchase_timestamp))               AS last_purchase
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
CROSS JOIN (SELECT MAX(order_delivered_customer_date) AS last_date FROM orders) m
WHERE o.order_status = 'shipped';


-- 6-4. 기대 효과 (상한 추정, KPI 아님)
--      지연 주문의 낮은 리뷰 비율이 정시 수준이 된다고 가정하면 전체 낮은 리뷰 비율은?
--      지연을 판매자 인계 탓 / 운송 탓으로 나눠, 운송 탓만 고친 경우와 전부 고친 경우를 계산
WITH lim AS (
    SELECT order_id,
           MAX(shipping_limit_date) AS limit_date
    FROM order_items
    GROUP BY order_id
),
base AS (
    SELECT CASE
             WHEN o.order_status <> 'delivered'
               OR o.order_delivered_customer_date IS NULL THEN '3) 배송 미완료'
             WHEN DATEDIFF(o.order_delivered_customer_date,
                           o.order_estimated_delivery_date) >= 1
               THEN IF(COALESCE(o.order_delivered_carrier_date > l.limit_date, 0),
                       '2b) 지연_판매자', '2a) 지연_운송')
             ELSE '1) 정시'
           END                  AS grp,
           r.review_score <= 2  AS low
    FROM orders o
    JOIN order_review_latest r ON o.order_id = r.order_id
    LEFT JOIN lim l            ON o.order_id = l.order_id
),
g AS (                                       -- 그룹별 주문 수·낮은 리뷰 수
    SELECT grp, COUNT(*) AS n, SUM(low) AS n_low
    FROM base
    GROUP BY grp
),
ot AS (                                      -- 정시 주문의 낮은 리뷰 비율 (바꿔 넣을 값)
    SELECT n_low / n AS rate
    FROM g
    WHERE grp = '1) 정시'
)
SELECT ROUND(SUM(g.n_low) * 100.0 / SUM(g.n), 2)  AS now_pct,
       ROUND((SUM(g.n_low)
              - SUM(CASE WHEN g.grp = '2a) 지연_운송'
                         THEN g.n_low - g.n * ot.rate ELSE 0 END))
             * 100.0 / SUM(g.n), 2)                AS if_carrier_late_fixed,
       ROUND((SUM(g.n_low)
              - SUM(CASE WHEN g.grp LIKE '2%'
                         THEN g.n_low - g.n * ot.rate ELSE 0 END))
             * 100.0 / SUM(g.n), 2)                AS if_all_late_fixed
FROM g
CROSS JOIN ot;

-- [질문 6 결론]
-- 분모: 리뷰가 있는 전체 주문 98,673건
-- 낮은 리뷰 중 비중: 정시 57.2% / 지연 27.5% / 배송 미완료 15.3% (비율은 미완료 78.0% > 지연 62.4% > 정시 9.3%)
-- 미완료 2,849건: 출고 전 멈춤 1,204(품절 595 등, 낮은 리뷰 83~93%), shipped 1,032(전부 예정일 지남, 도착 기록 없음), 취소 605(사유 없음)
-- 기대 효과(상한 추정, KPI 아님): 14.69% → 운송 지연 개선 12.22% → 전체 지연 개선 11.25%
--   운송 개선 효과(-2.47%p)가 판매자 인계 개선(-0.97%p)의 약 2.5배 → 우선순위 근거