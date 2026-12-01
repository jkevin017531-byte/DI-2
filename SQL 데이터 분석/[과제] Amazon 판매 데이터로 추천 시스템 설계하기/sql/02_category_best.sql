-- ============================================================
-- 추천 시스템 2 — "코너별 평점 1등 상품이에요"
-- 상품 10개 이상 카테고리마다 평점 1등 (리뷰 1,000개 이상)
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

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
