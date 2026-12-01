-- =====================================================================
-- 오늘의 과제 — 고객 행동 인사이트 리포트 (SQL 실무 — 사용자 행동 지표 분석)
-- 실행 환경: LMS(DuckDB). 5강 실습의 [C1]~[C4] 준비 셀로
--            customers·orders·events 테이블을 만든 뒤 위에서부터 실행합니다.
-- BigQuery : 날짜 함수만 각 줄의 /* BigQuery: … */ 주석대로 바꿉니다.
-- =====================================================================

-- Q1. 모두몰의 기본 체력은 어느 정도인가?
-- 기법: 기본 지표 — PV·UV·ARPU·ARPPU·취소반품율 (CTE 3단계, COUNT(DISTINCT))
-- 💡 거의 모든 고객(15명 중 14명)이 한 번 이상 샀지만, 주문 5건 중 1건은 취소·반품으로 매출이 사라져요.
-- 👉 취소·반품할 때 사유를 꼭 고르게 해서, 많이 나온 사유 3가지부터 줄여요.
WITH traffic AS (            -- 1) 웹 트래픽: 상품 조회 PV·UV, 전체 활성 사용자
  SELECT
    COUNT(CASE WHEN event_type = 'view' THEN 1 END)                    AS pv_view,
    COUNT(DISTINCT CASE WHEN event_type = 'view' THEN customer_id END) AS uv_view,
    COUNT(DISTINCT customer_id)                                        AS active_users
  FROM project_name.dataset_name.events
), sales AS (                -- 2) 매출: 취소·반품 제외 매출과 구매 사용자
  SELECT
    SUM(amount)                 AS revenue,
    COUNT(DISTINCT customer_id) AS paying_users
  FROM project_name.dataset_name.orders
  WHERE status NOT IN ('Cancelled', 'Returned')
    AND amount IS NOT NULL
), cancel AS (               -- 3) 취소·반품율: 전체 주문 중 취소·반품 비중
  SELECT
    COUNT(*)                                                         AS all_orders,
    COUNT(CASE WHEN status IN ('Cancelled', 'Returned') THEN 1 END) AS bad_orders
  FROM project_name.dataset_name.orders
)
SELECT
  t.pv_view                                              AS PV_상품조회,
  t.uv_view                                              AS UV_조회자,
  ROUND(t.pv_view * 1.0 / t.uv_view, 2)                  AS 인당조회수,
  t.active_users                                         AS 활성사용자,
  s.paying_users                                         AS 구매사용자,
  s.revenue                                              AS 순매출,
  ROUND(s.revenue / NULLIF(t.active_users, 0), 0)        AS ARPU,
  ROUND(s.revenue / NULLIF(s.paying_users, 0), 0)        AS ARPPU,
  ROUND(c.bad_orders * 100.0 / NULLIF(c.all_orders, 0), 1) AS 취소반품율_pct
FROM traffic AS t
CROSS JOIN sales AS s
CROSS JOIN cancel AS c;

-- Q2. 방문에서 구매까지, 어디서 가장 많이 빠지나?
-- 기법: 순차 퍼널 — 시간 순서를 확인한 4단계 CTE + 윈도우 함수(FIRST_VALUE·LAG)
-- 💡 가장 큰 누수는 '상품 조회 → 장바구니'이고, 다시 찾아온 고객은 상품을 보기만 하고 담지 않아요.
-- 👉 상품 상세 페이지에 사이즈 가이드·후기를 보강하고, 다시 온 고객에게는 지난번 본 상품을 첫 화면에 다시 보여 줘요.
WITH first_visit AS (        -- 1) 고객별 첫 방문 시각
  SELECT customer_id, MIN(event_at) AS t_visit
  FROM project_name.dataset_name.events
  WHERE event_type = 'visit'
  GROUP BY customer_id
), first_view AS (           -- 2) 첫 방문 '이후' 첫 상품 조회
  SELECT v.customer_id, MIN(e.event_at) AS t_view
  FROM first_visit AS v
  JOIN project_name.dataset_name.events AS e
    ON e.customer_id = v.customer_id
   AND e.event_type = 'view'
   AND e.event_at >= v.t_visit
  GROUP BY v.customer_id
), first_cart AS (           -- 3) 조회 '이후' 첫 장바구니
  SELECT w.customer_id, MIN(e.event_at) AS t_cart
  FROM first_view AS w
  JOIN project_name.dataset_name.events AS e
    ON e.customer_id = w.customer_id
   AND e.event_type = 'add_to_cart'
   AND e.event_at >= w.t_view
  GROUP BY w.customer_id
), first_buy AS (            -- 4) 장바구니 '이후' 첫 구매
  SELECT c.customer_id, MIN(e.event_at) AS t_buy
  FROM first_cart AS c
  JOIN project_name.dataset_name.events AS e
    ON e.customer_id = c.customer_id
   AND e.event_type = 'purchase'
   AND e.event_at >= c.t_cart
  GROUP BY c.customer_id
), steps AS (                -- 5) 단계별 고유 인원 (세로 퍼널)
  SELECT 1 AS 단계순서, '방문' AS 단계, COUNT(DISTINCT customer_id) AS 인원 FROM first_visit
  UNION ALL SELECT 2, '상품조회', COUNT(DISTINCT customer_id) FROM first_view
  UNION ALL SELECT 3, '장바구니', COUNT(DISTINCT customer_id) FROM first_cart
  UNION ALL SELECT 4, '구매',     COUNT(DISTINCT customer_id) FROM first_buy
)
SELECT
  단계순서,
  단계,
  인원,
  ROUND(인원 * 100.0 / FIRST_VALUE(인원) OVER (ORDER BY 단계순서), 1)          AS 방문대비_pct,
  ROUND(인원 * 100.0 / NULLIF(LAG(인원) OVER (ORDER BY 단계순서), 0), 1)       AS 전단계대비_pct,
  LAG(인원) OVER (ORDER BY 단계순서) - 인원                                    AS 이탈인원
FROM steps
ORDER BY 단계순서;

-- Q2. 방문에서 구매까지, 어디서 가장 많이 빠지나? (보조)
WITH ordered AS (            -- 고객별 행동에 순번을 붙이고, 같은 날 몇 번째 방문인지 표시
  SELECT
    customer_id,
    event_type,
    event_at,
    DENSE_RANK() OVER (PARTITION BY customer_id ORDER BY DATE(event_at)) AS visit_day_no
  FROM project_name.dataset_name.events
), per_day AS (              -- 방문일 단위로 '그날 장바구니·구매까지 갔는가'
  SELECT
    customer_id,
    visit_day_no,
    MAX(CASE WHEN event_type = 'view'        THEN 1 ELSE 0 END) AS did_view,
    MAX(CASE WHEN event_type = 'add_to_cart' THEN 1 ELSE 0 END) AS did_cart,
    MAX(CASE WHEN event_type = 'purchase'    THEN 1 ELSE 0 END) AS did_buy
  FROM ordered
  GROUP BY customer_id, visit_day_no
)
SELECT
  CASE WHEN visit_day_no = 1 THEN '첫 방문일' ELSE '재방문일' END AS 방문구분,
  COUNT(*)                                      AS 방문일수,
  SUM(did_view)                                 AS 조회한날,
  SUM(did_cart)                                 AS 장바구니담은날,
  SUM(did_buy)                                  AS 구매한날,
  ROUND(SUM(did_cart) * 100.0 / COUNT(*), 1)    AS 장바구니도달_pct
FROM per_day
GROUP BY 1
ORDER BY 1 DESC;

-- Q3. 장바구니에 담고 사지 않은 고객은 누구이고, 그 뒤 어떻게 됐나?
-- 기법: 장바구니 이탈 — 고객별 0/1 플래그(MAX(CASE …)) + events·orders 결합(LEFT JOIN)
-- 💡 살 사람은 담고 5분 안에 사요. 담고 나간 고객은 나중에 주문해도 취소로 끝나서, 결제·배송 단계에서 막혔을 가능성이 있어요.
-- 👉 담고 10분 안에 결제하지 않으면 알림을 보내고, 취소된 주문의 사유(가격·배송비·결제 오류)를 확인해요.
WITH cart_flags AS (         -- 1) 고객별 장바구니·웹구매 여부와 첫 장바구니 시각
  SELECT
    customer_id,
    MIN(CASE WHEN event_type = 'add_to_cart' THEN event_at END)  AS first_cart_at,
    MAX(CASE WHEN event_type = 'add_to_cart' THEN 1 ELSE 0 END)  AS did_cart,
    MAX(CASE WHEN event_type = 'purchase'    THEN 1 ELSE 0 END)  AS did_buy
  FROM project_name.dataset_name.events
  GROUP BY customer_id
), abandoners AS (           -- 2) 장바구니는 담았지만 웹 구매 이벤트가 없는 고객
  SELECT customer_id, first_cart_at
  FROM cart_flags
  WHERE did_cart = 1 AND did_buy = 0
)
SELECT                       -- 3) 이 고객들의 '장바구니 이후' 주문 기록을 orders에서 확인
  a.customer_id,
  c.name,
  CAST(a.first_cart_at AS DATE)                        AS 장바구니일,
  o.order_id,
  o.order_date                                         AS 이후주문일,
  o.status                                             AS 주문상태,
  date_diff('day', CAST(a.first_cart_at AS DATE), o.order_date) AS 경과일
  /* BigQuery: DATE_DIFF(o.order_date, DATE(a.first_cart_at), DAY) */
FROM abandoners AS a
JOIN project_name.dataset_name.customers AS c
  ON c.customer_id = a.customer_id
LEFT JOIN project_name.dataset_name.orders AS o
  ON o.customer_id = a.customer_id
 AND o.order_date >= CAST(a.first_cart_at AS DATE)
ORDER BY a.customer_id, o.order_date;

-- Q3. 장바구니에 담고 사지 않은 고객은 누구이고, 그 뒤 어떻게 됐나? (보조)
WITH cart_buy AS (
  SELECT
    customer_id,
    MIN(CASE WHEN event_type = 'add_to_cart' THEN event_at END) AS cart_at,
    MIN(CASE WHEN event_type = 'purchase'    THEN event_at END) AS buy_at
  FROM project_name.dataset_name.events
  GROUP BY customer_id
)
SELECT
  COUNT(cart_at)                                                    AS 장바구니고객,
  COUNT(CASE WHEN buy_at >= cart_at THEN 1 END)                     AS 구매전환고객,
  ROUND(COUNT(CASE WHEN buy_at >= cart_at THEN 1 END) * 100.0
        / NULLIF(COUNT(cart_at), 0), 1)                             AS 장바구니_구매전환_pct,
  ROUND(100 - COUNT(CASE WHEN buy_at >= cart_at THEN 1 END) * 100.0
        / NULLIF(COUNT(cart_at), 0), 1)                             AS 장바구니_이탈_pct,
  ROUND(AVG(CASE WHEN buy_at >= cart_at
                 THEN date_diff('second', cart_at, buy_at) / 60.0 END), 1) AS 평균구매소요_분
  /* BigQuery: TIMESTAMP_DIFF(buy_at, cart_at, SECOND) / 60.0 */
FROM cart_buy;

-- Q4. 처음 온 달이 같은 고객들은 다음 달에도 돌아오나?
-- 기법: 코호트 리텐션 — date_trunc로 첫 활동 월, date_diff로 경과 개월, CASE 피벗
-- 💡 첫 두 달은 절반 정도가 돌아오지만 세 달째에는 아무도 오지 않아요. 2~3개월 사이가 '이탈 절벽'이에요.
-- 👉 첫 방문 후 2개월이 되는 시점에 맞춰 재방문 혜택(쿠폰·신상품 알림)을 보내요.
WITH first_seen AS (         -- 1) 고객별 첫 활동 월 = 코호트
  SELECT
    customer_id,
    CAST(date_trunc('month', MIN(event_at)) AS DATE) AS cohort_month
    /* BigQuery: DATE_TRUNC(DATE(MIN(event_at)), MONTH) */
  FROM project_name.dataset_name.events
  GROUP BY customer_id
), activity AS (             -- 2) 고객별 활동 월 (중복 제거)
  SELECT DISTINCT
    customer_id,
    CAST(date_trunc('month', event_at) AS DATE) AS active_month
    /* BigQuery: DATE_TRUNC(DATE(event_at), MONTH) */
  FROM project_name.dataset_name.events
), offsets AS (              -- 3) 코호트 대비 경과 개월 수
  SELECT
    f.cohort_month,
    a.customer_id,
    date_diff('month', f.cohort_month, a.active_month) AS month_offset
    /* BigQuery: DATE_DIFF(a.active_month, f.cohort_month, MONTH) */
  FROM first_seen AS f
  JOIN activity AS a
    ON a.customer_id = f.customer_id
), last_month AS (           -- 4) 로그의 마지막 달 (이후 구간은 아직 관찰 불가)
  SELECT MAX(active_month) AS end_month FROM activity
), matrix AS (               -- 5) 코호트 × 경과개월 고유 고객 수 (CASE 피벗)
  SELECT
    cohort_month,
    COUNT(DISTINCT CASE WHEN month_offset = 0 THEN customer_id END) AS m0,
    COUNT(DISTINCT CASE WHEN month_offset = 1 THEN customer_id END) AS m1,
    COUNT(DISTINCT CASE WHEN month_offset = 2 THEN customer_id END) AS m2,
    COUNT(DISTINCT CASE WHEN month_offset = 3 THEN customer_id END) AS m3
  FROM offsets
  GROUP BY cohort_month
)
SELECT
  strftime(m.cohort_month, '%Y-%m') AS 코호트,  /* BigQuery: FORMAT_DATE('%Y-%m', m.cohort_month) */
  m.m0                              AS 코호트크기,
  CASE WHEN date_diff('month', m.cohort_month, l.end_month) >= 1
       THEN ROUND(m.m1 * 100.0 / m.m0, 1) END AS 경과1개월_pct,
  CASE WHEN date_diff('month', m.cohort_month, l.end_month) >= 2
       THEN ROUND(m.m2 * 100.0 / m.m0, 1) END AS 경과2개월_pct,
  CASE WHEN date_diff('month', m.cohort_month, l.end_month) >= 3
       THEN ROUND(m.m3 * 100.0 / m.m0, 1) END AS 경과3개월_pct
FROM matrix AS m
CROSS JOIN last_month AS l
ORDER BY m.cohort_month;

-- Q5. 핵심 고객은 누구이고, 놓치면 안 되는 고객은 누구인가?
-- 기법: RFM — 고객별 최근성·빈도·금액을 1~3점으로 바꿔 세그먼트, RANK()·SUM() OVER ()
-- 💡 매출 절반 이상을 4명이 만들어요. 회원 등급만으로는 핵심 고객을 가려낼 수 없어요.
-- 👉 핵심 4명은 신상품 먼저 보여 주기 같은 VIP 관리를 하고, C002에게는 복귀 쿠폰을 보내요. 등급 기준에는 최근 구매일을 넣어요.
WITH rfm_raw AS (            -- 1) 고객별 R·F·M 원값 (취소·반품 제외)
  SELECT
    customer_id,
    date_diff('day', MAX(order_date), DATE '2024-03-01') AS recency_days,
    /* BigQuery: DATE_DIFF(DATE '2024-03-01', MAX(order_date), DAY) */
    COUNT(DISTINCT order_id)                             AS frequency,
    SUM(amount)                                          AS monetary
  FROM project_name.dataset_name.orders
  WHERE status NOT IN ('Cancelled', 'Returned')
    AND amount IS NOT NULL
  GROUP BY customer_id
), rfm_score AS (            -- 2) 1~3점 규칙 점수 (작은 데이터라 동점이 갈리지 않도록 구간 기준 사용)
  SELECT
    *,
    CASE WHEN recency_days <= 60  THEN 3 WHEN recency_days <= 120 THEN 2 ELSE 1 END AS R,
    CASE WHEN frequency    >= 3   THEN 3 WHEN frequency    = 2    THEN 2 ELSE 1 END AS F,
    CASE WHEN monetary     >= 400000 THEN 3 WHEN monetary  >= 150000 THEN 2 ELSE 1 END AS M
  FROM rfm_raw
), segmented AS (            -- 3) 점수 조합으로 세그먼트 부여
  SELECT
    *,
    R + F + M AS RFM합계,
    CASE
      WHEN R = 3 AND F >= 2 AND M >= 2 THEN '① 핵심 고객'
      WHEN R = 1 AND M >= 2            THEN '② 이탈 위험 고가치'
      WHEN F >= 2                      THEN '③ 재구매 경험'
      ELSE '④ 1회 구매'
    END AS 세그먼트
  FROM rfm_score
)
SELECT
  s.세그먼트,
  s.customer_id,
  c.name,
  c.grade                                   AS 회원등급,
  s.recency_days                            AS 최근구매경과일,
  s.frequency                               AS 구매횟수,
  s.monetary                                AS 누적구매액,
  s.R, s.F, s.M, s.RFM합계,
  RANK() OVER (ORDER BY s.monetary DESC)    AS 구매액순위
FROM segmented AS s
JOIN project_name.dataset_name.customers AS c
  ON c.customer_id = s.customer_id
ORDER BY s.세그먼트, s.monetary DESC;

-- Q5. 핵심 고객은 누구이고, 놓치면 안 되는 고객은 누구인가? (보조)
WITH rfm_raw AS (            -- 1) 고객별 R·F·M 원값 (취소·반품 제외)
  SELECT
    customer_id,
    date_diff('day', MAX(order_date), DATE '2024-03-01') AS recency_days,
    /* BigQuery: DATE_DIFF(DATE '2024-03-01', MAX(order_date), DAY) */
    COUNT(DISTINCT order_id)                             AS frequency,
    SUM(amount)                                          AS monetary
  FROM project_name.dataset_name.orders
  WHERE status NOT IN ('Cancelled', 'Returned')
    AND amount IS NOT NULL
  GROUP BY customer_id
), rfm_score AS (            -- 2) 1~3점 규칙 점수 (작은 데이터라 동점이 갈리지 않도록 구간 기준 사용)
  SELECT
    *,
    CASE WHEN recency_days <= 60  THEN 3 WHEN recency_days <= 120 THEN 2 ELSE 1 END AS R,
    CASE WHEN frequency    >= 3   THEN 3 WHEN frequency    = 2    THEN 2 ELSE 1 END AS F,
    CASE WHEN monetary     >= 400000 THEN 3 WHEN monetary  >= 150000 THEN 2 ELSE 1 END AS M
  FROM rfm_raw
), segmented AS (            -- 3) 점수 조합으로 세그먼트 부여
  SELECT
    *,
    R + F + M AS RFM합계,
    CASE
      WHEN R = 3 AND F >= 2 AND M >= 2 THEN '① 핵심 고객'
      WHEN R = 1 AND M >= 2            THEN '② 이탈 위험 고가치'
      WHEN F >= 2                      THEN '③ 재구매 경험'
      ELSE '④ 1회 구매'
    END AS 세그먼트
  FROM rfm_score
)

SELECT
  세그먼트,
  COUNT(*)                                                     AS 고객수,
  SUM(monetary)                                                AS 매출,
  ROUND(SUM(monetary) * 100.0 / SUM(SUM(monetary)) OVER (), 1) AS 매출비중_pct
FROM segmented
GROUP BY 세그먼트
ORDER BY 세그먼트;
