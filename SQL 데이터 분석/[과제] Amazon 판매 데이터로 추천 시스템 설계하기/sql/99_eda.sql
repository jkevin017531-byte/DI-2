-- ============================================================
-- 데이터 이해 — 탐색 쿼리 3개
-- 과제 팁의 SPLIT · UNNEST · ARRAY_LENGTH 활용
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

-- [데이터 탐색 1] 전체 모습 한눈에 보기
SELECT
  COUNT(*)                                          AS products,       -- 상품 수
  COUNT(DISTINCT category)                          AS categories,     -- 세부 카테고리 수
  ROUND(AVG(price), 0)                              AS avg_price,      -- 평균 가격(루피)
  ROUND(AVG(discount_pct), 1)                       AS avg_discount,   -- 평균 할인율(%)
  ROUND(AVG(rating), 2)                             AS avg_rating,     -- 평균 평점
  COUNT(CASE WHEN rating >= 4.5 THEN 1 END)         AS rating_45_up,   -- 평점 4.5 이상 상품 수
  ROUND(AVG(ARRAY_LENGTH(SPLIT(user_id, ','))), 1)  AS avg_reviewers   -- 상품당 리뷰어 수(데이터에 담긴)
FROM amazon_lab.amazon_clean;

-- [데이터 탐색 2] 카테고리를 | 기준으로 나눠서, 어떤 분류에 상품이 많은지 보기
SELECT category_value, COUNT(*) AS products
FROM amazon_lab.amazon_clean, UNNEST(SPLIT(category, '|')) AS category_value
GROUP BY category_value
ORDER BY products DESC, category_value
LIMIT 10;

-- [데이터 탐색 3] 가격대별 상품 수·할인율·평점·리뷰 수
SELECT
  CASE
    WHEN price < 500  THEN '1) 500루피 미만'
    WHEN price < 5000 THEN '2) 500~5,000루피'
    ELSE                   '3) 5,000루피 이상'
  END                          AS price_band,
  COUNT(*)                     AS products,
  ROUND(AVG(discount_pct), 1)  AS avg_discount,
  ROUND(AVG(rating), 2)        AS avg_rating,
  SUM(rating_count)            AS total_reviews
FROM amazon_lab.amazon_clean
GROUP BY price_band
ORDER BY price_band;
