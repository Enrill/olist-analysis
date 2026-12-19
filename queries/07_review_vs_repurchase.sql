USE olist;

-- 7. 첫 주문의 리뷰 점수별 재구매율
--      고객 = customer_unique_id (customer_id는 주문마다 새로 생겨서 같은 사람을 못 묶음)
--      재구매 = 첫 주문 날짜보다 '다른 날' 주문이 있음 (같은 시각에 나눠 낸 주문은 재구매로 안 셈)
WITH cust_orders AS (
    SELECT c.customer_unique_id,
           o.order_id,
           o.order_purchase_timestamp AS ts,
           ROW_NUMBER() OVER w        AS rn,
           MAX(o.order_purchase_timestamp)
               OVER (PARTITION BY c.customer_unique_id) AS last_ts
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WINDOW w AS (PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp)
),
first_orders AS (
    SELECT co.ts,
           DATE(co.last_ts) > DATE(co.ts) AS repurchased,
           r.review_score
    FROM cust_orders co
    JOIN order_review_latest r ON co.order_id = r.order_id
    WHERE co.rn = 1
)
SELECT CASE
         WHEN review_score <= 2 THEN '1) low (1~2)'
         WHEN review_score = 3  THEN '2) mid (3)'
         ELSE                        '3) high (4~5)'
       END                                   AS first_review,
       COUNT(*)                              AS n_customers,
       SUM(repurchased)                      AS n_repurchased,
       ROUND(AVG(repurchased) * 100, 2)      AS repurchase_pct,
       ROUND(AVG(CASE WHEN ts < '2018-03-01'
                      THEN repurchased END) * 100, 2) AS repurchase_pct_6m
FROM first_orders
GROUP BY first_review
ORDER BY first_review;