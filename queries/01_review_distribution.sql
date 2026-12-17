USE olist;

SELECT review_score,
       COUNT(*) AS cnt,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1) AS pct
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;

SELECT COUNT(*)
FROM orders;

SELECT COUNT(*)                  AS n_rows,
       COUNT(DISTINCT review_id) AS n_reviews,
       COUNT(DISTINCT order_id)  AS n_orders
FROM order_reviews;

-- 리뷰가 2개 이상인 주문이 몇 건인가
SELECT COUNT(*) AS multi_review_orders
FROM (
    SELECT order_id
    FROM order_reviews
    GROUP BY order_id
    HAVING COUNT(*) > 1
) t;

-- 실제로 보기
SELECT r.*
FROM order_reviews r
JOIN (
    SELECT order_id
    FROM order_reviews
    GROUP BY order_id
    HAVING COUNT(*) > 1
    LIMIT 5
) m ON r.order_id = m.order_id
ORDER BY r.order_id, r.review_creation_date;

-- 같은 review_id가 여러 주문에 붙은 경우
SELECT r.*
FROM order_reviews r
JOIN (
    SELECT review_id
    FROM order_reviews
    GROUP BY review_id
    HAVING COUNT(*) > 1
    LIMIT 3
) d ON r.review_id = d.review_id
ORDER BY r.review_id;

SELECT COUNT(*) AS multi_orders,
       SUM(MIN_s <= 2 AND MAX_s >= 3) AS rule_matters
FROM (
    SELECT order_id,
           MIN(review_score) AS MIN_s,
           MAX(review_score) AS MAX_s
    FROM order_reviews
    GROUP BY order_id
    HAVING COUNT(*) > 1
) t;

-- 가장 최근 리뷰만 남기기

DROP TABLE IF EXISTS order_review_latest;

CREATE TABLE order_review_latest AS
WITH ranked AS (
    SELECT order_id,
           review_id,
           review_score,
           review_creation_date,
           review_answer_timestamp,
           ROW_NUMBER() OVER (
               PARTITION BY order_id
               ORDER BY review_creation_date DESC,
                        review_answer_timestamp DESC,
                        review_id
           ) AS rn
    FROM order_reviews
)
SELECT order_id, review_id, review_score,
       review_creation_date, review_answer_timestamp
FROM ranked
WHERE rn = 1;

ALTER TABLE order_review_latest ADD PRIMARY KEY (order_id);

SELECT COUNT(*)                 AS n_rows,
       COUNT(DISTINCT order_id) AS n_orders,
       ROUND(AVG(review_score <= 2) * 100, 2) AS low_review_pct
FROM order_review_latest;


-- (A) 리뷰 점수 분포 (원본 리뷰 전체 기준)
SELECT review_score,
       COUNT(*) AS cnt,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1) AS pct
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;

-- (B) 주문당 최신 리뷰 1개 기준: 주문 수와 1~2점 비율
SELECT COUNT(*)                 AS n_rows,
       COUNT(DISTINCT order_id) AS n_orders,
       ROUND(AVG(review_score <= 2) * 100, 2) AS low_review_pct
FROM order_review_latest;
