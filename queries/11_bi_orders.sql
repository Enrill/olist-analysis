USE olist;

-- [대시보드용] 주문 1건 = 1행 테이블 (리뷰 없는 주문도 포함)
--   정의는 질문 1~8과 같다. Power BI에서 기간·주·카테고리로 자유롭게 나눠 보려고 집계하지 않고 주문 단위로 둔다.
--   01(order_review_latest)·02(seller_review_stats)를 먼저 실행해야 한다.
--   만든 뒤 python powerbi/export_bi.py 로 powerbi/data/bi_orders.csv 를 내보낸다.

DROP TABLE IF EXISTS bi_orders;

CREATE TABLE bi_orders AS
WITH item AS (                         -- 주문별 판매자 수·카테고리 수·인계 기한
    SELECT oi.order_id,
           COUNT(DISTINCT oi.seller_id)                                   AS n_sellers,
           MIN(oi.seller_id)                                              AS seller_id,
           COUNT(DISTINCT COALESCE(p.product_category_name, 'unknown'))   AS n_cats,
           MIN(COALESCE(t.product_category_name_english,
                        p.product_category_name, 'unknown'))              AS category,
           MAX(oi.shipping_limit_date)                                    AS limit_date,
           COUNT(*)                                                       AS n_items,
           SUM(oi.price)                                                  AS price,
           SUM(oi.freight_value)                                          AS freight
    FROM order_items oi
    JOIN products p                  ON oi.product_id = p.product_id
    LEFT JOIN category_translation t ON p.product_category_name = t.product_category_name
    GROUP BY oi.order_id
),
base AS (
    SELECT o.order_id,
           DATE(o.order_purchase_timestamp)                                  AS purchase_date,
           DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m-01')               AS purchase_month,
           o.order_status,
           (o.order_status = 'delivered'
            AND o.order_delivered_customer_date IS NOT NULL)                 AS delivered,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date)                         AS delay_days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_purchase_timestamp)                              AS delivery_days,
           CASE WHEN i.n_sellers = 1 THEN i.seller_id END                    AS seller_id,
           CASE WHEN i.n_sellers = 1 AND o.order_delivered_carrier_date IS NOT NULL
                THEN o.order_delivered_carrier_date > i.limit_date END       AS handoff_late,
           CASE WHEN i.n_cats = 1 THEN i.category END                        AS category,
           c.customer_state,
           i.n_items,
           i.price,
           i.freight,
           r.review_score
    FROM orders o
    JOIN customers c                ON o.customer_id = c.customer_id
    LEFT JOIN item i                ON o.order_id = i.order_id
    LEFT JOIN order_review_latest r ON o.order_id = r.order_id
)
SELECT b.order_id,
       b.purchase_date,
       b.purchase_month,
       b.order_status,
       CASE WHEN NOT b.delivered      THEN '배송 미완료'
            WHEN b.delay_days >= 1    THEN '지연'
            ELSE                           '정시' END                       AS delivery_group,
       b.delivered + 0                                                     AS delivered,
       CASE WHEN b.delivered THEN b.delay_days >= 1 END                    AS late,
       CASE WHEN b.delivered THEN b.delay_days END                         AS delay_days,
       CASE WHEN b.delivered THEN b.delivery_days END                      AS delivery_days,
       b.seller_id,
       LEFT(b.seller_id, 6)                                                AS seller_short,
       CASE WHEN s.n_reviewed >= 30 THEN 'Y' ELSE 'N' END                  AS seller_30,
       b.handoff_late,
       b.category,
       CASE WHEN b.category IS NOT NULL
             AND COUNT(*) OVER (PARTITION BY b.category) >= 300
            THEN 'Y' ELSE 'N' END                                          AS category_300,
       b.customer_state,
       sl.seller_state,
       b.n_items,
       b.price,
       b.freight,
       b.review_score IS NOT NULL                                          AS has_review,
       b.review_score,
       b.review_score <= 2                                                 AS low
FROM base b
LEFT JOIN seller_review_stats s ON b.seller_id = s.seller_id
LEFT JOIN sellers sl            ON b.seller_id = sl.seller_id;

ALTER TABLE bi_orders ADD PRIMARY KEY (order_id);

-- 검증: 리뷰가 있는 주문 기준으로 질문 6과 같아야 한다 (정시 89,443 · 9.3% / 지연 6,381 · 62.4% / 미완료 2,849 · 78.0%)
SELECT delivery_group,
       COUNT(*)                  AS n_orders,
       ROUND(AVG(low) * 100, 1)  AS low_pct
FROM bi_orders
WHERE has_review = 1
GROUP BY delivery_group
ORDER BY delivery_group;
