-- Olist 데이터를 MySQL에 넣기 위한 테이블 정의 (MySQL 8.4)
-- 데이터 적재 준비용으로 Claude가 작성. 분석 쿼리는 queries/ 에 직접 작성한다.
--
-- 타입을 정한 기준 (CSV를 미리 훑어본 결과)
--  - ID 컬럼은 전부 32자 → CHAR(32)
--  - 날짜·시각은 'YYYY-MM-DD HH:MM:SS' 형식 → DATETIME (날짜 계산·월별 집계가 가능해짐)
--  - 우편번호는 01003처럼 0으로 시작하는 값이 있음 → 숫자가 아니라 CHAR(5)
--  - 금액은 소수 둘째 자리까지 → DECIMAL(10,2)
--  - 비어 있는 칸은 NULL로 넣음 (예: 아직 배송되지 않은 주문의 배송 완료일)

DROP TABLE IF EXISTS orders, customers, order_items, order_payments, order_reviews, products, sellers, category_translation;

CREATE TABLE orders (
    order_id                      CHAR(32)    NOT NULL,
    customer_id                   CHAR(32)    NOT NULL,
    order_status                  VARCHAR(20) NOT NULL,
    order_purchase_timestamp      DATETIME    NOT NULL,
    order_approved_at             DATETIME    NULL,
    order_delivered_carrier_date  DATETIME    NULL,
    order_delivered_customer_date DATETIME    NULL,
    order_estimated_delivery_date DATETIME    NOT NULL,
    PRIMARY KEY (order_id)
);

CREATE TABLE customers (
    customer_id              CHAR(32)    NOT NULL,
    customer_unique_id       CHAR(32)    NOT NULL,
    customer_zip_code_prefix CHAR(5)     NOT NULL,
    customer_city            VARCHAR(50) NOT NULL,
    customer_state           CHAR(2)     NOT NULL,
    PRIMARY KEY (customer_id)
);

CREATE TABLE order_items (
    order_id            CHAR(32)      NOT NULL,
    order_item_id       INT           NOT NULL,   -- 주문 안에서 상품 순번 (1, 2, 3 ...)
    product_id          CHAR(32)      NOT NULL,
    seller_id           CHAR(32)      NOT NULL,
    shipping_limit_date DATETIME      NOT NULL,
    price               DECIMAL(10,2) NOT NULL,
    freight_value       DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE order_payments (
    order_id             CHAR(32)      NOT NULL,
    payment_sequential   INT           NOT NULL,  -- 한 주문을 여러 수단으로 나눠 낸 경우의 순번
    payment_type         VARCHAR(20)   NOT NULL,
    payment_installments INT           NOT NULL,
    payment_value        DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_id, payment_sequential)
);

-- 이 테이블은 기본키를 정하지 않았다. review_id나 order_id가 정말 한 행에 하나씩인지는 분석하면서 직접 확인해 볼 것.
CREATE TABLE order_reviews (
    review_id               CHAR(32)     NOT NULL,
    order_id                CHAR(32)     NOT NULL,
    review_score            TINYINT      NOT NULL,
    review_comment_title    VARCHAR(100) NULL,
    review_comment_message  TEXT         NULL,
    review_creation_date    DATETIME     NOT NULL,
    review_answer_timestamp DATETIME     NOT NULL
);

CREATE TABLE products (
    product_id                 CHAR(32)    NOT NULL,
    product_category_name      VARCHAR(60) NULL,
    product_name_lenght        INT         NULL,   -- 원본 컬럼명 철자(lenght) 그대로
    product_description_lenght INT         NULL,
    product_photos_qty         INT         NULL,
    product_weight_g           INT         NULL,
    product_length_cm          INT         NULL,
    product_height_cm          INT         NULL,
    product_width_cm           INT         NULL,
    PRIMARY KEY (product_id)
);

CREATE TABLE sellers (
    seller_id              CHAR(32)    NOT NULL,
    seller_zip_code_prefix CHAR(5)     NOT NULL,
    seller_city            VARCHAR(50) NOT NULL,
    seller_state           CHAR(2)     NOT NULL,
    PRIMARY KEY (seller_id)
);

CREATE TABLE category_translation (
    product_category_name         VARCHAR(60) NOT NULL,
    product_category_name_english VARCHAR(60) NOT NULL,
    PRIMARY KEY (product_category_name)
);
