-- =====================================================================
-- analysis.sql — 비즈니스 질문 5개 (schema.sql·marts.sql 실행 후)
--   각 쿼리 위에 답(인사이트)과 제안 액션을 적었습니다.
-- =====================================================================

-- Q1. 월별 매출은 성장하고 있나?
-- 사용: monthly_mart · 윈도우 함수 LAG(전월 대비) · AVG() OVER (ROWS …)(3개월 이동평균) · SUM() OVER(누적)
-- 💡 1월까지는 이동평균 기준으로 꾸준히 성장했어요. 2월 급감은 덜 찬 달일 수 있어 바로 '위기'로 판단하면 안 돼요.
-- 👉 진행 중인 달은 일평균 매출로 비교하는 규칙을 월간 리포트에 넣어요.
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
ORDER BY month;

-- Q2. 매출은 첫 구매와 재구매 중 어디서 나오나?
-- 사용: monthly_mart · ROW_NUMBER() OVER (PARTITION BY customer_id …)로 몇 번째 주문인지 표시(마트 안) · CASE 집계 · CROSS JOIN
-- 💡 2024년 들어 새로 첫 구매한 고객이 한 명도 없어요. 지금 매출은 기존 고객의 재구매로 버티고 있어요.
-- 👉 신규 고객 첫 구매 쿠폰을 만들고, 2024년 들어 신규 유입이 끊긴 원인(광고·유입 채널)을 점검해요.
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
ORDER BY m.month;

-- Q3. 어떤 카테고리가 팔리고, 취소·반품과 가격 이상은 어디에 몰리나?
-- 사용: product_mart · RANK() · SUM() OVER ()(비중) · CASE 집계 · 정가 대비 단가 차이(데이터 검증)
-- 💡 `order_items`의 단가가 상품 정가와 크게 어긋나서 상품·카테고리별 '매출'은 그대로 믿기 어려워요. 수량 기준으로는 Sneakers가 1위예요.
-- 👉 주문 단가가 정가와 ±50% 넘게 다르면 표시하는 검증 규칙을 마트에 넣고, 원천 데이터 담당자에게 확인을 요청해요.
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
ORDER BY 매출순위;

-- Q4. 회원 등급(grade)은 실제 고객 가치를 반영하나?
-- 사용: customer_mart · 마트의 RFM 세그먼트 재사용 · GROUP BY 집계 · COALESCE(등급 NULL 처리) · STRING_AGG
-- 💡 평균은 등급 순서대로지만, 고객 한 명씩 보면 등급이 핵심 고객을 잘 가려내지 못해요.
-- 👉 등급을 정할 때 최근 구매일과 취소·반품 횟수를 넣고, 분기마다 다시 계산해요.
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
ORDER BY 평균구매액 DESC;

-- Q5. 주문 중 웹 로그로 추적되는 것은 얼마나 되나?
-- 사용: 원천 테이블(orders·events) · LEFT JOIN(같은 고객·같은 날 웹 구매 찾기) · CASE 분류 · SUM(COUNT()) OVER ()(비중)
-- 💡 웹 퍼널로 설명되는 주문은 4건 중 1건뿐이에요. 웹 로그만으로 '고객이 어디서 사는지'를 판단하면 대부분을 놓쳐요.
-- 👉 `orders` 테이블에 주문 채널(웹·앱·전화) 열을 추가하고, 앱에도 같은 행동 이벤트를 수집해요.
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
ORDER BY 주문수 DESC;

-- 검증: 마트 3종의 매출 합계가 원본 순매출과 같은지
SELECT
  (SELECT SUM(amount) FROM project_name.dataset_name.orders
    WHERE status NOT IN ('Cancelled','Returned') AND amount IS NOT NULL) AS 원본_순매출,
  (SELECT SUM(total_spent) FROM project_name.dataset_name.customer_mart)                     AS customer_mart_합계,
  (SELECT SUM(revenue) FROM project_name.dataset_name.monthly_mart)                          AS monthly_mart_합계,
  (SELECT SUM(revenue) FROM project_name.dataset_name.product_mart)                          AS product_mart_합계,
  (SELECT COUNT(*) FROM project_name.dataset_name.customer_mart)                             AS 고객행수,
  (SELECT COUNT(*) FROM project_name.dataset_name.product_mart)                              AS 상품행수;
