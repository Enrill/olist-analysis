USE olist;

-- [질문 9] 지역·상품군·가격으로 나눠도, 같은 판매자 안에서도 지연이면 리뷰가 낮은가? (층화 분석)
--          분모: 배송 완료 · 리뷰 있음. 그룹마다 정시와 지연의 낮은 리뷰 비율을 따로 비교한다

-- 9-1. 카테고리별 (카테고리 1개 주문, 배송 완료 300건 이상 · 지연 30건 이상인 카테고리)
WITH one_cat AS (
    SELECT oi.order_id,
           MIN(COALESCE(t.product_category_name_english,
                        p.product_category_name, 'unknown')) AS category
    FROM order_items oi
    JOIN products p                  ON oi.product_id = p.product_id
    LEFT JOIN category_translation t ON p.product_category_name = t.product_category_name
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT COALESCE(p.product_category_name, 'unknown')) = 1
),
base AS (
    SELECT c.category                                              AS grp,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1          AS late,
           r.review_score <= 2                                     AS low
    FROM orders o
    JOIN one_cat c             ON o.order_id = c.order_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
strata AS (
    SELECT grp,
           COUNT(*)                                    AS n_orders,
           SUM(late)                                   AS n_late,
           AVG(CASE WHEN late = 0 THEN low END) * 100  AS low_on_time,
           AVG(CASE WHEN late = 1 THEN low END) * 100  AS low_late
    FROM base
    GROUP BY grp
    HAVING COUNT(*) >= 300 AND SUM(late) >= 30
)
SELECT grp                              AS category,
       n_orders,
       n_late,
       ROUND(low_on_time, 1)            AS low_on_time,
       ROUND(low_late, 1)               AS low_late,
       ROUND(low_late / low_on_time, 1) AS ratio
FROM strata
ORDER BY ratio;


-- 9-2. 고객 주별 (배송 완료 500건 이상 · 지연 30건 이상인 주)
WITH base AS (
    SELECT c.customer_state                                        AS grp,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1          AS late,
           r.review_score <= 2                                     AS low
    FROM orders o
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
strata AS (
    SELECT grp,
           COUNT(*)                                    AS n_orders,
           SUM(late)                                   AS n_late,
           AVG(CASE WHEN late = 0 THEN low END) * 100  AS low_on_time,
           AVG(CASE WHEN late = 1 THEN low END) * 100  AS low_late
    FROM base
    GROUP BY grp
    HAVING COUNT(*) >= 500 AND SUM(late) >= 30
)
SELECT grp                              AS customer_state,
       n_orders,
       n_late,
       ROUND(low_on_time, 1)            AS low_on_time,
       ROUND(low_late, 1)               AS low_late,
       ROUND(low_late / low_on_time, 1) AS ratio
FROM strata
ORDER BY ratio;


-- 9-3. 주문 금액 4분위별 (1 = 가장 싼 25%)
WITH price AS (
    SELECT order_id,
           SUM(price) AS price
    FROM order_items
    GROUP BY order_id
),
base AS (
    SELECT NTILE(4) OVER (ORDER BY p.price, o.order_id)            AS price_q,
           p.price,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1          AS late,
           r.review_score <= 2                                     AS low
    FROM orders o
    JOIN price p               ON o.order_id = p.order_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT price_q,
       ROUND(MIN(price), 0)                                   AS min_price,
       ROUND(MAX(price), 0)                                   AS max_price,
       COUNT(*)                                               AS n_orders,
       SUM(late)                                              AS n_late,
       ROUND(AVG(CASE WHEN late = 0 THEN low END) * 100, 1)   AS low_on_time,
       ROUND(AVG(CASE WHEN late = 1 THEN low END) * 100, 1)   AS low_late
FROM base
GROUP BY price_q
ORDER BY price_q;


-- 9-4. 같은 판매자 안에서 비교 (판매자 1명 주문, 정시·지연이 각각 10건 이상인 판매자)
--      판매자의 품질 차이를 지우고, 같은 판매자의 정시 주문 vs 지연 주문을 비교한다
WITH single_seller AS (
    SELECT order_id,
           MIN(seller_id) AS seller_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT s.seller_id,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1          AS late,
           r.review_score <= 2                                     AS low
    FROM orders o
    JOIN single_seller s       ON o.order_id = s.order_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
per_seller AS (
    SELECT seller_id,
           SUM(late)                                   AS n_late,
           AVG(CASE WHEN late = 0 THEN low END) * 100  AS low_on_time,
           AVG(CASE WHEN late = 1 THEN low END) * 100  AS low_late
    FROM base
    GROUP BY seller_id
    HAVING SUM(late) >= 10 AND SUM(late = 0) >= 10
)
SELECT COUNT(*)                                                  AS n_sellers,
       SUM(low_late > low_on_time)                               AS n_late_higher,
       ROUND(AVG(low_on_time), 1)                                AS avg_low_on_time,
       ROUND(AVG(low_late), 1)                                   AS avg_low_late,
       ROUND(AVG(low_late - low_on_time), 1)                     AS avg_diff,
       ROUND(SUM((low_late - low_on_time) * n_late) / SUM(n_late), 1) AS weighted_diff
FROM per_seller;

-- [질문 9 결론] 층화 분석: 그룹마다 정시와 지연의 낮은 리뷰 비율을 따로 비교
-- 카테고리 29/29, 고객 주 17/17, 금액 4분위 4/4, 판매자 147/147 모두 지연 쪽이 높음 (5~13배)
-- → 카테고리·지역·가격·판매자 품질로는 지연 효과가 설명되지 않음 (질문 10 회귀와 같은 결론)
-- 사무용 가구는 배수 최저(3.4배) — 정시에도 18.1%로 높아서. RJ는 지연 시 낮은 리뷰 73.1%로 높음