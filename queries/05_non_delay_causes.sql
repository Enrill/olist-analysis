USE olist;

-- 정시 배송 주문의 카테고리별 낮은 리뷰 비율

WITH one_cat AS (
    SELECT oi.order_id,
           MIN(COALESCE(t.product_category_name_english,
                        p.product_category_name, 'unknown')) AS category
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    LEFT JOIN category_translation t
           ON p.product_category_name = t.product_category_name
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT COALESCE(p.product_category_name, 'unknown')) = 1
)
SELECT c.category,
       COUNT(*)                                AS n_orders,
       ROUND(AVG(r.review_score <= 2) * 100, 1) AS low_pct
FROM orders o
JOIN one_cat c             ON o.order_id = c.order_id
JOIN order_review_latest r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND DATEDIFF(o.order_delivered_customer_date,
               o.order_estimated_delivery_date) < 1
GROUP BY c.category
HAVING COUNT(*) >= 300
ORDER BY low_pct DESC;

-- (1) 정시 배송된 사무용 가구 주문의 판매자별 낮은 리뷰
WITH of_orders AS (
    SELECT oi.order_id,
           MIN(oi.seller_id) AS seller_id
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT oi.seller_id) = 1
       AND SUM(p.product_category_name <> 'moveis_escritorio') = 0
)
SELECT f.seller_id,
       COUNT(*)                                 AS n_orders,
       SUM(r.review_score <= 2)                 AS n_low,
       ROUND(AVG(r.review_score <= 2) * 100, 1) AS low_pct
FROM of_orders f
JOIN orders o              ON f.order_id = o.order_id
JOIN order_review_latest r ON f.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND DATEDIFF(o.order_delivered_customer_date,
               o.order_estimated_delivery_date) < 1
GROUP BY f.seller_id
ORDER BY n_orders DESC
LIMIT 10;

-- (2) 정시 배송인데 낮은 리뷰인 사무용 가구 주문의 코멘트 20개
SELECT r.review_score, rv.review_comment_message
FROM order_items oi
JOIN products p              ON oi.product_id = p.product_id
JOIN orders o                ON oi.order_id = o.order_id
JOIN order_review_latest r   ON oi.order_id = r.order_id
JOIN order_reviews rv        ON r.review_id = rv.review_id
                            AND r.order_id  = rv.order_id
WHERE p.product_category_name = 'moveis_escritorio'
  AND o.order_status = 'delivered'
  AND DATEDIFF(o.order_delivered_customer_date,
               o.order_estimated_delivery_date) < 1
  AND r.review_score <= 2
  AND rv.review_comment_message IS NOT NULL
GROUP BY oi.order_id, r.review_score, rv.review_comment_message
LIMIT 20;