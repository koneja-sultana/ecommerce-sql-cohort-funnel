-- =============================================================================
-- 04_cohort_retention.sql
-- Business question : Of the customers who first bought in month M, what share
--                     buys again 1, 2, 3 ... months later?
-- Technique         : Three CTEs (first order, activity months, cohort size),
--                     month index from year*12+month arithmetic (portable, no
--                     DATEDIFF), COUNT(DISTINCT) and a window FIRST_VALUE to
--                     pull the month-0 size onto every row.
-- How to read it    : Long format, one row per (cohort_month, months_since_first).
--                     months_since_first = 0 is the first-purchase month and is
--                     100%. retention_pct = customers active in that month /
--                     cohort size. Pivot it for a heatmap (see notebook).
--                     Only cells that can be observed are returned: activity
--                     stops at Aug 2018 (end of the window).
-- Caveat            : Retention here means "placed another order". Olist is a
--                     marketplace with mostly one-off buyers, so the values are
--                     small. Read them relative to each other, not to a subscription.
-- =============================================================================
WITH first_orders AS (
    SELECT customer_unique_id,
           MIN(order_purchase_timestamp) AS first_ts
    FROM v_customer_orders
    GROUP BY customer_unique_id
),
activity AS (
    SELECT DISTINCT
           f.customer_unique_id,
           EXTRACT(YEAR FROM f.first_ts) * 12 + EXTRACT(MONTH FROM f.first_ts)  AS cohort_idx,
           EXTRACT(YEAR FROM o.order_purchase_timestamp) * 12
             + EXTRACT(MONTH FROM o.order_purchase_timestamp)                   AS active_idx
    FROM first_orders f
    JOIN v_customer_orders o ON o.customer_unique_id = f.customer_unique_id
    WHERE o.order_purchase_timestamp < TIMESTAMP '2018-09-01 00:00:00'
),
cohort_cells AS (
    SELECT cohort_idx,
           active_idx - cohort_idx                  AS months_since_first,
           COUNT(DISTINCT customer_unique_id)       AS active_customers
    FROM activity
    GROUP BY cohort_idx, active_idx - cohort_idx
),
sized AS (
    SELECT c.*,
           FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_idx
                                               ORDER BY months_since_first) AS cohort_size
    FROM cohort_cells c
)
SELECT CAST(FLOOR((cohort_idx - 1) / 12.0) AS INTEGER)                              AS cohort_year,
       CAST(cohort_idx - FLOOR((cohort_idx - 1) / 12.0) * 12 AS INTEGER)           AS cohort_month_num,
       months_since_first,
       cohort_size,
       active_customers,
       ROUND(100.0 * active_customers / cohort_size, 2) AS retention_pct
FROM sized
WHERE cohort_idx >= 2017 * 12 + 1
  AND cohort_idx <= 2018 * 12 + 8
ORDER BY cohort_year, cohort_month_num, months_since_first;
