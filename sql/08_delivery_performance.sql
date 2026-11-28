-- =============================================================================
-- 08_delivery_performance.sql
-- Business question : Does Olist deliver when it promises, and how big is the
--                     gap between the estimate and reality?
-- Technique         : Date arithmetic (delay in whole days vs the estimated
--                     date), CASE bucketing, PERCENTILE_CONT for median and
--                     p90, and a monthly cut with LAG for the late-rate change.
-- Definitions       : Delivered orders = order_delivered_customer_date present.
--                     delay_days = delivered date - estimated date (both cast
--                     to DATE). Late = delay_days > 0.
--                     delivery_days = delivered date - purchase date.
-- How to read it    : One row per purchase month. late_pct = share delivered
--                     after the estimate. median_delay_days negative = early.
--                     late_pct_change_pts = percentage-point change vs last month.
-- Portability       : DATEDIFF('day', a, b) works in DuckDB and Snowflake.
--                     Postgres: replace with CAST(b AS DATE) - CAST(a AS DATE).
-- =============================================================================
WITH delivered AS (
    SELECT o.order_id,
           DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
           DATEDIFF('day', CAST(o.order_purchase_timestamp AS DATE),
                           CAST(o.order_delivered_customer_date AS DATE)) AS delivery_days,
           DATEDIFF('day', CAST(o.order_estimated_delivery_date AS DATE),
                           CAST(o.order_delivered_customer_date AS DATE)) AS delay_days,
           DATEDIFF('day', CAST(o.order_purchase_timestamp AS DATE),
                           CAST(o.order_estimated_delivery_date AS DATE)) AS promised_days
    FROM v_valid_orders o
    WHERE o.order_delivered_customer_date IS NOT NULL
),
monthly AS (
    SELECT order_month,
           COUNT(*)                                             AS delivered_orders,
           ROUND(AVG(delivery_days), 1)                         AS avg_delivery_days,
           ROUND(AVG(promised_days), 1)                         AS avg_promised_days,
           ROUND(CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delay_days) AS DOUBLE), 1) AS median_delay_days,
           ROUND(CAST(PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delivery_days) AS DOUBLE), 1) AS p90_delivery_days,
           ROUND(100.0 * SUM(CASE WHEN delay_days > 0 THEN 1 ELSE 0 END) / COUNT(*), 2) AS late_pct
    FROM delivered
    GROUP BY order_month
)
SELECT CAST(order_month AS DATE) AS order_month,
       delivered_orders, avg_delivery_days, avg_promised_days,
       median_delay_days, p90_delivery_days, late_pct,
       ROUND(late_pct - LAG(late_pct) OVER (ORDER BY order_month), 2) AS late_pct_change_pts
FROM monthly
ORDER BY order_month;
