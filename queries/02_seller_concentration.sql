USE olist;

-- [질문 2] 낮은 리뷰가 특정 판매자에게 몰려 있는가?
-- 2-1. 주문당 판매자 수 분포
--      리뷰는 주문 단위라, 판매자가 여러 명인 주문은 누구 탓인지 알 수 없다
SELECT n_sellers,
       COUNT(*)                                            AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)  AS pct
FROM (
    SELECT order_id,
           COUNT(DISTINCT seller_id) AS n_sellers
    FROM order_items
    GROUP BY order_id
) AS t
GROUP BY n_sellers
ORDER BY n_sellers;


-- 2-2. 판매자 1명 주문만으로 판매자별 리뷰 주문 수·낮은 리뷰 수 테이블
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
       COUNT(*)                                  AS n_reviewed,
       SUM(r.review_score <= 2)                  AS n_low,
       ROUND(AVG(r.review_score <= 2) * 100, 1)  AS low_pct
FROM single_seller s
JOIN order_review_latest r ON s.order_id = r.order_id
GROUP BY s.seller_id;

ALTER TABLE seller_review_stats ADD PRIMARY KEY (seller_id);


-- 2-3. 판매자별 리뷰 수 분포 → 비교 기준(몇 건 이상) 정하기
SELECT CASE
         WHEN n_reviewed < 5   THEN '1) 1~4'
         WHEN n_reviewed < 10  THEN '2) 5~9'
         WHEN n_reviewed < 30  THEN '3) 10~29'
         WHEN n_reviewed < 100 THEN '4) 30~99'
         ELSE                       '5) 100+'
       END                                                      AS bucket,
       COUNT(*)                                                 AS n_sellers,
       SUM(n_reviewed)                                          AS n_orders,
       ROUND(SUM(n_reviewed) * 100.0 / SUM(SUM(n_reviewed)) OVER (), 1) AS order_pct
FROM seller_review_stats
GROUP BY bucket
ORDER BY bucket;


-- 2-4. 리뷰 30건 이상 판매자의 낮은 리뷰 비율 분포
SELECT COUNT(*)                                        AS n_sellers,
       SUM(n_reviewed)                                 AS n_orders,
       ROUND(SUM(n_low) * 100.0 / SUM(n_reviewed), 1)  AS overall_low_pct,
       MIN(low_pct)                                    AS min_pct,
       MAX(low_pct)                                    AS max_pct
FROM seller_review_stats
WHERE n_reviewed >= 30;


-- 2-5. 낮은 리뷰 비율 순 10분위: 상위 판매자가 낮은 리뷰를 얼마나 가져가나
WITH ranked AS (
    SELECT seller_id, n_reviewed, n_low, low_pct,
           NTILE(10) OVER (ORDER BY low_pct DESC, seller_id) AS decile
    FROM seller_review_stats
    WHERE n_reviewed >= 30
)
SELECT decile,
       COUNT(*)                                                    AS n_sellers,
       MIN(low_pct)                                                AS min_low_pct,
       ROUND(SUM(n_reviewed) * 100.0 / SUM(SUM(n_reviewed)) OVER (), 1) AS order_share,
       ROUND(SUM(n_low)      * 100.0 / SUM(SUM(n_low))      OVER (), 1) AS low_share
FROM ranked
GROUP BY decile
ORDER BY decile;


-- 2-6. 분석에서 빠진 주문은 낮은 리뷰 비율이 어떤가 (결론이 어디까지 적용되는지)
WITH seller_cnt AS (
    SELECT order_id,
           COUNT(DISTINCT seller_id) AS n_sellers,
           MIN(seller_id)            AS seller_id
    FROM order_items
    GROUP BY order_id
)
SELECT CASE
         WHEN c.order_id IS NULL  THEN '4) 상품 기록 없음 (취소·품절)'
         WHEN c.n_sellers > 1     THEN '3) 판매자 여러 명'
         WHEN s.n_reviewed >= 30  THEN '1) 분석 대상 (30건 이상 판매자)'
         ELSE                          '2) 소규모 판매자 (30건 미만)'
       END                                     AS grp,
       COUNT(*)                                AS n_orders,
       ROUND(AVG(r.review_score <= 2) * 100, 1) AS low_pct
FROM order_review_latest r
LEFT JOIN seller_cnt c          ON r.order_id  = c.order_id
LEFT JOIN seller_review_stats s ON c.seller_id = s.seller_id
                               AND c.n_sellers = 1
GROUP BY grp
ORDER BY grp;

-- [질문 2 결론]
-- 판매자 1명 주문 98.7%. 판매자의 59.5%는 리뷰 10건 미만 → 리뷰 30건 이상 판매자 619명(주문의 83.0%)만 비교
-- 낮은 리뷰 비율은 판매자마다 0~61.6% (전체 13.6%)
-- 상위 10% 판매자: 주문 7.8%에 낮은 리뷰 16.2% → 몰림은 있으나 심하지 않음, 낮은 리뷰의 약 3/4은 평범한 판매자
-- 빠진 주문: 소규모 판매자 14.5%(비슷), 판매자 여러 명 47.3%(따로 볼 집단)