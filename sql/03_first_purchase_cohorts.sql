-- =============================================================================
-- 03_first_purchase_cohorts.sql
-- Business question : How many new customers does each month bring, and how
--                     big is their first basket?
-- Technique         : MIN() OVER (PARTITION BY customer_unique_id) to find the
--                     first order, a CTE chain, then group by cohort month.
--                     customer_unique_id is the person; customer_id changes
--                     with every order and would make everyone look new.
-- How to read it    : One row per cohort month (month of first purchase).
--                     new_customers = cohort size. first_order_aov is the
--                     average value of that first order.
-- Note              : First order is found over ALL history (v_customer_orders,
--                     no date filter), then cohorts are kept for the window.
-- =============================================================================
WITH ranked AS (
    SELECT co.customer_unique_id,
           co.order_id,
           co.order_purchase_timestamp,
           ROW_NUMBER() OVER (PARTITION BY co.customer_unique_id
                              ORDER BY co.order_purchase_timestamp, co.order_id) AS order_seq
    FROM v_customer_orders co
),
first_orders AS (
    SELECT r.customer_unique_id,
           r.order_id,
           DATE_TRUNC('month', r.order_purchase_timestamp) AS cohort_month
    FROM ranked r
    WHERE r.order_seq = 1
)
SELECT CAST(f.cohort_month AS DATE)                          AS cohort_month,
       COUNT(*)                                              AS new_customers,
       ROUND(CAST(AVG(v.order_value) AS DOUBLE), 2)          AS first_order_aov
FROM first_orders f
LEFT JOIN v_order_value v ON v.order_id = f.order_id
WHERE f.cohort_month >= TIMESTAMP '2017-01-01 00:00:00'
  AND f.cohort_month <  TIMESTAMP '2018-09-01 00:00:00'
GROUP BY f.cohort_month
ORDER BY f.cohort_month;
