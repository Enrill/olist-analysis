USE olist;

-- 1-1. 데이터 규모 확인하기

-- 전체 주문 수 : 99441
SELECT COUNT(*) AS n_orders
FROM orders;

-- 리뷰 수 : 99224, 리뷰가 있는 주문 수 : 98673
SELECT COUNT(*) AS n_reviews
	 , COUNT(DISTINCT order_id) AS n_reviewed_orders
FROM order_reviews;

-- 1-2. 주문당 리뷰 수 분포
SELECT n_reviews,
       COUNT(*) AS n_orders
FROM (
    SELECT order_id,
           COUNT(*) AS n_reviews
    FROM order_reviews
    GROUP BY order_id
) AS t
GROUP BY n_reviews
ORDER BY n_reviews;

-- 1-3. 리뷰가 여러 개인 주문 열어보기 -> 1개의 주문에 리뷰 점수가 다른 경우 있음
SELECT r.*
FROM order_reviews AS r
JOIN (
    -- 리뷰 2개 이상인 order_id 5개
    SELECT order_id, COUNT(*) AS n_reviews
    FROM order_reviews
    GROUP BY order_id
    HAVING COUNT(*) >= 2
    LIMIT 5
) m ON r.order_id = m.order_id
ORDER BY r.order_id, r.review_creation_date;

-- 1-4. 주문당 리뷰 1개만 남기는 테이블 만들기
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
               ORDER BY review_answer_timestamp DESC,
					    review_creation_date DESC,
                        review_id
           ) AS rn
    FROM order_reviews
)
SELECT order_id, review_id, review_score,
       review_creation_date, review_answer_timestamp
FROM ranked
WHERE rn = 1;

-- 1-4 확인 ①: 기본키 (주문당 1줄 보장, 중복이 있으면 여기서 오류)
ALTER TABLE order_review_latest ADD PRIMARY KEY (order_id);

SELECT COUNT(*)                 AS n_rows,
       COUNT(DISTINCT order_id) AS n_orders
FROM order_review_latest;


-- 1-4 확인 ②: 어떤 리뷰를 남기느냐에 따라 낮은 리뷰 여부가 바뀌는 주문 수 -> 리뷰 2개 이상인 547개 중 96개 약 17%정도
SELECT COUNT(*)                          AS multi_review_orders,
       SUM(min_score <= 2 AND max_score >= 3) AS rule_matters
FROM (
    SELECT order_id,
           MIN(review_score) AS min_score,
           MAX(review_score) AS max_score
    FROM order_reviews
    GROUP BY order_id
    HAVING COUNT(*) >= 2
) t;

-- 1-5 (A) 점수별 분포 (주문당 최신 리뷰 1개 기준)
SELECT review_score,
       COUNT(*)                                            AS cnt,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)  AS pct
FROM order_review_latest
GROUP BY review_score
ORDER BY review_score;

-- 1-5 (B) 낮은 리뷰(1~2점) 비율
SELECT COUNT(*)                                AS n_orders,
       SUM(review_score <= 2)                  AS n_low,
       ROUND(AVG(review_score <= 2) * 100, 2)  AS low_pct
FROM order_review_latest;

-- [질문 1 결론]
-- 리뷰 99,224줄 → 주문당 최신 리뷰(마지막 응답) 1개 = 98,673건
-- 리뷰 여러 개인 주문 547건(2개 543, 3개 4), 기준에 따라 결과가 바뀌는 주문 96건(전체의 0.1%)
-- 점수 분포 1점 11.5% / 2점 3.2% / 3점 8.2% / 4점 19.3% / 5점 57.8% → 불만은 1점에 몰림
-- 낮은 리뷰(1~2점) 14,494건 = 14.69%