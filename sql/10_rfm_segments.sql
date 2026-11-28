-- =============================================================================
-- 10_rfm_segments.sql
-- Business question : Which customers are worth protecting, and how much of the
--                     revenue do they carry?
-- Technique         : Per-customer Recency / Frequency / Monetary, NTILE(5)
--                     scoring for R and M, CASE rules for segments, and
--                     SUM() OVER () for revenue share.
-- Why F is not NTILE: ~97% of customers have exactly one order, so NTILE on
--                     frequency would split identical values into different
--                     buckets at random. F is scored by rule instead:
--                     1 order = 1, 2 orders = 3, 3+ orders = 5.
-- Definitions       : Snapshot date = day after the last in-scope order.
--                     R = days since last order (lower is better, so NTILE is
--                     ordered DESC: score 5 = most recent). M = total
--                     items+freight value. Tie-break on customer id keeps
--                     NTILE deterministic.
-- How to read it    : One row per segment: customers, share of customers,
--                     revenue, share of revenue, average spend and recency.
-- =============================================================================
WITH snapshot AS (
    SELECT CAST(MAX(order_purchase_timestamp) AS DATE) + 1 AS snap_date FROM v_valid_orders
),
cust AS (
    SELECT o.customer_unique_id,
           COUNT(DISTINCT o.order_id)                              AS frequency,
           SUM(v.order_value)                                      AS monetary,
           DATEDIFF('day', CAST(MAX(o.order_purchase_timestamp) AS DATE), MAX(s.snap_date)) AS recency_days
    FROM v_valid_orders o
    JOIN v_order_value v ON v.order_id = o.order_id
    CROSS JOIN snapshot s
    GROUP BY o.customer_unique_id
),
scored AS (
    SELECT c.*,
           NTILE(5) OVER (ORDER BY recency_days DESC, customer_unique_id) AS r_score,
           CASE WHEN frequency >= 3 THEN 5 WHEN frequency = 2 THEN 3 ELSE 1 END AS f_score,
           NTILE(5) OVER (ORDER BY monetary, customer_unique_id)          AS m_score
    FROM cust c
),
segmented AS (
    SELECT *,
           CASE WHEN f_score >= 3 AND r_score >= 4 THEN '1. Repeat, recent'
                WHEN f_score >= 3                  THEN '2. Repeat, lapsing'
                WHEN r_score >= 4 AND m_score >= 4 THEN '3. New big spenders'
                WHEN r_score >= 4                  THEN '4. New, smaller basket'
                WHEN m_score >= 4                  THEN '5. Lapsed big spenders'
                ELSE                                    '6. Lapsed, smaller basket' END AS segment
    FROM scored
)
SELECT segment,
       COUNT(*)                                                       AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)             AS pct_customers,
       ROUND(CAST(SUM(monetary) AS DOUBLE), 0)                        AS revenue,
       ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1)   AS pct_revenue,
       ROUND(CAST(AVG(monetary) AS DOUBLE), 1)                        AS avg_spend,
       ROUND(AVG(recency_days), 0)                                    AS avg_recency_days
FROM segmented
GROUP BY segment
ORDER BY segment;
