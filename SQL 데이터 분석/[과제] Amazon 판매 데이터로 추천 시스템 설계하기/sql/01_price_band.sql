-- ============================================================
-- 추천 시스템 1 — "내 예산에 맞는 인기 상품이에요"
-- 가격대(500 미만 / 500~5,000 / 5,000 이상)마다 리뷰가 가장 많은 상품 TOP 3
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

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
