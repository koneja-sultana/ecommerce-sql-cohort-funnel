-- =============================================================================
-- 05_repeat_purchase.sql
-- Business question : What share of customers ever buy twice, and how long
--                     do they wait for the second order?
-- Technique         : ROW_NUMBER() to number each customer's orders, LAG() to
--                     get the gap to the previous order, PERCENTILE_CONT for
--                     the median gap, conditional aggregation by cohort year.
-- How to read it    : One row per cohort quarter plus an ALL row.
--                     repeat_rate_pct = customers with 2+ orders / customers.
--                     median_days_to_2nd = median days between order 1 and 2.
--                     Later cohorts have had less time to come back, so the
--                     rate falls for recent cohorts by construction.
-- =============================================================================
WITH numbered AS (
    SELECT customer_unique_id,
           order_id,
           order_purchase_timestamp,
           ROW_NUMBER() OVER (PARTITION BY customer_unique_id
                              ORDER BY order_purchase_timestamp, order_id) AS order_seq,
           LAG(order_purchase_timestamp) OVER (PARTITION BY customer_unique_id
                              ORDER BY order_purchase_timestamp, order_id) AS prev_ts
    FROM v_customer_orders
    WHERE order_purchase_timestamp < TIMESTAMP '2018-09-01 00:00:00'
),
per_customer AS (
    SELECT customer_unique_id,
           MAX(order_seq) AS n_orders,
           MIN(CASE WHEN order_seq = 1 THEN order_purchase_timestamp END) AS first_ts,
           MIN(CASE WHEN order_seq = 2
                    THEN (EXTRACT(EPOCH FROM (order_purchase_timestamp - prev_ts)) / 86400.0) END) AS days_to_2nd
    FROM numbered
    GROUP BY customer_unique_id
),
labelled AS (
    SELECT *,
           CAST(EXTRACT(YEAR FROM first_ts) AS VARCHAR) || '-Q'
             || CAST(CAST(FLOOR((EXTRACT(MONTH FROM first_ts) - 1) / 3.0) + 1 AS INTEGER) AS VARCHAR) AS cohort_quarter
    FROM per_customer
    WHERE first_ts >= TIMESTAMP '2017-01-01 00:00:00'
),
agg AS (
    SELECT cohort_quarter AS grp, * FROM labelled
    UNION ALL
    SELECT 'ALL' AS grp, * FROM labelled
)
SELECT grp                                                              AS cohort_quarter,
       COUNT(*)                                                         AS customers,
       SUM(CASE WHEN n_orders >= 2 THEN 1 ELSE 0 END)                   AS repeat_customers,
       ROUND(100.0 * SUM(CASE WHEN n_orders >= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct,
       ROUND(CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY days_to_2nd) AS DOUBLE), 1) AS median_days_to_2nd,
       ROUND(100.0 * SUM(CASE WHEN days_to_2nd < 1 THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN n_orders >= 2 THEN 1 ELSE 0 END), 0), 1) AS pct_repeats_within_1_day
FROM agg
GROUP BY grp
ORDER BY CASE WHEN grp = 'ALL' THEN 1 ELSE 0 END, grp;
