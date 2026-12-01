-- ============================================================
-- 추천 시스템 3 — "평소보다 더 깎아 주는 상품이에요"
-- 내 할인율 − 카테고리 평균 할인율 = 추가 할인이 큰 상품 TOP 10
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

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
