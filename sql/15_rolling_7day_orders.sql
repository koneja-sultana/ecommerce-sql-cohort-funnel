-- =============================================================================
-- 15_rolling_7day_orders.sql
-- Business question : What is the underlying daily order trend once weekday
--                     noise and one-day spikes (Black Friday) are smoothed?
-- Technique         : Recursive daily date spine (so days with no orders
--                     count as 0), then AVG() OVER (ORDER BY day ROWS BETWEEN
--                     6 PRECEDING AND CURRENT ROW) for the 7-day rolling
--                     average,.
-- How to read it    : One row per calendar day. orders is the raw count,
--                     orders_7d_avg the trailing 7-day mean (first 6 days are
--                     NULL because the window is incomplete). is_peak_day marks
--                     the single highest day.
-- Portability       : Recursive spine as in sql/14.
-- =============================================================================
WITH RECURSIVE day_spine (d) AS (
    SELECT CAST('2017-01-01' AS DATE)
    UNION ALL
    SELECT CAST(d + INTERVAL '1' DAY AS DATE)
    FROM day_spine
    WHERE d < CAST('2018-08-31' AS DATE)
),
daily AS (
    SELECT CAST(order_purchase_timestamp AS DATE) AS d, COUNT(*) AS orders
    FROM v_valid_orders
    GROUP BY CAST(order_purchase_timestamp AS DATE)
),
filled AS (
    SELECT s.d, COALESCE(x.orders, 0) AS orders
    FROM day_spine s
    LEFT JOIN daily x ON x.d = s.d
),
rolled AS (
    SELECT d, orders,
           COUNT(*) OVER w AS window_days,
           AVG(CAST(orders AS DOUBLE)) OVER w AS avg7
    FROM filled
    WINDOW w AS (ORDER BY d ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
)
SELECT d AS order_date,
       orders,
       CASE WHEN window_days = 7 THEN ROUND(avg7, 1) END AS orders_7d_avg,
       CASE WHEN orders = MAX(orders) OVER () THEN 1 ELSE 0 END AS is_peak_day
FROM rolled
ORDER BY d;
