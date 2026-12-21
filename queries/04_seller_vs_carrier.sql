USE olist;

-- [질문 4] 지연은 판매자 탓인가, 운송 구간 탓인가?

-- 4-1. 판매자 인계 기한에는 시각이 들어 있는가? (시각으로 비교해도 되는지)
SELECT SUM(TIME(shipping_limit_date) = '00:00:00') AS midnight_rows,
       COUNT(*)                                     AS total_rows
FROM order_items;


-- 4-2. 판매자 인계 × 배송 결과 교차표
--      인계 지연 = 택배사에 넘긴 시각 > 인계 기한(주문 안 상품 중 가장 늦은 기한)
WITH seller_limit AS (
    SELECT order_id,
           MAX(shipping_limit_date) AS limit_date
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT o.order_delivered_carrier_date > s.limit_date AS handoff_late,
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
SELECT IF(handoff_late,  '늦음', '제때')                   AS handoff,
       IF(delivery_late, '지연', '제때')                   AS delivery,
       COUNT(*)                                            AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)  AS pct,
       ROUND(AVG(review_score <= 2) * 100, 1)              AS low_pct
FROM base
GROUP BY handoff_late, delivery_late
ORDER BY handoff_late, delivery_late;


-- 4-3. 판매자가 늦게 넘기면 배송 지연 위험이 얼마나 커지나
WITH seller_limit AS (
    SELECT order_id,
           MAX(shipping_limit_date) AS limit_date
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT o.order_delivered_carrier_date > s.limit_date AS handoff_late,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1  AS delivery_late
    FROM orders o
    JOIN seller_limit s        ON o.order_id = s.order_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
      AND o.order_delivered_carrier_date  IS NOT NULL
)
SELECT IF(handoff_late, '인계 늦음', '인계 제때')  AS handoff,
       COUNT(*)                                     AS n_orders,
       ROUND(AVG(delivery_late) * 100, 1)           AS late_pct
FROM base
GROUP BY handoff_late
ORDER BY handoff_late;


-- 4-4. 낮은 리뷰가 많은 판매자(질문 2의 분위)는 지연도 많은가? 그 지연은 누구 탓인가?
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
           NTILE(10) OVER (ORDER BY low_pct DESC, seller_id) AS decile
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
       COUNT(*)                                                 AS n_orders,
       ROUND(AVG(delivery_late) * 100, 1)                       AS late_pct,
       ROUND(AVG(handoff_late)  * 100, 1)                       AS handoff_late_pct,
       ROUND(AVG(delivery_late AND handoff_late)     * 100, 1)  AS late_by_seller_pct,
       ROUND(AVG(delivery_late AND NOT handoff_late) * 100, 1)  AS late_by_carrier_pct
FROM base
GROUP BY decile
ORDER BY decile;

-- [질문 4 결론]
-- 인계 기한은 시각까지 있음(00:00 행 0건) → 인계 지연 = 택배사 인계 시각 > 주문의 최대 인계 기한
-- 분모: 판매자 1명 · 배송 완료 · 인계일 있음 · 리뷰 있음 94,562건
-- 지연 6,368건 중 운송 구간 72.3%, 판매자 인계 27.7%. 낮은 리뷰는 누구 탓이든 62~63%로 같음
-- 인계가 늦으면 배송 지연 5.4% → 20.6% (약 3.8배)
-- 판매자 탓 지연은 1분위 5.8% vs 10분위 0.6% (약 10배) → 판매자 관리는 1분위에 집중