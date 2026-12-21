USE olist;

-- [질문 7] 낮은 리뷰를 준 고객은 정말 재구매를 덜 하는가? (분석 전제 확인)
--   고객   = customer_unique_id (customer_id는 주문마다 새로 생겨서 같은 사람을 묶지 못함)
--   재구매 = 첫 주문 날짜와 '다른 날' 주문이 있음 (같은 날 나눠 낸 주문은 재구매로 안 셈)

-- 7-1. customer_id와 customer_unique_id는 얼마나 다른가
SELECT COUNT(DISTINCT customer_id)         AS n_customer_id,
       COUNT(DISTINCT customer_unique_id)  AS n_unique_customers
FROM customers;


-- 7-2. 첫 주문의 리뷰 점수별 재구매율
WITH cust_orders AS (
    SELECT c.customer_unique_id,
           o.order_id,
           o.order_purchase_timestamp AS ts,
           ROW_NUMBER() OVER w        AS rn,
           MAX(o.order_purchase_timestamp)
               OVER (PARTITION BY c.customer_unique_id) AS last_ts
    FROM orders o
    JOIN customers c ON o.customer_id = c.customer_id
    WINDOW w AS (PARTITION BY c.customer_unique_id
                 ORDER BY o.order_purchase_timestamp, o.order_id)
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
         WHEN review_score <= 2 THEN '1) 낮음 (1~2)'
         WHEN review_score = 3  THEN '2) 보통 (3)'
         ELSE                        '3) 높음 (4~5)'
       END                                              AS first_review,
       COUNT(*)                                         AS n_customers,
       SUM(repurchased)                                 AS n_repurchased,
       ROUND(AVG(repurchased) * 100, 2)                 AS repurchase_pct,
       ROUND(AVG(CASE WHEN ts < '2018-03-01'
                      THEN repurchased END) * 100, 2)   AS repurchase_pct_6m
FROM first_orders
GROUP BY first_review
ORDER BY first_review;

-- [질문 7 결론] (분석 전제 확인 → 목적 수정)
-- customer_id 99,441개 = 주문 수 (주문마다 새로 생김) → 고객은 customer_unique_id 96,096명
-- 첫 주문 리뷰별 재구매율(6개월 이상 관찰): 1~2점 2.24% / 3점 2.51% / 4~5점 3.08%
-- 방향은 맞지만 재구매율 자체가 2~3% → 낮은 리뷰 2.5%p 감소 시 늘어나는 재구매 고객 약 20명
-- → 목적 수정: 재구매 증대가 아니라, 낮은 리뷰를 '고객 경험 개선 신호'로 보고 원인을 찾는다