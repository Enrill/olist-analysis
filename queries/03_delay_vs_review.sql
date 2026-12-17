USE olist;

-- 3-1. 지연 여부별 주문 수, 평균 점수, 낮은 리뷰 비율
SELECT CASE
        WHEN DATEDIFF(o.order_delivered_customer_date,
             o.order_estimated_delivery_date) >= 1
        THEN 'late' ELSE 'on_time'
       END AS delivery,
       COUNT(*)                                  AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1) AS pct,
       ROUND(AVG(r.review_score), 2)             AS avg_score,
       ROUND(AVG(r.review_score <= 2) * 100, 1)  AS low_pct
FROM orders o
JOIN order_review_latest r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY delivery;

-- 3-2. 예정일 대비 도착일 차이(일)별 낮은 리뷰 비율
SELECT CASE
         WHEN d <= -8 THEN '1) 8일+ 일찍'
         WHEN d <= -1 THEN '2) 1~7일 일찍'
         WHEN d =  0  THEN '3) 예정일 당일'
         WHEN d <=  3 THEN '4) 1~3일 늦음'
         WHEN d <=  7 THEN '5) 4~7일 늦음'
         WHEN d <= 14 THEN '6) 8~14일 늦음'
         ELSE              '7) 15일+ 늦음'
       END AS gap,
       COUNT(*)                                  AS n_orders,
       ROUND(AVG(review_score), 2)               AS avg_score,
       ROUND(AVG(review_score <= 2) * 100, 1)    AS low_pct,
       SUM(is_late)                              AS n_flagged_late
FROM (
    SELECT DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) AS d,
           o.order_delivered_customer_date > o.order_estimated_delivery_date AS is_late,
           r.review_score
    FROM orders o
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
) t
GROUP BY gap
ORDER BY gap;