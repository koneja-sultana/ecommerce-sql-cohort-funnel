-- =============================================================================
-- 06_funnel_overall.sql
-- Business question : Where do orders fall out of the lifecycle
--                     purchased > approved > shipped > delivered > reviewed?
-- Technique         : Stage flags built as a cumulative chain (an order only
--                     reaches a stage if it reached the previous one), then
--                     UNION ALL into stage rows, LAG() for step conversion and
--                     FIRST_VALUE() for conversion from the top.
-- Stage rules       : approved  = order_approved_at present
--                     shipped   = approved AND handed to carrier (carrier date present)
--                     delivered = shipped AND delivered_customer_date present
--                     reviewed  = delivered AND a review exists
--                     Reviews are only asked of delivered orders, so the last
--                     step is "share of delivered orders that got a review".
-- How to read it    : step_conversion_pct = this stage / previous stage.
--                     dropped = orders lost at this step. pct_of_purchased is
--                     the end-to-end share. Window: in-scope orders (v_orders),
--                     cancelled orders included on purpose.
-- =============================================================================
WITH flags AS (
    SELECT o.order_id,
           1 AS purchased,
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
stages AS (
    SELECT 1 AS stage_no, 'purchased' AS stage, SUM(purchased) AS orders FROM flags
    UNION ALL SELECT 2, 'approved',  SUM(approved)  FROM flags
    UNION ALL SELECT 3, 'shipped',   SUM(shipped)   FROM flags
    UNION ALL SELECT 4, 'delivered', SUM(delivered) FROM flags
    UNION ALL SELECT 5, 'reviewed',  SUM(reviewed)  FROM flags
)
SELECT stage_no,
       stage,
       orders,
       ROUND(100.0 * orders / LAG(orders) OVER (ORDER BY stage_no), 2)          AS step_conversion_pct,
       LAG(orders) OVER (ORDER BY stage_no) - orders                            AS dropped,
       ROUND(100.0 * (LAG(orders) OVER (ORDER BY stage_no) - orders)
             / LAG(orders) OVER (ORDER BY stage_no), 2)                         AS step_dropoff_pct,
       ROUND(100.0 * orders / FIRST_VALUE(orders) OVER (ORDER BY stage_no), 2)  AS pct_of_purchased
FROM stages
ORDER BY stage_no;
