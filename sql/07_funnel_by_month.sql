-- =============================================================================
-- 07_funnel_by_month.sql
-- Business question : Is the funnel getting better or worse over time?
-- Technique         : Conditional aggregation per purchase month (same stage
--                     rules as 06), ratios per step, and a 3-month moving
--                     average of the end-to-end rate using ROWS BETWEEN.
-- How to read it    : One row per purchase month. *_pct columns are step
--                     conversions (stage / previous stage). delivered_of_purchased_pct
--                     is the end-to-end rate. Recent months look worse partly
--                     because orders were still in transit at extract time.
-- =============================================================================
WITH flags AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS order_month,
           CASE WHEN o.order_approved_at IS NOT NULL THEN 1 ELSE 0 END AS approved,
           CASE WHEN o.order_approved_at IS NOT NULL
                 AND o.order_delivered_carrier_date IS NOT NULL THEN 1 ELSE 0 END AS shipped,
           CASE WHEN o.order_approved_at IS NOT NULL
                 AND o.order_delivered_carrier_date IS NOT NULL
                 AND o.order_delivered_customer_date IS NOT NULL THEN 1 ELSE 0 END AS delivered,
           CASE WHEN o.order_approved_at IS NOT NULL
                 AND o.order_delivered_carrier_date IS NOT NULL
                 AND o.order_delivered_customer_date IS NOT NULL
                 AND r.order_id IS NOT NULL THEN 1 ELSE 0 END AS reviewed
    FROM v_orders o
    LEFT JOIN v_review_latest r ON r.order_id = o.order_id
),
monthly AS (
    SELECT order_month,
           COUNT(*)      AS purchased,
           SUM(approved) AS approved,
           SUM(shipped)  AS shipped,
           SUM(delivered) AS delivered,
           SUM(reviewed) AS reviewed
    FROM flags
    GROUP BY order_month
)
SELECT CAST(order_month AS DATE) AS order_month,
       purchased, approved, shipped, delivered, reviewed,
       ROUND(100.0 * approved  / purchased, 2) AS approved_pct,
       ROUND(100.0 * shipped   / NULLIF(approved, 0), 2)  AS shipped_pct,
       ROUND(100.0 * delivered / NULLIF(shipped, 0), 2)   AS delivered_pct,
       ROUND(100.0 * reviewed  / NULLIF(delivered, 0), 2) AS reviewed_pct,
       ROUND(100.0 * delivered / purchased, 2)            AS delivered_of_purchased_pct,
       ROUND(AVG(100.0 * delivered / purchased) OVER (ORDER BY order_month
                 ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS delivered_pct_3m_avg
FROM monthly
ORDER BY order_month;
