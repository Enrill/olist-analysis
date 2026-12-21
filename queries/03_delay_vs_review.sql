USE olist;

-- [질문 3] 지연 배송은 몇 %이고, 지연 주문은 리뷰가 더 낮은가?

-- 3-1. 예정 배송일에 시각이 들어 있는가? (지연을 시각으로 비교할지, 날짜로 비교할지 정하기)
SELECT SUM(TIME(order_estimated_delivery_date) = '00:00:00') AS midnight_rows,
       COUNT(*)                                              AS total_rows
FROM orders;


-- 3-2. 시각으로 비교하면 '지연'인데 날짜로는 '당일 도착'인 주문 (잘못 잡히는 지연)
SELECT COUNT(*)                                AS same_day_but_late_by_time,
       ROUND(AVG(r.review_score <= 2) * 100, 1) AS low_pct
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date > o.order_estimated_delivery_date
  AND DATEDIFF(o.order_delivered_customer_date, o.order_estimated_delivery_date) = 0;


-- 3-3. 정시 vs 지연 (날짜 기준, 하루 이상 늦으면 지연)
--      분모: 배송 완료 · 수령일 있음 · 리뷰 있음
WITH base AS (
    SELECT DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1 AS late,
           r.review_score
    FROM orders o
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT IF(late, '2) 지연', '1) 정시')                     AS grp,
       COUNT(*)                                            AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)  AS pct,
       ROUND(AVG(review_score), 2)                         AS avg_score,
       SUM(review_score <= 2)                              AS n_low,
       ROUND(AVG(review_score <= 2) * 100, 1)              AS low_pct
FROM base
GROUP BY grp
ORDER BY grp;


-- 3-4. 예정일 대비 며칠 일찍/늦게 왔는지 구간별 낮은 리뷰 비율 (늦을수록 나빠지는가)
WITH base AS (
    SELECT DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) AS diff_days,
           r.review_score
    FROM orders o
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT CASE
         WHEN diff_days <= -8 THEN '1) 8일+ 일찍'
         WHEN diff_days <= -1 THEN '2) 1~7일 일찍'
         WHEN diff_days =   0 THEN '3) 당일'
         WHEN diff_days <=  3 THEN '4) 1~3일 늦음'
         WHEN diff_days <=  7 THEN '5) 4~7일 늦음'
         WHEN diff_days <= 14 THEN '6) 8~14일 늦음'
         ELSE                      '7) 15일+ 늦음'
       END                                     AS bucket,
       COUNT(*)                                AS n_orders,
       ROUND(AVG(review_score <= 2) * 100, 1)  AS low_pct
FROM base
GROUP BY bucket
ORDER BY bucket;

-- [질문 3 결론]
-- 예정 배송일은 전부 00:00(날짜만) → 시각 비교 시 당일 도착 1,280건(낮은 리뷰 12.4%)이 지연으로 잘못 잡힘 → DATEDIFF >= 1을 지연으로 정의
-- 배송 완료 95,824건: 정시 89,443(9.3%) vs 지연 6,381(6.7%), 낮은 리뷰 9.3% vs 62.4%, 평균 점수 4.29 vs 2.27
-- 1~3일 늦음 32% → 4~7일 68% → 8일+ 약 80%에서 멈춤. 4일 이상 지연이 고비
-- 낮은 리뷰 12,272건 중 지연 3,983(32.5%), 정시 8,289(67.5%)