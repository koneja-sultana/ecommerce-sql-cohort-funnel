-- =============================================================================
-- 12_seller_ranking.sql
-- Business question : Who are the top sellers in each state, and are the
--                     biggest ones also well reviewed and on time?
-- Technique         : DENSE_RANK() OVER (PARTITION BY seller_state ORDER BY
--                     revenue DESC), a state-share with SUM() OVER (PARTITION
--                     BY ...), and a filter on the rank in an outer query.
-- How to read it    : Top 3 sellers per state, for states with at least 5
--                     sellers. rank_in_state 1 = biggest. avg_review_score is
--                     per order (latest review). late_pct is the share of the
--                     seller's delivered orders that arrived after the estimate.
--                     pct_of_state_revenue shows how dependent a state is on
--                     its leader. seller_id is shortened for display.
-- Portability       : DATEDIFF as in sql/08.
-- =============================================================================
WITH seller_orders AS (          -- one row per (seller, order)
    SELECT i.seller_id,
           i.order_id,
           SUM(i.price + i.freight_value) AS revenue
    FROM order_items i
    JOIN v_valid_orders o ON o.order_id = i.order_id
    GROUP BY i.seller_id, i.order_id
),
seller_stats AS (
    SELECT s.seller_id,
           s.seller_state,
           COUNT(*)                                         AS orders,
           SUM(so.revenue)                                  AS revenue,
           AVG(r.review_score)                              AS avg_review_score,
           100.0 * SUM(CASE WHEN o.order_delivered_customer_date IS NOT NULL
                             AND CAST(o.order_delivered_customer_date AS DATE)
                                 > CAST(o.order_estimated_delivery_date AS DATE) THEN 1 ELSE 0 END)
                 / NULLIF(SUM(CASE WHEN o.order_delivered_customer_date IS NOT NULL THEN 1 ELSE 0 END), 0) AS late_pct
    FROM seller_orders so
    JOIN sellers s ON s.seller_id = so.seller_id
    JOIN orders o  ON o.order_id = so.order_id
    LEFT JOIN v_review_latest r ON r.order_id = so.order_id
    GROUP BY s.seller_id, s.seller_state
),
ranked AS (
    SELECT *,
           DENSE_RANK() OVER (PARTITION BY seller_state ORDER BY revenue DESC) AS rank_in_state,
           100.0 * revenue / SUM(revenue) OVER (PARTITION BY seller_state)     AS pct_of_state_revenue,
           COUNT(*) OVER (PARTITION BY seller_state)                           AS sellers_in_state
    FROM seller_stats
)
SELECT seller_state,
       rank_in_state,
       SUBSTR(seller_id, 1, 8)                    AS seller,
       sellers_in_state,
       orders,
       ROUND(CAST(revenue AS DOUBLE), 0)          AS revenue,
       ROUND(pct_of_state_revenue, 1)             AS pct_of_state_revenue,
       ROUND(avg_review_score, 2)                 AS avg_review_score,
       ROUND(late_pct, 1)                         AS late_pct
FROM ranked
WHERE rank_in_state <= 3 AND sellers_in_state >= 5
ORDER BY seller_state, rank_in_state;
