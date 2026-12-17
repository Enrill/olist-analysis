# 데이터 설명 (Olist Brazilian E-Commerce)

브라질 이커머스 마켓플레이스 Olist가 공개한 2016-09 ~ 2018-10 주문 데이터.
출처: Kaggle "Brazilian E-Commerce Public Dataset by Olist" (CC BY-NC-SA 4.0).
ID 값은 모두 32자리 해시로 익명화되어 있다.

이 분석에서는 CSV 9개 중 8개를 MySQL `olist` DB에 넣어 사용했다
(`olist_geolocation_dataset.csv`는 이번 분석에 쓰지 않아 적재하지 않음).
테이블 정의는 [`setup/00_schema.sql`](../setup/00_schema.sql).

## 테이블 관계

```
customers ─1:N─ orders ─1:N─ order_items ─N:1─ products ─N:1─ category_translation
                  │                 └────N:1─ sellers
                  ├─1:N─ order_payments
                  └─1:N─ order_reviews
```

- 주문(`orders`) 1건에 상품 행(`order_items`)이 여러 개 있을 수 있고, 상품마다 판매자가 다를 수 있다.
- **리뷰는 주문 단위**로 달린다. 리뷰 테이블에는 상품·판매자 정보가 없다.

---

## orders — 주문 (99,441행, 주문 1건 = 1행)

| 컬럼 | 타입 | 설명 | 이 분석에서 |
|---|---|---|---|
| `order_id` | CHAR(32) | 주문 ID (PK) | 모든 테이블 연결 키 |
| `customer_id` | CHAR(32) | 주문별 고객 ID. 같은 사람도 주문마다 다른 값 | — |
| `order_status` | VARCHAR | 주문 상태 (delivered, shipped, canceled, unavailable, invoiced, processing, created, approved) | `delivered`만 사용 |
| `order_purchase_timestamp` | DATETIME | 구매 시각 | — |
| `order_approved_at` | DATETIME | 결제 승인 시각 | — |
| `order_delivered_carrier_date` | DATETIME | 판매자가 택배사에 넘긴 시각 | 판매자 인계 지연 판단 |
| `order_delivered_customer_date` | DATETIME | 고객이 실제로 받은 시각 | 배송 지연 판단 |
| `order_estimated_delivery_date` | DATETIME | 구매 시 고객에게 안내한 예정 배송일 | 배송 지연 판단 |

⚠ `order_estimated_delivery_date`는 시각이 항상 `00:00:00`이다. 시각까지 비교(`>`)하면 예정일 당일 도착도
지연으로 잡히므로, 날짜 기준(`DATEDIFF(...) >= 1`)으로 비교했다.

## order_items — 주문 안의 상품 (112,650행, 상품 1개 = 1행)

| 컬럼 | 타입 | 설명 | 이 분석에서 |
|---|---|---|---|
| `order_id` | CHAR(32) | 주문 ID | |
| `order_item_id` | INT | 주문 안의 상품 순번 (1, 2, 3 …). 같은 상품 2개면 2행 | — |
| `product_id` | CHAR(32) | 상품 ID | 카테고리 연결 |
| `seller_id` | CHAR(32) | 이 상품을 판 판매자 ID | 판매자별 분석 |
| `shipping_limit_date` | DATETIME | 판매자가 택배사에 넘겨야 하는 기한 | 판매자 인계 지연 판단 (실제 시각이 저장되어 있음) |
| `price` | DECIMAL | 상품 가격 (BRL) | — |
| `freight_value` | DECIMAL | 이 상품에 배분된 배송비 (BRL) | — |

## order_reviews — 고객 리뷰 (99,224행)

| 컬럼 | 타입 | 설명 | 이 분석에서 |
|---|---|---|---|
| `review_id` | CHAR(32) | 리뷰 ID | |
| `order_id` | CHAR(32) | 리뷰가 달린 주문 | |
| `review_score` | TINYINT | 만족도 1~5점 | 1~2점 = 낮은 리뷰 |
| `review_comment_title` | VARCHAR | 리뷰 제목 (포르투갈어, 대부분 비어 있음) | — |
| `review_comment_message` | TEXT | 리뷰 본문 (포르투갈어, 비어 있는 경우 많음) | 낮은 리뷰 사유 확인 |
| `review_creation_date` | DATETIME | 리뷰 설문 발송일 | 최신 리뷰 고르기 |
| `review_answer_timestamp` | DATETIME | 고객이 답한 시각 | 최신 리뷰 고르기 |

⚠ 기본키가 없다. 한 주문에 리뷰가 2개 이상인 경우와, 같은 `review_id`가 여러 주문에 붙은 경우가 있다.
→ 주문마다 가장 최근 리뷰 1개만 남긴 `order_review_latest` 테이블을 만들어 사용 (98,673행).

## products — 상품 (32,951행)

| 컬럼 | 타입 | 설명 | 이 분석에서 |
|---|---|---|---|
| `product_id` | CHAR(32) | 상품 ID (PK) | |
| `product_category_name` | VARCHAR | 카테고리 (포르투갈어). 비어 있는 상품 있음 | 카테고리 분석 (빈 값은 `unknown`) |
| `product_name_lenght` | INT | 상품명 글자 수 (원본 철자 `lenght` 그대로) | — |
| `product_description_lenght` | INT | 상품 설명 글자 수 | — |
| `product_photos_qty` | INT | 상품 사진 수 | — |
| `product_weight_g` | INT | 무게 (g) | — |
| `product_length_cm` / `product_height_cm` / `product_width_cm` | INT | 크기 (cm) | — |

## category_translation — 카테고리 영문명 (71행)

| 컬럼 | 설명 |
|---|---|
| `product_category_name` | 포르투갈어 카테고리명 (PK) |
| `product_category_name_english` | 영어 카테고리명 (예: `moveis_escritorio` → `office_furniture`) |

## sellers — 판매자 (3,095행)

| 컬럼 | 설명 |
|---|---|
| `seller_id` | 판매자 ID (PK) |
| `seller_zip_code_prefix` | 우편번호 앞 5자리 (0으로 시작할 수 있어 문자형) |
| `seller_city` / `seller_state` | 도시 / 주 (예: SP = 상파울루) |

## customers — 고객 (99,441행)

| 컬럼 | 설명 |
|---|---|
| `customer_id` | 주문별 고객 ID (PK, `orders`와 1:1) |
| `customer_unique_id` | 실제 고객 1명을 가리키는 ID. 재구매 분석에는 이 값을 써야 한다 |
| `customer_zip_code_prefix` / `customer_city` / `customer_state` | 고객 위치 |

## order_payments — 결제 (103,886행)

| 컬럼 | 설명 |
|---|---|
| `order_id` | 주문 ID |
| `payment_sequential` | 한 주문을 여러 수단으로 나눠 낸 경우의 순번 |
| `payment_type` | credit_card, boleto(브라질 은행 납부 전표), voucher, debit_card |
| `payment_installments` | 할부 개월 수 |
| `payment_value` | 결제 금액 (BRL) |

---

## 분석 중 만든 테이블

| 테이블 | 만든 쿼리 | 내용 |
|---|---|---|
| `order_review_latest` | `queries/01_review_distribution.sql` | 주문당 최신 리뷰 1개 (`order_id` PK) |
| `seller_review_stats` | `queries/02_seller_concentration.sql` | 판매자 1명인 주문 기준, 판매자별 리뷰 주문 수(`n_reviewed`)·낮은 리뷰 수(`n_low`)·비율(`low_pct`) |

## 데이터 품질 메모

- 예정 배송일 시각이 `00:00:00` → 날짜 기준 비교 필요 (위 orders 참고)
- 리뷰 중복 → 주문당 최신 리뷰만 사용
- `delivered`이고 정시 도착으로 기록된 주문 중에도 리뷰에 "아직 배송 출발 안 함"이라고 쓴 경우가 있다.
  실제 수령일 일부는 실제와 다를 수 있다.
