-- =============================================================================
-- 11_category_pareto.sql
-- Business question : How concentrated is revenue in a few categories?
-- Technique         : Join to the translation table with COALESCE, RANK() by
--                     revenue, running total with SUM() OVER (ORDER BY ...
--                     ROWS UNBOUNDED PRECEDING), and a Pareto class from the
--                     cumulative share.
-- How to read it    : One row per category, best first. cum_share_pct is the
--                     share of all revenue held by this and every bigger
--                     category. pareto_class A = categories needed to reach the
--                     first 80% of revenue; B = next 15%; C = the tail.
-- =============================================================================
WITH cat_rev AS (
    SELECT COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
           COUNT(DISTINCT i.order_id)                  AS orders,
           SUM(i.price + i.freight_value)              AS revenue
    FROM order_items i
    JOIN v_valid_orders o      ON o.order_id = i.order_id
    JOIN products p            ON p.product_id = i.product_id
    LEFT JOIN category_translation t ON t.product_category_name = p.product_category_name
    GROUP BY COALESCE(t.product_category_name_english, p.product_category_name, 'unknown')
),
ranked AS (
    SELECT category, orders, revenue,
           RANK() OVER (ORDER BY revenue DESC)                                   AS revenue_rank,
           SUM(revenue) OVER (ORDER BY revenue DESC, category
                              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)   AS running_revenue,
           SUM(revenue) OVER ()                                                  AS total_revenue
    FROM cat_rev
)
SELECT revenue_rank,
       category,
       orders,
       ROUND(CAST(revenue AS DOUBLE), 0)                              AS revenue,
       ROUND(100.0 * revenue / total_revenue, 2)                      AS share_pct,
       ROUND(100.0 * running_revenue / total_revenue, 2)              AS cum_share_pct,
       CASE WHEN 100.0 * (running_revenue - revenue) / total_revenue < 80 THEN 'A'
            WHEN 100.0 * (running_revenue - revenue) / total_revenue < 95 THEN 'B'
            ELSE 'C' END                                              AS pareto_class
FROM ranked
ORDER BY revenue_rank, category;
