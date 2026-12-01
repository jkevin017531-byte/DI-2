-- ============================================================
-- 추천 시스템 4 — "산 사람들이 '가성비'라고 말한 상품이에요"
-- 리뷰 제목에서 value for money / worth 언급 수가 많은 상품 TOP 10
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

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
