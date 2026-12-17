USE olist;

-- 지연은 판매자 탓인가, 운송 구간 탓인가?
WITH seller_limit AS (          -- 판매자 1명 주문만, 인계 기한
    SELECT order_id,
           MAX(shipping_limit_date) AS limit_date
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT o.order_id,
           o.order_delivered_carrier_date > s.limit_date AS handoff_late,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1  AS delivery_late,
           r.review_score
    FROM orders o
    JOIN seller_limit s        ON o.order_id = s.order_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_delivered_carrier_date  IS NOT NULL
)
SELECT handoff_late,
       delivery_late,
       COUNT(*)                                  AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1) AS pct,
       ROUND(AVG(review_score <= 2) * 100, 1)    AS low_pct
FROM base
GROUP BY handoff_late, delivery_late
ORDER BY handoff_late, delivery_late;


-- 낮은 리뷰가 많은 판매자는 지연도 많은가? 그 지연은 어느 쪽인가?

-- (0) 확인 질문: shipping_limit_date에 시간이 들어 있는가
SELECT SUM(TIME(shipping_limit_date) = '00:00:00') AS midnight_rows,
       COUNT(*)                                     AS total_rows
FROM order_items;

-- (1) 판매자 분위별 지연 유형
WITH seller_limit AS (
    SELECT order_id,
           MIN(seller_id)           AS seller_id,
           MAX(shipping_limit_date) AS limit_date
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
decile AS (
    SELECT seller_id,
           NTILE(10) OVER (ORDER BY low_pct DESC) AS decile
    FROM seller_review_stats
    WHERE n_reviewed >= 30
),
base AS (
    SELECT d.decile,
           o.order_delivered_carrier_date > s.limit_date AS handoff_late,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1  AS delivery_late
    FROM orders o
    JOIN seller_limit s ON o.order_id = s.order_id
    JOIN decile d       ON s.seller_id = d.seller_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_delivered_carrier_date  IS NOT NULL
)
SELECT decile,
       COUNT(*)                                              AS n_orders,
       ROUND(AVG(delivery_late) * 100, 1)                    AS late_pct,
       ROUND(AVG(handoff_late)  * 100, 1)                    AS handoff_late_pct,
       ROUND(AVG(delivery_late AND handoff_late)     * 100, 1) AS late_by_seller_pct,
       ROUND(AVG(delivery_late AND NOT handoff_late) * 100, 1) AS late_by_carrier_pct
FROM base
GROUP BY decile
ORDER BY decile;