# [과제] Amazon 판매 데이터로 추천 시스템 설계하기

AI 데이터 인텔리전스 2기 · SQL 데이터 분석 · 모듈 과제 · 2026-12-01 · 지종우

같은 Amazon 판매 데이터를 **숫자 → 비교 → 글 → 사람**의 네 가지 관점에서 읽어, 고객의 서로 다른 순간을 돕는 추천 시스템 5개를 SQL로 설계하고 **BigQuery에서 실행**했습니다.

## 한눈에 보기

| # | 추천 시스템 이름 | 테마 (사용자에게 주는 가치) | 쓴 데이터 | 핵심 SQL |
|---|---|---|---|---|
| 1 | "내 예산에 맞는 인기 상품이에요" | 예산을 고른 고객에게 그 가격대의 인기 상품 | 가격, 리뷰 수 | CASE WHEN, ROW_NUMBER(PARTITION BY) |
| 2 | "코너별 평점 1등 상품이에요" | 보고 있는 카테고리의 믿을 만한 1등 | 카테고리, 평점, 리뷰 수 | COUNT(*) OVER, ROW_NUMBER |
| 3 | "평소보다 더 깎아 주는 상품이에요" | 같은 종류 평균보다 더 싼 진짜 할인 | 할인율, 카테고리 평균 | WITH + GROUP BY + JOIN |
| 4 | "산 사람들이 '가성비'라고 말한 상품이에요" | 구매자가 직접 "돈 값 한다"고 쓴 상품 | 리뷰 제목(글) | UNNEST(SPLIT), LOWER, COUNT(CASE WHEN) |
| 5 | "이 상품을 리뷰한 사람들이 함께 리뷰한 상품이에요" | 같은 사람이 함께 관심 가진 상품 | 리뷰어 명단(사람) | UNNEST(SPLIT), SELF JOIN |

5개는 WHERE 조건만 바꾼 변형이 아니라, 서로 다른 데이터와 서로 다른 SQL 구조를 씁니다.

## 제출 자료

| 파일 | 내용 |
|---|---|
| `README.md` | 제출본 — 추천 시스템 1~5 (이름 · 테마 · 구현 로직 · 결과) + BigQuery 실행 화면 |
| `sql/` | BigQuery에서 실행한 SQL 원본 (`00_view.sql` 공통 뷰, `01~05` 추천 시스템, `99_eda.sql` 데이터 탐색) |
| `images/` | BigQuery 실행 화면 캡처 |
| `amazon_recommendation_sql.ipynb` | 같은 SQL을 DuckDB로 다시 실행한 재현 노트북 (모든 셀 실행 결과 · 검증 쿼리 · 그래프 포함) |
| `amazon.csv` | 원본 데이터 (1,465줄 × 16열) |

## 데이터와 실행 환경

- 데이터: [Kaggle · Amazon Sales Dataset](https://www.kaggle.com/datasets/karkavelrajaj/amazon-sales-dataset) `amazon.csv`
- 제출 실행: **BigQuery** — 원본을 그대로 `amazon_lab.amazon` 표로 올리고(16열 모두 STRING), 뷰 `amazon_lab.amazon_clean`을 만든 뒤 추천 쿼리를 실행
- 재현: **DuckDB**(LMS SQL Lab과 같은 엔진) — 노트북에서 같은 SQL을 실행. 다른 점은 표 이름 앞의 `amazon_lab.`이 없다는 것뿐
- 실행 방법: BigQuery는 `sql/00_view.sql` → `01~05` 순서로 실행. 노트북은 `amazon.csv`를 같은 폴더에 두고 Restart → Run All

---

## 1. 데이터 이해

원본을 그대로 보면 세 가지 문제가 있어요.

1. **숫자가 글자예요** — `₹399`, `₹1,099`, `64%`, `24,269`처럼 기호가 붙어 있어 그대로는 평균·비교가 안 돼요. 평점이 `|`인 줄 1개, 리뷰 수가 빈 줄 2개도 있어요.
2. **같은 상품이 여러 줄이에요** — 1,465줄인데 상품은 1,351개예요.
3. **색상만 다른 옵션이 따로 있어요** — 리뷰어 명단(`user_id`)까지 똑같은 옵션 상품이 따로 들어 있어요.

정리한 뒤(아래 공통 준비) 과제 팁의 `SPLIT` · `UNNEST` · `ARRAY_LENGTH`로 데이터를 살펴봤어요 (`sql/99_eda.sql`).

![데이터 탐색 1 — 전체 모습](images/bq_eda1.jpg)

- 상품 1,188개, 세부 카테고리 210개. 평균 할인율이 **46.3%**로 높아서, "할인율이 높다"만으로는 특별한 상품을 고르기 어려워요 → 추천 3
- 평균 평점 **4.08**, 4.5 이상은 93개뿐이에요. 평점 차이가 작아서 평점 하나로는 변별력이 약해요 → 리뷰 수(추천 1·2), 리뷰 글(추천 4)을 함께 씀
- 데이터에 담긴 리뷰어는 상품당 평균 **7.8명** (`ARRAY_LENGTH(SPLIT(user_id, ','))`) → 추천 5의 한계

![데이터 탐색 2 — 카테고리 나눠 보기](images/bq_eda2.jpg)

- `UNNEST(SPLIT(category, '|'))`로 나눠 보면 Home&Kitchen(448) · Electronics(383) · Computers&Accessories(319)가 거의 전부예요. 그래서 추천 2·3은 세부 카테고리 단위로 비교해요.

![데이터 탐색 3 — 가격대별](images/bq_eda3.jpg)

- 5,000루피 이상 상품은 143개(12%)이고 리뷰 수 합계도 다른 가격대의 1/3~1/6이에요. 리뷰 수로 전체 순위를 매기면 비싼 상품이 거의 안 나와요 → 추천 1

## 2. 공통 준비 — 정리된 뷰 `amazon_clean`

세 문제를 한 번에 정리하는 뷰를 만들고, 추천 1~5가 모두 이 뷰를 써요. 전처리를 한곳에 모아서 쿼리마다 같은 정리 코드를 반복하지 않아요.

| 단계 | 하는 일 | 쓴 문법 |
|---|---|---|
| step1 | `₹`, `,`, `%`를 지우고 숫자로, 평점 `\|`는 NULL | REPLACE, CAST, CASE WHEN |
| step2 | 같은 상품 여러 줄 중 1줄만 (리뷰 수 많은 줄 → 할인율 큰 줄 → user_id 순) | ROW_NUMBER() OVER (PARTITION BY product_id …) |
| step3 | 리뷰어 명단이 같은 옵션 중 1개만 | ROW_NUMBER() OVER (PARTITION BY user_id …) |

```sql
CREATE OR REPLACE VIEW amazon_lab.amazon_clean AS
WITH step1 AS (          -- ① 글자로 된 숫자를 진짜 숫자로 바꾸기
  SELECT
    product_id,
    product_name,
    category,
    CAST(REPLACE(REPLACE(discounted_price, '₹', ''), ',', '') AS NUMERIC) AS price,
    CAST(REPLACE(REPLACE(actual_price, '₹', ''), ',', '') AS NUMERIC)     AS list_price,
    CAST(REPLACE(discount_percentage, '%', '') AS NUMERIC)                AS discount_pct,
    CAST(CASE WHEN rating = '|' THEN NULL ELSE rating END AS NUMERIC)     AS rating,
    CAST(REPLACE(rating_count, ',', '') AS NUMERIC)                       AS rating_count,
    user_id,
    review_title
  FROM amazon_lab.amazon
),
step2 AS (               -- ② 같은 상품이 여러 줄이면 번호 매기기 (동점이면 할인율 큰 줄 → user_id 순)
  SELECT
    *,
    ROW_NUMBER() OVER (PARTITION BY product_id
                       ORDER BY rating_count DESC, discount_pct DESC, user_id) AS dup_no
  FROM step1
),
step3 AS (               -- ③ 색상만 다른 옵션(리뷰어 명단이 똑같음)도 번호 매기기
  SELECT
    *,
    ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY rating_count DESC, product_id) AS option_no
  FROM step2
  WHERE dup_no = 1
)
SELECT product_id, product_name, category, price, list_price,
       discount_pct, rating, rating_count, user_id, review_title
FROM step3
WHERE option_no = 1;
```

![BigQuery — 뷰 만들기](images/bq_00_view_create.jpg)

![BigQuery — 1,465줄 → 1,188개 확인](images/bq_00_view_count.jpg)

원본 1,465줄이 1,188개 상품으로 정리됐어요. step2의 정렬 기준을 3개나 둔 이유는 [4. 검증](#4-검증)에 있어요.

---

## 3. 추천 시스템

### 추천 시스템 1

**1. 추천 시스템 이름**

➜ "내 예산에 맞는 인기 상품이에요" (가격대별 인기 TOP 3 추천 시스템)

**2. 추천 시스템의 테마**

➜ 고객이 예산(500루피 미만 / 500~5,000루피 / 5,000루피 이상)을 고르면, 그 가격대에서 리뷰가 가장 많은(가장 많이 산) 상품 3개를 보여 줘요. 전체 리뷰 순위는 싼 케이블·이어폰이 다 차지해서, 비싼 물건을 사려는 고객은 쓸 만한 추천을 받기 어렵기 때문이에요.

**3. 구현 로직**

➜ ① `CASE WHEN`으로 가격대 이름 붙이기 → ② 평점 4.0 이상만 남기기(많이 팔렸어도 평가가 나쁜 상품 제외) → ③ `ROW_NUMBER() OVER (PARTITION BY 가격대 ORDER BY 리뷰 수 DESC)`로 가격대 안에서 순위 매기기 → ④ 3위까지 출력

```sql
WITH banded AS (            -- 가격대 이름 붙이기
  SELECT
    product_name,
    price,
    rating,
    rating_count,
    CASE
      WHEN price < 500  THEN '1) 500루피 미만'
      WHEN price < 5000 THEN '2) 500~5,000루피'
      ELSE                   '3) 5,000루피 이상'
    END AS price_band
  FROM amazon_lab.amazon_clean
  WHERE rating >= 4.0
    AND rating_count IS NOT NULL
),
ranked AS (                 -- 가격대 안에서 리뷰 수 순위
  SELECT
    *,
    ROW_NUMBER() OVER (PARTITION BY price_band ORDER BY rating_count DESC) AS rank_in_band
  FROM banded
)
SELECT price_band, rank_in_band, product_name, price, rating, rating_count
FROM ranked
WHERE rank_in_band <= 3
ORDER BY price_band, rank_in_band;
```

**4. 결과**

![추천 시스템 1 BigQuery 실행 결과](images/bq_rec1.jpg)

| 가격대 | 1위 | 2위 | 3위 |
|---|---|---|---|
| 500루피 미만 | Amazon Basics HDMI 케이블 (309루피 · 리뷰 426,973) | boAt Bassheads 100 이어폰 (349 · 363,713) | Pigeon 미니 다지기 (199 · 270,563) |
| 500~5,000루피 | boAt Bassheads 225 이어폰 (699 · 273,189) | SanDisk Extreme 64GB SD카드 (939 · 205,052) | JBL C100SI 이어폰 (599 · 192,590) |
| 5,000루피 이상 | Redmi 9A Sport 스마트폰 (6,499 · 313,836) | WD My Passport 2TB 외장하드 (5,599 · 73,005) | OPPO A31 스마트폰 (12,490 · 58,506) |

➜ 가격대마다 3개씩, 모두 9개가 나왔어요. 가격대를 나누지 않고 리뷰 순으로만 10개를 뽑으면 5,000루피 이상 상품은 1개뿐이지만, 나누고 나니 스마트폰 2개와 외장하드도 추천돼요. 예산을 고르는 화면에 바로 쓸 수 있어요.

### 추천 시스템 2

**1. 추천 시스템 이름**

➜ "코너별 평점 1등 상품이에요" (카테고리별 베스트 1 추천 시스템)

**2. 추천 시스템의 테마**

➜ 마트 코너마다 붙은 "이 코너 1등"처럼, 고객이 보고 있는 카테고리에서 평점이 가장 높은 상품 1개를 보여 줘요. 카테고리마다 1개씩이라 한 종류(케이블 등)가 추천을 독차지하지 않아요.

**3. 구현 로직**

➜ ① `COUNT(*) OVER (PARTITION BY category)`로 카테고리 상품 수를 **필터 전에** 붙이기 → ② 리뷰 1,000개 이상(리뷰 몇 개뿐인 5.0점 제외) + 상품 10개 이상인 카테고리(혼자 1등 제외)만 남기기 → ③ `ROW_NUMBER() OVER (PARTITION BY category ORDER BY rating DESC, rating_count DESC)`로 카테고리 안 순위(평점이 같으면 리뷰 많은 쪽) → ④ 1위만 출력

```sql
WITH counted AS (           -- 카테고리마다 상품이 몇 개인지 붙이기
  SELECT
    *,
    COUNT(*) OVER (PARTITION BY category) AS products_in_category
  FROM amazon_lab.amazon_clean
),
ranked AS (                 -- 카테고리 안에서 평점 순위 (동점이면 리뷰 많은 쪽)
  SELECT
    *,
    ROW_NUMBER() OVER (PARTITION BY category ORDER BY rating DESC, rating_count DESC) AS rank_in_category
  FROM counted
  WHERE rating_count >= 1000        -- 리뷰 1,000개 미만은 제외
    AND products_in_category >= 10  -- 상품 10개 이상인 카테고리만
)
SELECT category, products_in_category, product_name, price, rating, rating_count
FROM ranked
WHERE rank_in_category = 1
ORDER BY products_in_category DESC, category;
```

**4. 결과**

![추천 시스템 2 BigQuery 실행 결과](images/bq_rec2.jpg)

| 카테고리 (상품 수) | 1등 상품 | 가격 | 평점 | 리뷰 수 |
|---|---|---|---|---|
| USB 케이블 (109) | AmazonBasics USB 2.0 프린터 케이블 | 209 | 4.5 | 107,687 |
| TV 리모컨 (48) | 소니 TV용 만능 리모컨 | 239 | 4.4 | 2,640 |
| 유선 이어폰 (47) | boAt Bassheads 102 | 399 | 4.2 | 76,042 |
| 스마트워치 (42) | Fire-Boltt Phoenix | 1,998 | 4.3 | 27,709 |
| TV (38) | 소니 브라비아 65인치 4K TV | 77,990 | 4.7 | 5,935 |

➜ 34줄이 나왔고, 34개 카테고리에 정확히 1개씩이에요(위 표는 앞 5줄). TV 코너 1등은 77,990루피 소니 TV인데, 리뷰 수 순서인 추천 1에서는 나오지 않던 상품이에요. 리뷰 수 기준 없이 평점 순으로만 보면 리뷰가 23개, 5개뿐인 상품이 5.0점으로 1·2위를 차지해서 리뷰 1,000개 기준을 넣었어요.

### 추천 시스템 3

**1. 추천 시스템 이름**

➜ "평소보다 더 깎아 주는 상품이에요" (카테고리 평균 대비 추가 할인 추천 시스템)

**2. 추천 시스템의 테마**

➜ 할인율 숫자 그대로가 아니라 "같은 종류 평균보다 얼마나 더 싼가"로 진짜 할인을 찾아 줘요. 평점도 그 카테고리 평균 이상인 상품만 골라서, 싸면서 괜찮은 상품만 보여 줘요.

**3. 구현 로직**

➜ ① WITH에서 카테고리별 상품 수 · 평균 할인율 · 평균 평점 구하기(GROUP BY) → ② 상품 표와 카테고리로 JOIN → ③ `내 할인율 − 카테고리 평균` = 추가 할인 계산 → ④ 상품 10개 이상 카테고리, 평점 ≥ 카테고리 평균, 리뷰 1,000개 이상만 → ⑤ 추가 할인이 큰 순서로 10개

```sql
WITH category_avg AS (      -- 카테고리별 평균 할인율·평균 평점
  SELECT
    category,
    COUNT(*)                     AS products,
    ROUND(AVG(discount_pct), 1)  AS avg_discount,
    ROUND(AVG(rating), 2)        AS avg_rating
  FROM amazon_lab.amazon_clean
  GROUP BY category
)
SELECT
  a.product_name,
  a.price,
  a.list_price,
  a.discount_pct,
  c.avg_discount,
  ROUND(a.discount_pct - c.avg_discount, 1) AS extra_discount,
  a.rating,
  c.avg_rating,
  a.rating_count
FROM amazon_lab.amazon_clean AS a
JOIN category_avg AS c
  ON a.category = c.category
WHERE c.products >= 10            -- 비교할 상품이 충분한 카테고리만
  AND a.rating >= c.avg_rating    -- 평점은 카테고리 평균 이상
  AND a.rating_count >= 1000      -- 리뷰 1,000개 이상
ORDER BY extra_discount DESC, a.rating_count DESC
LIMIT 10;
```

**4. 결과**

![추천 시스템 3 BigQuery 실행 결과](images/bq_rec3.jpg)

| 순위 | 상품 | 할인율 | 카테고리 평균 | 추가 할인 | 평점 |
|---|---|---|---|---|---|
| 1 | iBELL 샌드위치 메이커 | 68% | 32.4% | +35.6%p | 4.1 |
| 2 | 삼성 갤럭시 S20 FE 5G | 49% | 22.4% | +26.6%p | 4.2 |
| 3 | Posh HDMI 케이블 1.5m | 83% | 57.8% | +25.2%p | 4.3 |
| 4 | Fire-Boltt Ninja Call Pro Plus 스마트워치 | 91% | 66.1% | +24.9%p | 4.2 |
| 5 | iFFALCON 32인치 TV | 64% | 41.3% | +22.7%p | 4.2 |

➜ 2위 갤럭시 S20 FE는 할인율 49%만 보면 평범하지만, 스마트폰 평균(22.4%)보다 26.6%p나 더 싸요. 카테고리 평균 할인율이 스마트워치 66.1%, 스마트폰 22.4%처럼 3배 가까이 차이 나서, 할인율 순서로만 뽑으면 원래 많이 깎는 종류만 올라와요. 그래서 평균과의 차이로 비교했어요.

### 추천 시스템 4

**1. 추천 시스템 이름**

➜ "산 사람들이 '가성비'라고 말한 상품이에요" (리뷰 문장 기반 가성비 추천 시스템)

**2. 추천 시스템의 테마**

➜ 평점 숫자가 아니라 구매자가 직접 쓴 리뷰 제목에서 "Value for money / worth(돈 값 한다)"라고 말한 횟수로 추천해요. 숫자로는 알 수 없는 실제 구매자의 목소리를 근거로 한 추천이에요.

**3. 구현 로직**

➜ ① 과제 팁의 `UNNEST(SPLIT(review_title, ','))`로 리뷰 제목을 1줄에 1개씩 나누기 → ② `LOWER`로 전부 소문자로 바꿔 대소문자 차이 없애기 → ③ `COUNT(CASE WHEN … THEN 1 END)`로 가성비 제목 수 세기('not worth'는 빼기) → ④ 평점 4.0 이상, 리뷰 1,000개 이상만 → ⑤ 가성비 제목이 많은 순서로 10개

```sql
WITH titles AS (            -- 리뷰 제목을 쉼표로 나눠 1줄에 1개씩
  SELECT
    product_id,
    product_name,
    rating,
    rating_count,
    title
  FROM amazon_lab.amazon_clean, UNNEST(SPLIT(review_title, ',')) AS title
),
counted AS (                -- 상품마다 '가성비' 제목이 몇 개인지 세기
  SELECT
    product_id,
    product_name,
    rating,
    rating_count,
    COUNT(*) AS total_titles,
    COUNT(CASE WHEN (LOWER(title) LIKE '%value for money%' OR LOWER(title) LIKE '%worth%')
                AND LOWER(title) NOT LIKE '%not worth%' THEN 1 END) AS value_titles
  FROM titles
  GROUP BY product_id, product_name, rating, rating_count
)
SELECT product_name, rating, rating_count, value_titles, total_titles
FROM counted
WHERE rating >= 4.0
  AND rating_count >= 1000
ORDER BY value_titles DESC, rating DESC, rating_count DESC
LIMIT 10;
```

**4. 결과**

![추천 시스템 4 BigQuery 실행 결과](images/bq_rec4.jpg)

| 순위 | 상품 | 평점 | 리뷰 수 | 가성비 제목 / 전체 |
|---|---|---|---|---|
| 1 | Racold Eterno Pro 25L 온수기 | 4.2 | 3,195 | 4 / 10 |
| 2 | Spigen EZ Fit 강화유리 보호필름 | 4.6 | 6,129 | 3 / 9 |
| 3 | Luxor 5과목 줄공책 | 4.4 | 8,053 | 3 / 8 |
| 4 | Redmi 50인치 4K TV | 4.2 | 45,238 | 3 / 8 |
| 5 | Gizga 청소 키트 | 4.2 | 24,432 | 3 / 8 |

➜ 1위 온수기는 리뷰 제목 10개 중 4개가 "돈 값 한다"는 내용이에요. 4위 Redmi TV는 비싼 물건인데도 가성비 제목이 3개 나왔어요. LOWER 없이 찾으면 대문자로 시작하는 'Value for money'를 놓쳐 73개만 잡히고, LOWER를 쓰면 347개가 잡혀요. 'Not worth it' 같은 반대 뜻 제목 16개는 NOT LIKE로 뺐어요.

### 추천 시스템 5

**1. 추천 시스템 이름**

➜ "이 상품을 리뷰한 사람들이 함께 리뷰한 상품이에요" (함께 리뷰한 상품 추천 시스템)

**2. 추천 시스템의 테마**

➜ 쇼핑몰의 "이 상품을 산 사람이 함께 본 상품"처럼, 기준 상품(Philips 스팀다리미)을 리뷰한 사람이 다른 어떤 상품도 리뷰했는지로 함께 관심 가질 만한 상품을 추천해요. 상품 정보가 아니라 **사람의 행동**을 근거로 한 추천이에요.

**3. 구현 로직**

➜ ① 과제 팁의 `UNNEST(SPLIT(user_id, ','))`로 상품 1개 × 리뷰어 1명 = 1줄로 펼치기 → ② 같은 표를 a, b로 두 번 쓰는 SELF JOIN으로 "같은 사람"끼리 잇기 → ③ `a.product_id != b.product_id`로 자기 자신 빼기 → ④ 기준 상품(B008QTK47Q)을 정하고 겹치는 리뷰어 수가 많은 순서로 출력

```sql
WITH reviewers AS (         -- 상품 1개 × 리뷰어 1명 = 1줄로 펼치기
  SELECT product_id, product_name, uid
  FROM amazon_lab.amazon_clean, UNNEST(SPLIT(user_id, ',')) AS uid
)
SELECT
  b.product_name AS together_product,
  COUNT(*)       AS shared_reviewers
FROM reviewers AS a
JOIN reviewers AS b
  ON a.uid = b.uid                    -- 같은 사람이
 AND a.product_id != b.product_id     -- 다른 상품도 리뷰했으면
WHERE a.product_id = 'B008QTK47Q'     -- 기준 상품: Philips 스팀다리미
GROUP BY b.product_name
ORDER BY shared_reviewers DESC, b.product_name
LIMIT 10;
```

**4. 결과**

![추천 시스템 5 BigQuery 실행 결과](images/bq_rec5.jpg)

| 함께 리뷰한 상품 | 겹치는 리뷰어 |
|---|---|
| AmazonBasics 마이크로 USB 고속충전 케이블 | 1 |
| Ambrane 20000mAh 보조배터리 | 1 |
| Philips PowerPro FC9352 진공청소기 | 1 |
| SanDisk Ultra Dual 64GB OTG USB | 1 |
| Sennheiser CX 80S 유선 이어폰 | 1 |
| WD My Passport 2TB 외장하드 | 1 |

➜ 스팀다리미를 리뷰한 사람이 같은 Philips 브랜드 청소기와 생활 전자기기도 리뷰했어요. 자기 자신을 빼지 않으면 기준 상품이 겹치는 리뷰어 8명으로 1등이 돼서 `!=` 조건을 넣었어요. 숫자가 모두 1인 이유는 이 데이터에 상품당 리뷰어가 평균 7.8명만 담겨 있기 때문이에요. 리뷰어가 더 많은 실제 서비스 데이터라면 순위가 더 뚜렷해져요.

---

## 4. 검증

**BigQuery와 DuckDB 결과 대조** — 같은 SQL을 BigQuery와 DuckDB에서 실행하고, BigQuery 결과를 JSON으로 받아 한 줄씩 비교했어요. 뷰 1,188개, 추천 1(9줄) · 2(34줄) · 3(10줄) · 4(10줄) · 5(6줄)가 모두 같았어요.

**실행할 때마다 결과가 바뀌던 문제** — 처음 뷰는 step2 정렬이 `rating_count DESC` 하나뿐이었어요. BigQuery에서 같은 뷰로 두 번 계산했더니 스마트워치 평균 할인율이 한 번은 66.38%, 한 번은 66.1%로 달랐어요. 리뷰 수가 가장 많은 줄이 2개 이상인데 할인율이나 리뷰어 명단이 서로 다른 상품이 6개 있었고, ROW_NUMBER는 동점이면 아무 줄이나 1번으로 고를 수 있기 때문이에요. 정렬에 `discount_pct DESC, user_id`를 더해 동점을 없앤 뒤로는 몇 번을 실행해도 결과가 같아요. (노트북 4장에서 그 6개 상품을 확인할 수 있어요.)

## 5. 종합

| 고객의 순간 | 추천 시스템 | 근거 데이터 |
|---|---|---|
| 예산을 정하고 둘러볼 때 | 1. 내 예산에 맞는 인기 상품 | 가격 + 리뷰 수 |
| 특정 코너(카테고리)를 볼 때 | 2. 코너별 평점 1등 | 카테고리 + 평점 |
| 할인 상품을 찾을 때 | 3. 평소보다 더 깎아 주는 상품 | 할인율 vs 카테고리 평균 |
| "돈 값 하나?" 고민할 때 | 4. 가성비라고 말한 상품 | 리뷰 제목(글) |
| 한 상품을 보고 있을 때 | 5. 함께 리뷰한 상품 | 리뷰어 명단(사람) |

**한계**
- 리뷰어가 상품마다 8명 정도만 담겨 있어서 추천 5의 숫자가 작아요.
- 날짜 정보가 없어서 "요즘 뜨는 상품"이나 시간대별 추천은 할 수 없어요.
- 리뷰 제목 안에 쉼표가 있으면 SPLIT에서 제목 하나가 둘로 나뉠 수 있어요.
- 옵션 정리는 리뷰어 명단이 완전히 같을 때만 합쳐요. 조금 다르면 남아 있을 수 있어요.
