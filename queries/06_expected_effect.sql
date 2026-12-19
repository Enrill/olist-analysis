USE olist;

-- 1-1. 낮은 리뷰를 배송 결과별로 나누기 (리뷰 있는 전체 주문 기준)
SELECT CASE
         WHEN o.order_status <> 'delivered'
           OR o.order_delivered_customer_date IS NULL THEN '3) not_delivered'
         WHEN DATEDIFF(o.order_delivered_customer_date,
                       o.order_estimated_delivery_date) >= 1 THEN '2) late'
         ELSE '1) on_time'
       END AS grp,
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

-- 1-2. 미배송 그룹은 어떤 상태인가
SELECT o.order_status,
       COUNT(*)                                  AS n_orders,
       ROUND(AVG(r.review_score <= 2) * 100, 1)  AS low_pct
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
WHERE o.order_status <> 'delivered'
   OR o.order_delivered_customer_date IS NULL
GROUP BY o.order_status
ORDER BY n_orders DESC;

-- 2-1. shipped 주문은 '멈춘' 것인가, 데이터가 끝날 때 아직 배송 중이었나?
--      예정 배송일이 데이터 마지막 도착일보다 이전이면 → 이미 늦었는데 도착 기록이 없는 것

SELECT COUNT(*)                                          AS n_shipped,
       SUM(o.order_estimated_delivery_date < m.last_date) AS past_estimate,
       MIN(DATE(o.order_purchase_timestamp))              AS first_purchase,
       MAX(DATE(o.order_purchase_timestamp))              AS last_purchase
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
CROSS JOIN (SELECT MAX(order_delivered_customer_date) AS last_date FROM orders) m
WHERE o.order_status = 'shipped';

-- 2-2. 기대 효과(추정): 지연 주문의 낮은 리뷰 비율을 정시 수준으로 바꾸면 전체가 몇 %가 되나
WITH lim AS (
    SELECT order_id, MAX(shipping_limit_date) AS limit_date
    FROM order_items
    GROUP BY order_id
),
base AS (
    SELECT CASE
             WHEN o.order_status <> 'delivered'
               OR o.order_delivered_customer_date IS NULL THEN '3) not_delivered'
             WHEN DATEDIFF(o.order_delivered_customer_date,
                           o.order_estimated_delivery_date) >= 1
               THEN IF(COALESCE(o.order_delivered_carrier_date > l.limit_date, 0),
                       '2b) late_seller', '2a) late_carrier')
             ELSE '1) on_time'
           END AS grp,
           r.review_score <= 2 AS low
    FROM orders o
    JOIN order_review_latest r ON o.order_id = r.order_id
    LEFT JOIN lim l            ON o.order_id = l.order_id
),
g AS (
    SELECT grp, COUNT(*) AS n, SUM(low) AS n_low
    FROM base
    GROUP BY grp
),
ot AS (
    SELECT n_low / n AS rate FROM g WHERE grp = '1) on_time'
)
SELECT ROUND(SUM(g.n_low) * 100.0 / SUM(g.n), 2) AS now_pct,
       ROUND((SUM(g.n_low)
              - SUM(CASE WHEN g.grp LIKE '2%' THEN g.n_low - g.n * ot.rate ELSE 0 END))
             * 100.0 / SUM(g.n), 2)               AS if_all_late_fixed,
       ROUND((SUM(g.n_low)
              - SUM(CASE WHEN g.grp = '2a) late_carrier' THEN g.n_low - g.n * ot.rate ELSE 0 END))
             * 100.0 / SUM(g.n), 2)               AS if_carrier_late_fixed
FROM g
CROSS JOIN ot;