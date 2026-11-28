-- =============================================================================
-- 02_monthly_revenue.sql
-- Business question : How fast is the marketplace growing month by month?
-- Technique         : DATE_TRUNC + GROUP BY, then LAG() for month-on-month
--                     growth.
-- Revenue choice    : Revenue = SUM(price + freight_value) from order_items,
--                     on non-cancelled orders. Why not payments? Payments add
--                     instalment interest and voucher rows, and they cannot be
--                     tied to a product, category or seller. Items can. The
--                     payments_value column shows the two stay close.
--                     Freight is included because the customer pays it and it
--                     is part of what Olist sellers invoice (GMV view).
-- How to read it    : One row per month. mom_* columns are % change vs the
--                     previous month (NULL for the first month).
-- =============================================================================
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)  AS order_month,
           COUNT(DISTINCT o.order_id)                       AS orders,
           SUM(v.order_value)                               AS revenue
    FROM v_valid_orders o
    JOIN v_order_value v ON v.order_id = o.order_id
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
),
paid AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
           SUM(p.payment_value)                            AS payments_value
    FROM v_valid_orders o
    JOIN order_payments p ON p.order_id = o.order_id
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
)
SELECT CAST(m.order_month AS DATE)                                   AS order_month,
       m.orders,
       ROUND(CAST(m.revenue AS DOUBLE), 2)                           AS revenue,
       ROUND(CAST(m.revenue AS DOUBLE) / m.orders, 2)                AS aov,
       ROUND(CAST(p.payments_value AS DOUBLE), 2)                    AS payments_value,
       ROUND(100.0 * (m.revenue - LAG(m.revenue) OVER (ORDER BY m.order_month))
             / LAG(m.revenue) OVER (ORDER BY m.order_month), 1)      AS mom_revenue_pct,
       ROUND(100.0 * (m.orders - LAG(m.orders) OVER (ORDER BY m.order_month))
             / LAG(m.orders) OVER (ORDER BY m.order_month), 1)       AS mom_orders_pct
FROM monthly m
JOIN paid p ON p.order_month = m.order_month
ORDER BY m.order_month;
