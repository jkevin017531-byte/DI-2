-- ============================================================
-- 추천 시스템 5 — "이 상품을 리뷰한 사람들이 함께 리뷰한 상품이에요"
-- 같은 리뷰어가 리뷰한 다른 상품 (기준 상품: Philips 스팀다리미)
-- 실행 환경: BigQuery (데이터셋 amazon_lab)
-- ============================================================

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
