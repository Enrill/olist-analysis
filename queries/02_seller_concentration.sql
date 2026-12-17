USE olist;

-- 주문별 판매자 수 분포
SELECT n_sellers,
       COUNT(*) AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct
FROM (
    SELECT order_id,
           COUNT(DISTINCT seller_id) AS n_sellers
    FROM order_items
    GROUP BY order_id
) t
GROUP BY n_sellers
ORDER BY n_sellers;

-- 판매자 1명인 주문만 남기고, 판매자별 리뷰 주문 수·낮은 리뷰 수
DROP TABLE IF EXISTS seller_review_stats;

CREATE TABLE seller_review_stats AS
WITH single_seller AS (
    SELECT order_id,
           MIN(seller_id) AS seller_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
)
SELECT s.seller_id,
       COUNT(*)                    AS n_reviewed,
       SUM(r.review_score <= 2)    AS n_low,
       ROUND(AVG(r.review_score <= 2) * 100, 1) AS low_pct
FROM single_seller s
JOIN order_review_latest r ON s.order_id = r.order_id
GROUP BY s.seller_id;

-- 판매자별 리뷰 수 분포 (기준선 정하기용)
SELECT CASE
         WHEN n_reviewed < 5   THEN '1) 1~4'
         WHEN n_reviewed < 10  THEN '2) 5~9'
         WHEN n_reviewed < 30  THEN '3) 10~29'
         WHEN n_reviewed < 100 THEN '4) 30~99'
         ELSE                       '5) 100+'
       END AS bucket,
       COUNT(*)        AS n_sellers,
       SUM(n_reviewed) AS n_orders
FROM seller_review_stats
GROUP BY bucket
ORDER BY bucket;

-- (1) 30건 이상 판매자의 낮은 리뷰 비율 분포
SELECT COUNT(*)                         AS n_sellers,
       ROUND(SUM(n_low) * 100.0 / SUM(n_reviewed), 1) AS overall_low_pct,
       MIN(low_pct) AS min_pct,
       MAX(low_pct) AS max_pct,
       ROUND(AVG(low_pct), 1)           AS avg_pct
FROM seller_review_stats
WHERE n_reviewed >= 30;

-- (2) 낮은 리뷰 비율 상위 10% 판매자의 몫
WITH ranked AS (
    SELECT seller_id, n_reviewed, n_low, low_pct,
           NTILE(10) OVER (ORDER BY low_pct DESC) AS decile
    FROM seller_review_stats
    WHERE n_reviewed >= 30
)
SELECT decile,
       COUNT(*)  AS n_sellers,
       ROUND(MIN(low_pct), 1) AS min_low_pct,
       ROUND(SUM(n_reviewed) * 100.0 / SUM(SUM(n_reviewed)) OVER (), 1) AS order_share,
       ROUND(SUM(n_low)      * 100.0 / SUM(SUM(n_low))      OVER (), 1) AS low_share
FROM ranked
GROUP BY decile
ORDER BY decile;