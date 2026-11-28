-- =============================================================================
-- 14_month_spine_recursive.sql
-- Business question : Which customer states have months with no orders at all,
--                     and how patchy is demand in small states?
-- Technique         : RECURSIVE CTE that generates a month spine, CROSS JOIN to
--                     every state, LEFT JOIN to actual orders, COALESCE to turn
--                     the missing months into explicit zeros.
--                     Without the spine, a GROUP BY simply drops empty months
--                     and the average looks better than it is.
-- How to read it    : One row per state, smallest states first: total orders,
--                     months with zero orders (out of 20), the average orders
--                     per month INCLUDING zeros and the average if the zero
--                     months were (wrongly) ignored.
-- Portability       : WITH RECURSIVE and INTERVAL work in Postgres, DuckDB and
--                     Snowflake. In Snowflake use DATEADD('month', 1, m).
-- =============================================================================
WITH RECURSIVE month_spine (month_start) AS (
    SELECT CAST('2017-01-01' AS DATE)
    UNION ALL
    SELECT CAST(month_start + INTERVAL '1' MONTH AS DATE)
    FROM month_spine
    WHERE month_start < CAST('2018-08-01' AS DATE)
),
states AS (
    SELECT DISTINCT customer_state FROM customers
),
actual AS (
    SELECT customer_state,
           CAST(DATE_TRUNC('month', order_purchase_timestamp) AS DATE) AS month_start,
           COUNT(*) AS orders
    FROM v_valid_orders
    GROUP BY customer_state, CAST(DATE_TRUNC('month', order_purchase_timestamp) AS DATE)
),
filled AS (
    SELECT st.customer_state,
           sp.month_start,
           COALESCE(a.orders, 0) AS orders
    FROM month_spine sp
    CROSS JOIN states st
    LEFT JOIN actual a ON a.customer_state = st.customer_state AND a.month_start = sp.month_start
)
SELECT customer_state,
       SUM(orders)                                                       AS total_orders,
       SUM(CASE WHEN orders = 0 THEN 1 ELSE 0 END)                       AS zero_order_months,
       COUNT(*)                                                          AS months_in_spine,
       ROUND(AVG(orders), 1)                                             AS avg_orders_per_month,
       ROUND(CAST(SUM(orders) AS DOUBLE) / NULLIF(SUM(CASE WHEN orders > 0 THEN 1 ELSE 0 END), 0), 1) AS avg_if_zeros_ignored
FROM filled
GROUP BY customer_state
ORDER BY total_orders, customer_state;
