-- =============================================================================
-- 09_delay_vs_review.sql
-- Business question : How much does a late delivery cost in customer
--                     satisfaction?
-- Technique         : CASE bucketing of delay_days, join to the latest review
--                     per order, grouped averages, and a SUM() OVER () share
--                     to show how many orders sit in each bucket.
-- How to read it    : One row per delay bucket, ordered from earliest to
--                     latest. avg_review_score is 1-5. pct_1_star and
--                     pct_5_star show the tails. Expect the score to fall
--                     sharply once the order is late.
-- Portability       : DATEDIFF as in sql/08 (Postgres: date subtraction).
-- =============================================================================
WITH d AS (
    SELECT o.order_id,
           DATEDIFF('day', CAST(o.order_estimated_delivery_date AS DATE),
                           CAST(o.order_delivered_customer_date AS DATE)) AS delay_days,
           r.review_score
    FROM v_valid_orders o
    JOIN v_review_latest r ON r.order_id = o.order_id
    WHERE o.order_delivered_customer_date IS NOT NULL
),
bucketed AS (
    SELECT *,
           CASE WHEN delay_days <= -15 THEN 1
                WHEN delay_days <=  -8 THEN 2
                WHEN delay_days <=  -1 THEN 3
                WHEN delay_days =    0 THEN 4
                WHEN delay_days <=   3 THEN 5
                WHEN delay_days <=   7 THEN 6
                ELSE 7 END AS bucket_no,
           CASE WHEN delay_days <= -15 THEN '1. 15+ days early'
                WHEN delay_days <=  -8 THEN '2. 8-14 days early'
                WHEN delay_days <=  -1 THEN '3. 1-7 days early'
                WHEN delay_days =    0 THEN '4. on the estimated day'
                WHEN delay_days <=   3 THEN '5. 1-3 days late'
                WHEN delay_days <=   7 THEN '6. 4-7 days late'
                ELSE '7. 8+ days late' END AS delay_bucket
    FROM d
)
SELECT delay_bucket,
       COUNT(*)                                              AS reviewed_orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)    AS pct_of_orders,
       ROUND(AVG(review_score), 2)                           AS avg_review_score,
       ROUND(100.0 * SUM(CASE WHEN review_score = 1 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_1_star,
       ROUND(100.0 * SUM(CASE WHEN review_score = 5 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_5_star
FROM bucketed
GROUP BY bucket_no, delay_bucket
ORDER BY bucket_no;
