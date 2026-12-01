-- =====================================================================
-- marts.sql — 분석용 데이터 마트 3종 (schema.sql 실행 후 실행)
--   1) customer_mart : 고객 1명 = 1행. 주문·웹행동·RFM 세그먼트를 한 줄에
--   2) product_mart  : 상품 1개 = 1행. 판매·반품·정가 대비 실제 단가
--   3) monthly_mart  : 월 1개 = 1행. 매출·구매자·신규/재구매·웹 방문자
--   기준일: 2024-03-01 (데이터 마지막 달 2024-02의 다음 날)
-- =====================================================================

-- 1) customer_mart -----------------------------------------------------
CREATE OR REPLACE TABLE project_name.dataset_name.customer_mart AS
WITH order_stats AS (        -- 주문 요약: 유효 주문(취소·반품 제외)과 취소·반품 건수
  SELECT
    customer_id,
    COUNT(CASE WHEN status NOT IN ('Cancelled', 'Returned') AND amount IS NOT NULL THEN 1 END) AS order_count,
    COALESCE(SUM(CASE WHEN status NOT IN ('Cancelled', 'Returned') THEN amount END), 0)         AS total_spent,
    MIN(CASE WHEN status NOT IN ('Cancelled', 'Returned') AND amount IS NOT NULL THEN order_date END) AS first_order_date,
    MAX(CASE WHEN status NOT IN ('Cancelled', 'Returned') AND amount IS NOT NULL THEN order_date END) AS last_order_date,
    COUNT(CASE WHEN status IN ('Cancelled', 'Returned') THEN 1 END)                            AS bad_order_count
  FROM project_name.dataset_name.orders
  GROUP BY customer_id
), web_stats AS (            -- 웹 행동 요약: 퍼널 도달 여부와 첫 활동 월(코호트)
  SELECT
    customer_id,
    COUNT(DISTINCT CAST(event_at AS DATE))                       AS web_visit_days,
    MAX(CASE WHEN event_type = 'view'        THEN 1 ELSE 0 END)  AS web_viewed,
    MAX(CASE WHEN event_type = 'add_to_cart' THEN 1 ELSE 0 END)  AS web_carted,
    MAX(CASE WHEN event_type = 'purchase'    THEN 1 ELSE 0 END)  AS web_purchased,
    CAST(date_trunc('month', MIN(event_at)) AS DATE)             AS cohort_month
    /* BigQuery: DATE_TRUNC(DATE(MIN(event_at)), MONTH) */
  FROM project_name.dataset_name.events
  GROUP BY customer_id
), base AS (
  SELECT
    c.customer_id,
    c.name,
    c.country,
    c.grade,
    c.signup_date,
    COALESCE(os.order_count, 0)      AS order_count,
    COALESCE(os.total_spent, 0)      AS total_spent,
    os.first_order_date,
    os.last_order_date,
    date_diff('day', os.last_order_date, DATE '2024-03-01') AS recency_days,
    /* BigQuery: DATE_DIFF(DATE '2024-03-01', os.last_order_date, DAY) */
    COALESCE(os.bad_order_count, 0)  AS bad_order_count,
    COALESCE(ws.web_visit_days, 0)   AS web_visit_days,
    COALESCE(ws.web_viewed, 0)       AS web_viewed,
    COALESCE(ws.web_carted, 0)       AS web_carted,
    COALESCE(ws.web_purchased, 0)    AS web_purchased,
    ws.cohort_month
  FROM project_name.dataset_name.customers AS c
  LEFT JOIN order_stats AS os ON os.customer_id = c.customer_id
  LEFT JOIN web_stats   AS ws ON ws.customer_id = c.customer_id
), scored AS (               -- RFM 1~3점 (5강 리포트와 같은 구간 기준)
  SELECT
    *,
    CASE WHEN order_count = 0 THEN NULL
         WHEN recency_days <= 60  THEN 3 WHEN recency_days <= 120 THEN 2 ELSE 1 END AS r_score,
    CASE WHEN order_count = 0 THEN NULL
         WHEN order_count >= 3 THEN 3 WHEN order_count = 2 THEN 2 ELSE 1 END       AS f_score,
    CASE WHEN order_count = 0 THEN NULL
         WHEN total_spent >= 400000 THEN 3 WHEN total_spent >= 150000 THEN 2 ELSE 1 END AS m_score
  FROM base
)
SELECT
  *,
  CASE
    WHEN order_count = 0                                THEN '⑤ 미구매'
    WHEN r_score = 3 AND f_score >= 2 AND m_score >= 2  THEN '① 핵심 고객'
    WHEN r_score = 1 AND m_score >= 2                   THEN '② 이탈 위험 고가치'
    WHEN f_score >= 2                                   THEN '③ 재구매 경험'
    ELSE '④ 1회 구매'
  END AS segment
FROM scored;

-- 2) product_mart ------------------------------------------------------
CREATE OR REPLACE TABLE project_name.dataset_name.product_mart AS
WITH item_orders AS (        -- 주문 상품 + 주문 상태
  SELECT
    oi.product_id,
    oi.order_id,
    oi.quantity,
    oi.unit_price,
    o.status,
    CASE WHEN o.status IN ('Cancelled', 'Returned') THEN 1 ELSE 0 END AS is_bad
  FROM project_name.dataset_name.order_items AS oi
  JOIN project_name.dataset_name.orders AS o ON o.order_id = oi.order_id
)
SELECT
  p.product_id,
  p.product_name,
  p.category,
  p.price                                                              AS list_price,
  COALESCE(SUM(CASE WHEN io.is_bad = 0 THEN io.quantity END), 0)                AS sold_qty,
  COALESCE(SUM(CASE WHEN io.is_bad = 0 THEN io.quantity * io.unit_price END), 0) AS revenue,
  COUNT(DISTINCT CASE WHEN io.is_bad = 0 THEN io.order_id END)                  AS sold_orders,
  COUNT(DISTINCT CASE WHEN io.is_bad = 1 THEN io.order_id END)                  AS bad_orders,
  ROUND(AVG(io.unit_price), 0)                                                  AS avg_unit_price,
  ROUND((AVG(io.unit_price) - p.price) * 100.0 / p.price, 1)                    AS price_gap_pct
FROM project_name.dataset_name.products AS p
LEFT JOIN item_orders AS io ON io.product_id = p.product_id
GROUP BY p.product_id, p.product_name, p.category, p.price;

-- 3) monthly_mart ------------------------------------------------------
CREATE OR REPLACE TABLE project_name.dataset_name.monthly_mart AS
WITH valid_orders AS (       -- 유효 주문 + 고객별 몇 번째 유효 주문인지
  SELECT
    order_id,
    customer_id,
    CAST(date_trunc('month', order_date) AS DATE) AS month,
    /* BigQuery: DATE_TRUNC(order_date, MONTH) */
    amount,
    ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS nth_order
  FROM project_name.dataset_name.orders
  WHERE status NOT IN ('Cancelled', 'Returned')
    AND amount IS NOT NULL
), order_month AS (
  SELECT
    month,
    COUNT(*)                                              AS valid_orders,
    SUM(amount)                                           AS revenue,
    COUNT(DISTINCT customer_id)                           AS buyers,
    SUM(CASE WHEN nth_order = 1 THEN amount ELSE 0 END)   AS new_revenue,
    SUM(CASE WHEN nth_order > 1 THEN amount ELSE 0 END)   AS repeat_revenue
  FROM valid_orders
  GROUP BY month
), all_month AS (            -- 전체 주문 기준 취소·반품 건수
  SELECT
    CAST(date_trunc('month', order_date) AS DATE)                  AS month,
    COUNT(*)                                                       AS all_orders,
    COUNT(CASE WHEN status IN ('Cancelled', 'Returned') THEN 1 END) AS bad_orders
  FROM project_name.dataset_name.orders
  GROUP BY 1
), web_month AS (            -- 웹 방문자 수
  SELECT
    CAST(date_trunc('month', event_at) AS DATE) AS month,
    COUNT(DISTINCT customer_id)                 AS web_visitors
  FROM project_name.dataset_name.events
  GROUP BY 1
)
SELECT
  a.month,
  a.all_orders,
  COALESCE(om.valid_orders, 0)   AS valid_orders,
  a.bad_orders,
  COALESCE(om.revenue, 0)        AS revenue,
  COALESCE(om.buyers, 0)         AS buyers,
  COALESCE(om.new_revenue, 0)    AS new_revenue,
  COALESCE(om.repeat_revenue, 0) AS repeat_revenue,
  COALESCE(w.web_visitors, 0)    AS web_visitors
FROM all_month AS a
LEFT JOIN order_month AS om ON om.month = a.month
LEFT JOIN web_month   AS w  ON w.month  = a.month
ORDER BY a.month;
