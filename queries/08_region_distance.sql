-- 9-1. 판매자와 고객이 같은 주(state)인가, 다른 주인가에 따라 지연·낮은 리뷰가 다른가
--      판매자 1명 주문만 사용 (판매자 위치를 하나로 정할 수 있어야 하므로)
WITH order_seller AS (
    SELECT order_id, MIN(seller_id) AS seller_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT c.customer_state,
           c.customer_state = s.seller_state                         AS same_state,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_purchase_timestamp)                       AS days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1              AS late,
           r.review_score <= 2                                        AS low
    FROM orders o
    JOIN order_seller os       ON o.order_id = os.order_id
    JOIN sellers s             ON os.seller_id = s.seller_id
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
-- SELECT IF(same_state, '1) 같은 주', '2) 다른 주')             AS route,
--        COUNT(*)                                                AS n_orders,
--        ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)      AS order_pct,
--        ROUND(AVG(days), 1)                                     AS avg_days,
--        ROUND(AVG(late) * 100, 1)                               AS late_pct,
--        ROUND(AVG(low) * 100, 1)                                AS low_pct,
--        ROUND(AVG(CASE WHEN late = 0 THEN low END) * 100, 1)    AS low_pct_on_time,
--        ROUND(AVG(CASE WHEN late = 1 THEN low END) * 100, 1)    AS low_pct_late
-- FROM base
-- GROUP BY route
-- ORDER BY route;

-- 9-2. 고객 주(state)별 배송 일수·지연·낮은 리뷰 (주문 500건 이상인 주만)
SELECT customer_state,
       COUNT(*)                          AS n_orders,
       ROUND(AVG(days), 1)               AS avg_days,
       ROUND(AVG(late) * 100, 1)         AS late_pct,
       ROUND(AVG(low) * 100, 1)          AS low_pct
FROM base
GROUP BY customer_state
HAVING COUNT(*) >= 500
ORDER BY late_pct DESC;