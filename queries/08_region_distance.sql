USE olist;

-- [질문 8] 거리가 먼 주문이 리뷰가 낮은가, 아니면 늦어서 낮은가?
--          분모: 판매자 1명 · 배송 완료 · 리뷰 있음 (판매자 위치를 하나로 정해야 하므로)

-- 8-1. 판매자와 고객이 같은 주인가, 다른 주인가 × 정시/지연
WITH order_seller AS (
    SELECT order_id, MIN(seller_id) AS seller_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT c.customer_state = s.seller_state                   AS same_state,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_purchase_timestamp)                AS days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1      AS late,
           r.review_score <= 2                                 AS low
    FROM orders o
    JOIN order_seller os       ON o.order_id = os.order_id
    JOIN sellers s             ON os.seller_id = s.seller_id
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT IF(same_state, '1) 같은 주', '2) 다른 주')           AS route,
       COUNT(*)                                              AS n_orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)    AS order_pct,
       ROUND(AVG(days), 1)                                   AS avg_days,
       ROUND(AVG(late) * 100, 1)                             AS late_pct,
       ROUND(AVG(low) * 100, 1)                              AS low_pct,
       ROUND(AVG(CASE WHEN late = 0 THEN low END) * 100, 1)  AS low_pct_on_time,
       ROUND(AVG(CASE WHEN late = 1 THEN low END) * 100, 1)  AS low_pct_late
FROM base
GROUP BY route
ORDER BY route;


-- 8-2. 고객 주별 배송 일수 · 지연 · 낮은 리뷰 (주문 500건 이상인 주만)
WITH order_seller AS (
    SELECT order_id, MIN(seller_id) AS seller_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT c.customer_state,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_purchase_timestamp)                AS days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1      AS late,
           r.review_score <= 2                                 AS low
    FROM orders o
    JOIN order_seller os       ON o.order_id = os.order_id
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT customer_state,
       COUNT(*)                                              AS n_orders,
       ROUND(AVG(days), 1)                                   AS avg_days,
       ROUND(AVG(late) * 100, 1)                             AS late_pct,
       ROUND(AVG(low) * 100, 1)                              AS low_pct,
       SUM(late)                                             AS n_late,
       ROUND(SUM(late) * 100.0 / SUM(SUM(late)) OVER (), 1)  AS share_of_late
FROM base
GROUP BY customer_state
HAVING COUNT(*) >= 500
ORDER BY late_pct DESC;


-- 8-3. 지연 주문 중 RJ의 비중 (주문 500건 미만 주까지 포함한 전체 기준)
WITH order_seller AS (
    SELECT order_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT c.customer_state,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1  AS late
    FROM orders o
    JOIN order_seller os       ON o.order_id = os.order_id
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT ROUND(AVG(customer_state = 'RJ') * 100, 1)                    AS rj_order_share,
       ROUND(SUM(late AND customer_state = 'RJ') * 100.0 / SUM(late), 1) AS rj_late_share
FROM base;


-- 8-4. 예정 배송일은 주마다 얼마나 넉넉한가 (예정 소요일 − 실제 소요일 = 여유일)
--      여유가 작은데 지연이 잦으면 → 거리보다 '예정일을 빡빡하게 잡은 것'이 문제
WITH order_seller AS (
    SELECT order_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT c.customer_state,
           DATEDIFF(o.order_estimated_delivery_date,
                    o.order_purchase_timestamp)                AS est_days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_purchase_timestamp)                AS days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date) >= 1      AS late
    FROM orders o
    JOIN order_seller os       ON o.order_id = os.order_id
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT customer_state,
       COUNT(*)                         AS n_orders,
       ROUND(AVG(est_days), 1)          AS avg_est_days,
       ROUND(AVG(days), 1)              AS avg_days,
       ROUND(AVG(est_days - days), 1)   AS avg_slack_days,
       ROUND(AVG(late) * 100, 1)        AS late_pct
FROM base
GROUP BY customer_state
HAVING COUNT(*) >= 500
ORDER BY avg_slack_days;

-- 8-5. 주별 배송 기간 편차: 평균 여유는 충분한데 지연이 잦다면, 일부 주문이 크게 늦는 '편차' 문제
WITH order_seller AS (
    SELECT order_id
    FROM order_items
    GROUP BY order_id
    HAVING COUNT(DISTINCT seller_id) = 1
),
base AS (
    SELECT c.customer_state,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_purchase_timestamp)              AS days,
           DATEDIFF(o.order_delivered_customer_date,
                    o.order_estimated_delivery_date)         AS diff_days
    FROM orders o
    JOIN order_seller os       ON o.order_id = os.order_id
    JOIN customers c           ON o.customer_id = c.customer_id
    JOIN order_review_latest r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT customer_state,
       COUNT(*)                                AS n_orders,
       ROUND(AVG(days), 1)                     AS avg_days,
       ROUND(STDDEV_SAMP(days), 1)             AS sd_days,
       ROUND(STDDEV_SAMP(days) / AVG(days), 2) AS cv,
       ROUND(AVG(diff_days >= 8) * 100, 1)     AS late_8d_pct
FROM base
GROUP BY customer_state
HAVING COUNT(*) >= 500
ORDER BY cv DESC;

-- [질문 8 결론]
-- 분모: 판매자 1명 · 배송 완료 · 리뷰 있음 94,563건
-- 다른 주 배송은 2배 길고(7.9 → 15.1일) 지연 1.8배(4.5 → 8.0%)지만, 정시면 낮은 리뷰 8~9%로 같음 → 멀어서가 아니라 늦어서
-- RJ: 주문 12.7%인데 지연 22.8% (1.8배). 지연 건수 자체는 SP가 가장 많음(29.3%, 주문이 많아서)
-- RJ 예정일 여유 11.7일은 보통(SP 11.0일) → '예정일이 빡빡하다'는 기존 해석은 틀림
-- 대신 배송 기간 편차가 큼(표준편차 11.5일, SP 6.8일) → 8일+ 늦음 7.0% (SP 1.4%)
-- 지연율은 '여유일 ÷ 편차'가 작은 주일수록 높음 (MA 0.85·CE 0.82·BA 0.94·RJ 1.02 vs SP 1.62·MG 1.83)
-- → 예정일을 평균이 아닌 노선별 편차 기준으로 설정 + 편차 큰 노선(RJ·북동부) 운송사 점검