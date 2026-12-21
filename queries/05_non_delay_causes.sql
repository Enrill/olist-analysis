USE olist;

-- [질문 5] 지연이 아닌데도 리뷰가 낮은 경우는 무엇 때문인가?

-- 5-1. 정시 배송 주문의 카테고리별 낮은 리뷰 비율
--      카테고리가 1개인 주문만 (리뷰가 주문 단위라 섞이면 귀속 불가), 주문 300건 이상 카테고리만
WITH one_cat AS (
    SELECT oi.order_id,
           MIN(COALESCE(t.product_category_name_english,
                        p.product_category_name, 'unknown')) AS category
    FROM order_items oi
    JOIN products p                  ON oi.product_id = p.product_id
    LEFT JOIN category_translation t ON p.product_category_name = t.product_category_name
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT COALESCE(p.product_category_name, 'unknown')) = 1
)
SELECT c.category,
       COUNT(*)                                 AS n_orders,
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


-- 5-2. 사무용 가구(moveis_escritorio) 정시 배송 주문: 판매자별 주문 수·낮은 리뷰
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
       COUNT(*)                                            AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)  AS order_share,
       SUM(r.review_score <= 2)                            AS n_low,
       ROUND(AVG(r.review_score <= 2) * 100, 1)            AS low_pct
FROM of_orders f
JOIN orders o              ON f.order_id = o.order_id
JOIN order_review_latest r ON f.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND DATEDIFF(o.order_delivered_customer_date,
               o.order_estimated_delivery_date) < 1
GROUP BY f.seller_id
ORDER BY n_orders DESC
LIMIT 10;


-- 5-3. 정시 배송인데 1~2점인 사무용 가구 주문의 코멘트
--      주문 1위 판매자 vs 나머지 판매자로 나눠, 각각 무작위 15개 (RAND(2026): 시드 고정 → 다시 실행해도 같은 표본)
WITH of_orders AS (
    SELECT oi.order_id,
           MIN(oi.seller_id) AS seller_id
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT oi.seller_id) = 1
       AND SUM(p.product_category_name <> 'moveis_escritorio') = 0
),
top_seller AS (
    SELECT seller_id
    FROM of_orders
    GROUP BY seller_id
    ORDER BY COUNT(*) DESC
    LIMIT 1
),
low_comments AS (
    SELECT IF(f.seller_id = (SELECT seller_id FROM top_seller),
              '1) 주문 1위 판매자', '2) 나머지 판매자')  AS seller_grp,
           r.review_score,
           rv.review_comment_message,
           ROW_NUMBER() OVER (
               PARTITION BY f.seller_id = (SELECT seller_id FROM top_seller)
               ORDER BY RAND(2026)
           ) AS rn
    FROM of_orders f
    JOIN orders o              ON f.order_id = o.order_id
    JOIN order_review_latest r ON f.order_id = r.order_id
    JOIN order_reviews rv      ON r.review_id = rv.review_id
                              AND r.order_id  = rv.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND DATEDIFF(o.order_delivered_customer_date,
                   o.order_estimated_delivery_date) < 1
      AND r.review_score <= 2
      AND rv.review_comment_message IS NOT NULL
)
SELECT seller_grp, review_score, review_comment_message
FROM low_comments
WHERE rn <= 15
ORDER BY seller_grp, rn;

-- 5-5. 사무용 가구 정시 배송: 판매자 그룹 × 주문 상품 개수별 낮은 리뷰
WITH of_orders AS (
    SELECT oi.order_id,
           MIN(oi.seller_id)     AS seller_id,
           MAX(oi.order_item_id) AS n_items
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT oi.seller_id) = 1
       AND SUM(p.product_category_name <> 'moveis_escritorio') = 0
)
SELECT IF(f.seller_id = '7c67e1448b00f6e969d365cea6b010ab',
          '1) 주문 1위 판매자', '2) 나머지 판매자')   AS seller_grp,
       IF(f.n_items > 1, '2) 2개 이상', '1) 1개')    AS items,
       COUNT(*)                                      AS n_orders,
       ROUND(AVG(r.review_score <= 2) * 100, 1)      AS low_pct
FROM of_orders f
JOIN orders o              ON f.order_id = o.order_id
JOIN order_review_latest r ON f.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND DATEDIFF(o.order_delivered_customer_date,
               o.order_estimated_delivery_date) < 1
GROUP BY seller_grp, items
ORDER BY seller_grp, items;

-- 5-4. 코멘트가 있는 낮은 리뷰가 그룹별로 몇 건인가 (표본이 전체의 몇 %인지 알기 위해)
WITH of_orders AS (
    SELECT oi.order_id,
           MIN(oi.seller_id) AS seller_id
    FROM order_items oi
    JOIN products p ON oi.product_id = p.product_id
    GROUP BY oi.order_id
    HAVING COUNT(DISTINCT oi.seller_id) = 1
       AND SUM(p.product_category_name <> 'moveis_escritorio') = 0
),
top_seller AS (
    SELECT seller_id FROM of_orders GROUP BY seller_id ORDER BY COUNT(*) DESC LIMIT 1
)
SELECT IF(f.seller_id = (SELECT seller_id FROM top_seller),
          '1) 주문 1위 판매자', '2) 나머지 판매자')  AS seller_grp,
       COUNT(*)                                     AS n_low_with_comment
FROM of_orders f
JOIN orders o              ON f.order_id = o.order_id
JOIN order_review_latest r ON f.order_id = r.order_id
JOIN order_reviews rv      ON r.review_id = rv.review_id
                          AND r.order_id  = rv.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND DATEDIFF(o.order_delivered_customer_date,
               o.order_estimated_delivery_date) < 1
  AND r.review_score <= 2
  AND rv.review_comment_message IS NOT NULL
GROUP BY seller_grp;

-- [질문 5 결론]
-- 정시 배송에서도 카테고리별 낮은 리뷰 3.5~18.1%. 1위 사무용 가구 18.1% (부피 크고 조립하는 상품이 상위권)
-- 사무용 가구: 1위 판매자가 주문의 69.9%, 낮은 리뷰 19.7%. 나머지 판매자도 13.8%로 평균보다 높음 → 판매자 + 카테고리 둘 다
-- 코멘트(판매자 그룹별 무작위 15개, RAND(2026)):
--   1위 판매자 = 일부만 도착·미도착 9/15 → '정시 배송 완료' 기록인데 수량 누락 (분할 배송 또는 출고 누락)
--   나머지     = 품질·파손·조립 불량 7/15 → 조립식 가구의 품질 문제
-- 상품 2개 이상 주문은 낮은 리뷰가 2배 이상 (1위 판매자 15.9% → 34.6%)
-- → 조치: 1위 판매자는 출고 수량 검수·분할 배송 안내, 카테고리 전체는 포장·품질 검수, 공통으로 교환 응대