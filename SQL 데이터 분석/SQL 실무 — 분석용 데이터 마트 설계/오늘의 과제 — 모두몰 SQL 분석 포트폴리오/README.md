# 📊 모두몰 SQL 분석 포트폴리오

> AI 데이터 인텔리전스 2기 · SQL 데이터 분석 모듈 최종 과제 · 지종우

신발 쇼핑몰 **모두몰**의 고객·주문·상품·웹 행동 데이터를 **데이터 마트 3개**로 정리하고, 비즈니스 질문 5개에 SQL로 답했어요. 모든 스크립트는 처음부터 다시 실행할 수 있어요.

## 핵심 발견 3가지

1. **2024년 첫 구매 매출 0원 — 신규 유입이 멈췄어요**  
   1·2월 매출은 전부 재구매예요. 2024년에 웹에 처음 들어온 고객도 없어요. (Q2)
2. **주문 4건 중 3건이 웹 로그 밖이에요**  
   유효 주문의 75.0%(매출 70.7%)가 `events`에 없어서, 웹 퍼널은 일부 고객만 설명해요. (Q5)
3. **주문 단가가 상품 정가와 최대 약 11배 달라요**  
   상품·카테고리별 매출은 검증 전까지 수량 기준으로 봐야 해요. (Q3)

## 폴더 구성

| 파일 | 내용 |
|---|---|
| [`schema.sql`](schema.sql) | 원천 테이블 5개 생성 + 데이터 입력 |
| [`marts.sql`](marts.sql) | 데이터 마트 3종 (`CREATE TABLE AS`) |
| [`analysis.sql`](analysis.sql) | 비즈니스 질문 5개 SQL + 답 + 검증 쿼리 |
| [`modumall_portfolio.ipynb`](modumall_portfolio.ipynb) | 위 세 파일을 실행한 결과·차트 (오류 0) |
| [`er_diagram.md`](er_diagram.md) | ER 다이어그램 + 원천→마트→질문 흐름도 |
| [`run_all.py`](run_all.py) | 세 SQL 파일을 순서대로 실행하는 스크립트 |
| `images/` | 차트 |

## 실행 방법

1. **LMS(DuckDB)** — `schema.sql` → `marts.sql` → `analysis.sql` 순서로 붙여 실행해요.
2. **내 컴퓨터** — `pip install duckdb pandas` 후 `python run_all.py`
3. **BigQuery** — `schema.sql` 맨 위 `ATTACH`·`CREATE SCHEMA` 두 줄을 빼고, 날짜 함수는 각 줄의 `/* BigQuery: … */` 주석대로 바꿔요.

## 데이터

| 테이블 | 행 수 | 내용 |
|---|---|---|
| `customers` | 15 | 고객 (국가 NULL 1명, 등급 NULL 1명) |
| `orders` | 30 | 주문 2023-09 ~ 2024-02 (취소 3건은 금액 NULL) |
| `order_items` | 27 | 주문 상품 (주문 1건 = 상품 1종) |
| `products` | 10 | 상품 5개 카테고리 |
| `events` | 68 | 웹 행동 로그 (visit → view → add_to_cart → purchase) |

매출은 취소·반품을 뺀 **순매출**, 최근성 기준일은 **2024-03-01**이에요.

## ER 다이어그램

```mermaid
erDiagram
    customers ||--o{ orders : "주문"
    customers ||--o{ events : "웹 행동"
    orders ||--o{ order_items : "주문 상품"
    products ||--o{ order_items : "판매"
    customers {
        STRING customer_id PK
        STRING name
        STRING country "NULL 1명"
        DATE signup_date
        STRING grade "Gold Silver Bronze, NULL 1명"
    }
    orders {
        STRING order_id PK
        STRING customer_id FK
        DATE order_date
        STRING status "Paid Shipped Placed Cancelled Returned"
        DECIMAL amount "취소 주문은 NULL"
    }
    order_items {
        STRING order_id FK
        STRING product_id FK
        INT64 quantity
        DECIMAL unit_price
    }
    products {
        STRING product_id PK
        STRING product_name
        STRING category
        DECIMAL price "정가"
    }
    events {
        INT64 event_id PK
        STRING customer_id FK
        STRING event_type "visit view add_to_cart purchase"
        STRING page
        TIMESTAMP event_at
    }
```

## 원천 → 데이터 마트 → 분석 질문

```mermaid
flowchart LR
    subgraph SRC["원천 테이블 · schema.sql"]
        C[customers]
        O[orders]
        OI[order_items]
        PR[products]
        E[events]
    end
    subgraph MART["데이터 마트 · marts.sql"]
        CM[customer_mart<br/>고객 1명 = 1행]
        PM[product_mart<br/>상품 1개 = 1행]
        MM[monthly_mart<br/>월 1개 = 1행]
    end
    C --> CM
    O --> CM
    E --> CM
    PR --> PM
    OI --> PM
    O --> PM
    O --> MM
    E --> MM
    MM --> Q1[Q1 월별 성장]
    MM --> Q2[Q2 첫 구매·재구매]
    PM --> Q3[Q3 카테고리·단가]
    CM --> Q4[Q4 회원 등급]
    O --> Q5[Q5 웹 추적 주문]
    E --> Q5
```

## 데이터 마트 설계

| 마트 | 1행의 단위 | 주요 열 | 쓰이는 질문 |
|---|---|---|---|
| `customer_mart` | 고객 1명 | 유효 주문 수·순매출·첫/마지막 주문일·최근성(일)·취소반품 건수·웹 조회/장바구니/구매 여부·첫 활동 월·R/F/M 점수·**세그먼트** | Q4 |
| `product_mart` | 상품 1개 | 판매 수량·매출·판매/취소반품 주문 수·평균 주문 단가·**정가 대비 단가 차이(%)** | Q3 |
| `monthly_mart` | 월 1개 | 전체/유효/취소반품 주문 수·순매출·구매자 수·**첫 구매 매출·재구매 매출**·웹 방문자 수 | Q1·Q2 |

**검증** — 마트 3종의 매출 합계가 원본 순매출과 모두 같아요.

| 원본_순매출 | customer_mart_합계 | monthly_mart_합계 | product_mart_합계 | 고객행수 | 상품행수 |
|---|---|---|---|---|---|
| 3,627,000 | 3,627,000 | 3,627,000 | 3,627,000 | 15 | 10 |

---

## Q1. 월별 매출은 성장하고 있나?

**사용:** monthly_mart · 윈도우 함수 `LAG`(전월 대비) · `AVG() OVER (ROWS …)`(3개월 이동평균) · `SUM() OVER`(누적)

<details>
<summary>SQL 보기</summary>

```sql
SELECT
  strftime(month, '%Y-%m')                                            AS 월,  /* BigQuery: FORMAT_DATE('%Y-%m', month) */
  revenue                                                             AS 매출,
  buyers                                                              AS 구매자,
  LAG(revenue) OVER (ORDER BY month)                                  AS 전월매출,
  ROUND((revenue - LAG(revenue) OVER (ORDER BY month)) * 100.0
        / NULLIF(LAG(revenue) OVER (ORDER BY month), 0), 1)           AS 전월대비_pct,
  ROUND(AVG(revenue) OVER (ORDER BY month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0)                 AS 이동평균_3개월,
  SUM(revenue) OVER (ORDER BY month)                                  AS 누적매출
FROM project_name.dataset_name.monthly_mart
ORDER BY month
```

</details>

**결과**

| 월 | 매출 | 구매자 | 전월매출 | 전월대비_pct | 이동평균_3개월 | 누적매출 |
|---|---|---|---|---|---|---|
| 2023-09 | 511,000 | 4 | — | — | 511,000 | 511,000 |
| 2023-10 | 775,000 | 5 | 511,000 | 51.7 | 643,000 | 1,286,000 |
| 2023-11 | 778,000 | 5 | 775,000 | 0.4 | 688,000 | 2,064,000 |
| 2023-12 | 526,000 | 5 | 778,000 | -32.4 | 693,000 | 2,590,000 |
| 2024-01 | 850,000 | 4 | 526,000 | 61.6 | 718,000 | 3,440,000 |
| 2024-02 | 187,000 | 1 | 850,000 | -78 | 521,000 | 3,627,000 |

**결과 읽기** — 전월 대비로 보면 10월 +51.7%, 12월 −32.4%, 1월 +61.6%, 2월 −78.0%로 오르내림이 커요. 3개월 이동평균은 511,000원 → 718,000원(1월)까지 꾸준히 올랐어요. 2월은 187,000원으로 크게 줄었지만, 2월 주문 기록이 11일에서 끝나서 **한 달이 다 차지 않았을 수 있어요.**

💡 **인사이트** — 1월까지는 이동평균 기준으로 꾸준히 성장했어요. 2월 급감은 덜 찬 달일 수 있어 바로 '위기'로 판단하면 안 돼요.

👉 **제안 액션** — 진행 중인 달은 일평균 매출로 비교하는 규칙을 월간 리포트에 넣어요.

---

## Q2. 매출은 첫 구매와 재구매 중 어디서 나오나?

**사용:** monthly_mart · `ROW_NUMBER() OVER (PARTITION BY customer_id …)`로 몇 번째 주문인지 표시(마트 안) · `CASE` 집계 · `CROSS JOIN`

<details>
<summary>SQL 보기</summary>

```sql
WITH totals AS (
  SELECT
    SUM(new_revenue)    AS new_rev,
    SUM(repeat_revenue) AS repeat_rev
  FROM project_name.dataset_name.monthly_mart
)
SELECT
  strftime(m.month, '%Y-%m')                                           AS 월,  /* BigQuery: FORMAT_DATE('%Y-%m', m.month) */
  m.new_revenue                                                        AS 첫구매매출,
  m.repeat_revenue                                                     AS 재구매매출,
  ROUND(m.repeat_revenue * 100.0 / NULLIF(m.revenue, 0), 1)            AS 재구매비중_pct,
  ROUND(t.repeat_rev * 100.0 / (t.new_rev + t.repeat_rev), 1)          AS 전체기간_재구매비중_pct
FROM project_name.dataset_name.monthly_mart AS m
CROSS JOIN totals AS t
ORDER BY m.month
```

</details>

**결과**

| 월 | 첫구매매출 | 재구매매출 | 재구매비중_pct | 전체기간_재구매비중_pct |
|---|---|---|---|---|
| 2023-09 | 511,000 | 0 | 0 | 46 |
| 2023-10 | 541,000 | 234,000 | 30.2 | 46 |
| 2023-11 | 778,000 | 0 | 0 | 46 |
| 2023-12 | 130,000 | 396,000 | 75.3 | 46 |
| 2024-01 | 0 | 850,000 | 100 | 46 |
| 2024-02 | 0 | 187,000 | 100 | 46 |

![Q2. 매출은 첫 구매와 재구매 중 어디서 나오나?](images/monthly_revenue.png)

**결과 읽기** — 2023-09~11월에는 첫 구매 매출이 대부분이었는데, 12월에는 재구매가 75.3%가 됐어요. **2024년 1·2월에는 첫 구매 매출이 0원**이고 매출 전부가 재구매예요. 전체 기간으로는 매출의 46.0%가 재구매에서 나왔어요.

💡 **인사이트** — 2024년 들어 새로 첫 구매한 고객이 한 명도 없어요. 지금 매출은 기존 고객의 재구매로 버티고 있어요.

👉 **제안 액션** — 신규 고객 첫 구매 쿠폰을 만들고, 2024년 들어 신규 유입이 끊긴 원인(광고·유입 채널)을 점검해요.

---

## Q3. 어떤 카테고리가 팔리고, 취소·반품과 가격 이상은 어디에 몰리나?

**사용:** product_mart · `RANK()` · `SUM() OVER ()`(비중) · `CASE` 집계 · 정가 대비 단가 차이(데이터 검증)

<details>
<summary>SQL 보기</summary>

```sql
WITH by_cat AS (
  SELECT
    category,
    SUM(sold_qty)                                   AS 판매수량,
    SUM(revenue)                                    AS 매출,
    SUM(sold_orders)                                AS 판매주문,
    SUM(bad_orders)                                 AS 취소반품주문,
    ROUND(AVG(ABS(price_gap_pct)), 1)               AS 정가대비단가차이_평균pct,
    COUNT(CASE WHEN sold_orders = 0 THEN 1 END)     AS 미판매상품수
  FROM project_name.dataset_name.product_mart
  GROUP BY category
)
SELECT
  RANK() OVER (ORDER BY 매출 DESC)                                    AS 매출순위,
  category                                                            AS 카테고리,
  판매수량,
  매출,
  ROUND(매출 * 100.0 / SUM(매출) OVER (), 1)                          AS 매출비중_pct,
  취소반품주문,
  ROUND(취소반품주문 * 100.0 / NULLIF(판매주문 + 취소반품주문, 0), 1) AS 취소반품율_pct,
  정가대비단가차이_평균pct,
  미판매상품수
FROM by_cat
ORDER BY 매출순위
```

</details>

**결과**

| 매출순위 | 카테고리 | 판매수량 | 매출 | 매출비중_pct | 취소반품주문 | 취소반품율_pct | 정가대비단가차이_평균pct | 미판매상품수 |
|---|---|---|---|---|---|---|---|---|
| 1 | Sandals | 8 | 1,008,000 | 27.8 | 1 | 16.7 | 224.8 | 0 |
| 2 | Sneakers | 9 | 928,000 | 25.6 | 1 | 16.7 | 81.5 | 0 |
| 3 | Running | 8 | 600,000 | 16.5 | 0 | 0 | 24 | 0 |
| 4 | Boots | 7 | 590,000 | 16.3 | 1 | 16.7 | 55.4 | 0 |
| 5 | Accessory | 4 | 501,000 | 13.8 | 0 | 0 | 993.1 | 1 |

![Q3. 어떤 카테고리가 팔리고, 취소·반품과 가격 이상은 어디에 몰리나?](images/price_gap.png)

**결과 읽기** — 매출로는 Sandals가 1위(27.8%)지만, 주문 단가가 상품 정가와 평균 224.8%나 달라요. Accessory는 993.1% 차이로, 정가 12,000원인 양말 세트의 주문 단가가 평균 131,167원이에요. 그래서 **수량**으로 보면 Sneakers가 9개로 가장 많이 팔렸어요. 운동화 끈(P10)은 한 번도 팔리지 않았어요.

💡 **인사이트** — `order_items`의 단가가 상품 정가와 크게 어긋나서 상품·카테고리별 '매출'은 그대로 믿기 어려워요. 수량 기준으로는 Sneakers가 1위예요.

👉 **제안 액션** — 주문 단가가 정가와 ±50% 넘게 다르면 표시하는 검증 규칙을 마트에 넣고, 원천 데이터 담당자에게 확인을 요청해요.

---

## Q4. 회원 등급(grade)은 실제 고객 가치를 반영하나?

**사용:** customer_mart · 마트의 RFM 세그먼트 재사용 · `GROUP BY` 집계 · `COALESCE`(등급 NULL 처리) · `STRING_AGG`

<details>
<summary>SQL 보기</summary>

```sql
SELECT
  COALESCE(grade, '(등급 없음)')                                       AS 회원등급,
  COUNT(*)                                                             AS 고객수,
  ROUND(AVG(total_spent), 0)                                           AS 평균구매액,
  ROUND(AVG(order_count), 2)                                           AS 평균구매횟수,
  COUNT(CASE WHEN segment = '① 핵심 고객' THEN 1 END)                  AS 핵심고객수,
  SUM(bad_order_count)                                                 AS 취소반품건수,
  STRING_AGG(customer_id || '(' || segment || ')', ', ' ORDER BY total_spent DESC) AS 고객_세그먼트
  /* BigQuery: STRING_AGG(customer_id || '(' || segment || ')', ', ' ORDER BY total_spent DESC) */
FROM project_name.dataset_name.customer_mart
GROUP BY 1
ORDER BY 평균구매액 DESC
```

</details>

**결과**

| 회원등급 | 고객수 | 평균구매액 | 평균구매횟수 | 핵심고객수 | 취소반품건수 | 고객_세그먼트 |
|---|---|---|---|---|---|---|
| Gold | 4 | 365,500 | 2 | 1 | 3 | C013(① 핵심 고객), C001(③ 재구매 경험), C008(③ 재구매 경험), C004(④ 1회 구매) |
| Silver | 5 | 308,600 | 1.8 | 2 | 2 | C007(① 핵심 고객), C012(① 핵심 고객), C002(② 이탈 위험 고가치), C010(④ 1회 구매), C005(③ 재구매 경험) |
| Bronze | 5 | 116,800 | 1.2 | 1 | 1 | C003(① 핵심 고객), C015(④ 1회 구매), C006(③ 재구매 경험), C011(④ 1회 구매), C009(⑤ 미구매) |
| (등급 없음) | 1 | 38,000 | 1 | 0 | 0 | C014(④ 1회 구매) |

**결과 읽기** — 평균 구매액은 Gold 365,500원 > Silver 308,600원 > Bronze 116,800원으로 등급 순서와 맞아요. 하지만 핵심 고객 4명은 Gold 1명·Silver 2명·Bronze 1명으로 흩어져 있어요. Gold인 C004는 한 번만 샀고(88,000원) 취소·반품이 2건이에요. Gold 4명이 전체 취소·반품 6건 중 3건을 냈어요.

💡 **인사이트** — 평균은 등급 순서대로지만, 고객 한 명씩 보면 등급이 핵심 고객을 잘 가려내지 못해요.

👉 **제안 액션** — 등급을 정할 때 최근 구매일과 취소·반품 횟수를 넣고, 분기마다 다시 계산해요.

---

## Q5. 주문 중 웹 로그로 추적되는 것은 얼마나 되나?

**사용:** 원천 테이블(orders·events) · `LEFT JOIN`(같은 고객·같은 날 웹 구매 찾기) · `CASE` 분류 · `SUM(COUNT(*)) OVER ()`(비중)

<details>
<summary>SQL 보기</summary>

```sql
WITH web_buys AS (           -- 웹 구매 이벤트: 고객·날짜 단위
  SELECT DISTINCT customer_id, CAST(event_at AS DATE) AS buy_date
  FROM project_name.dataset_name.events
  WHERE event_type = 'purchase'
), tagged AS (               -- 유효 주문마다 같은 고객·같은 날 웹 구매 이벤트가 있는지
  SELECT
    o.order_id,
    o.customer_id,
    o.amount,
    CASE WHEN w.customer_id IS NOT NULL THEN '웹 추적' ELSE '웹 밖(앱·전화 등)' END AS 채널
  FROM project_name.dataset_name.orders AS o
  LEFT JOIN web_buys AS w
    ON w.customer_id = o.customer_id
   AND w.buy_date    = o.order_date
  WHERE o.status NOT IN ('Cancelled', 'Returned')
    AND o.amount IS NOT NULL
)
SELECT
  채널,
  COUNT(*)                                              AS 주문수,
  COUNT(DISTINCT customer_id)                           AS 고객수,
  SUM(amount)                                           AS 매출,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)    AS 주문비중_pct,
  ROUND(SUM(amount) * 100.0 / SUM(SUM(amount)) OVER (), 1) AS 매출비중_pct
FROM tagged
GROUP BY 채널
ORDER BY 주문수 DESC
```

</details>

**결과**

| 채널 | 주문수 | 고객수 | 매출 | 주문비중_pct | 매출비중_pct |
|---|---|---|---|---|---|
| 웹 밖(앱·전화 등) | 18 | 14 | 2,566,000 | 75 | 70.7 |
| 웹 추적 | 6 | 6 | 1,061,000 | 25 | 29.3 |

**결과 읽기** — 취소·반품을 뺀 주문 24건 중 **18건(75.0%)이 웹 로그에 없어요.** 매출로는 70.7%예요. 웹에서 확인되는 주문은 6건뿐이에요.

💡 **인사이트** — 웹 퍼널로 설명되는 주문은 4건 중 1건뿐이에요. 웹 로그만으로 '고객이 어디서 사는지'를 판단하면 대부분을 놓쳐요.

👉 **제안 액션** — `orders` 테이블에 주문 채널(웹·앱·전화) 열을 추가하고, 앱에도 같은 행동 이벤트를 수집해요.

---

## 과제 조건 체크

| 조건 | 충족 |
|---|---|
| README — 소개·분석 질문·핵심 발견 3가지 | ✅ 이 문서 |
| schema.sql / marts.sql — 재현 가능한 생성 쿼리 | ✅ `run_all.py`로 처음부터 실행 확인 |
| 비즈니스 질문 5개 + SQL + 답 | ✅ `analysis.sql`·노트북 |
| ER 다이어그램 | ✅ 위 그림 · `er_diagram.md` |
| 데이터 마트(`CREATE TABLE AS`) 1개 이상 | ✅ 3개 |
| 모듈 기법 4가지 이상 | ✅ 7가지 (아래 표) |
| 질문마다 인사이트 + 제안 액션 | ✅ 각 질문 💡·👉 |

## 사용한 모듈 기법

| 기법 | 쓰인 곳 |
|---|---|
| `JOIN` (`LEFT JOIN`·`CROSS JOIN`) | 마트 3종, Q2, Q5 |
| 집계 (`COUNT(DISTINCT)`·`SUM`·`AVG`·`GROUP BY`) | 마트 3종, Q3, Q4, Q5 |
| CTE (`WITH`) | 마트 3종, Q2, Q3, Q5 |
| 윈도우 함수 (`LAG`·`ROW_NUMBER`·`RANK`·`SUM() OVER`·`AVG() OVER (ROWS …)`) | Q1, Q2(마트), Q3, Q5 |
| `CASE` (조건 집계·세그먼트) | 마트 3종, Q3, Q5 |
| `CREATE TABLE AS` (데이터 마트) | marts.sql 3종 |
| NULL 처리 (`COALESCE`·`NULLIF`) | 마트 3종, Q1, Q4 |

## 한계와 다음 단계

- 고객 15명·6개월짜리 실습 데이터라 한 명만 달라져도 비율이 크게 움직여요.
- 2024-02는 주문 기록이 11일에서 끝나 월 전체인지 확인이 필요해요.
- `order_items`의 단가가 정가와 맞지 않아, 상품별 매출은 원천 데이터를 확인한 뒤 다시 계산해야 해요.
- 다음 단계: 주문 채널 열이 생기면 `customer_mart`에 채널별 구매 횟수를 넣고, Q5를 채널별 퍼널로 넓혀요.
