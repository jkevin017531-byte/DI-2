-- ============================================================
-- 공통 준비 — 정리된 뷰 amazon_clean
-- ① 글자 숫자 → 숫자  ② 같은 상품 여러 줄 → 1줄  ③ 색상 옵션 → 1개 (원본 1,465줄 → 1,188개 상품)
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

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


-- 확인: 1,465 → 1,188이 나오면 정상
SELECT
  (SELECT COUNT(*) FROM amazon_lab.amazon)       AS raw_rows,
  (SELECT COUNT(*) FROM amazon_lab.amazon_clean) AS clean_products;
