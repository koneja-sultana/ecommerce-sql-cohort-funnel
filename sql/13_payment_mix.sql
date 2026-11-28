-- =============================================================================
-- 13_payment_mix.sql
-- Business question : How do customers pay, and do bigger baskets go on more
--                     instalments?
-- Technique         : Two result sets stacked with UNION ALL (a section tag
--                     column): (a) payment type mix with SUM() OVER () shares;
--                     (b) credit-card instalment bands with average and median
--                     payment value (PERCENTILE_CONT) per band.
-- How to read it    : section = 'type'  -> one row per payment_type: payments,
--                     share of payment value, average value.
--                     section = 'instalments' -> one row per band for credit
--                     card payments: payments, share, average and median value.
--                     A rising median across bands means big baskets are split
--                     over more instalments.
-- =============================================================================
WITH pay AS (
    SELECT p.*
    FROM order_payments p
    JOIN v_valid_orders o ON o.order_id = p.order_id
    WHERE p.payment_value > 0
),
by_type AS (
    SELECT 'type' AS section,
           payment_type AS grp,
           1 AS sort_key,
           COUNT(*) AS payments,
           ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                     AS pct_of_payments,
           ROUND(100.0 * SUM(payment_value) / SUM(SUM(payment_value)) OVER (), 1) AS pct_of_value,
           ROUND(CAST(AVG(payment_value) AS DOUBLE), 1)                           AS avg_value,
           ROUND(CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY payment_value) AS DOUBLE), 1) AS median_value
    FROM pay
    GROUP BY payment_type
),
banded AS (
    SELECT *,
           CASE WHEN payment_installments <= 1 THEN '1. single payment'
                WHEN payment_installments <= 3 THEN '2. 2-3 instalments'
                WHEN payment_installments <= 6 THEN '3. 4-6 instalments'
                WHEN payment_installments <= 10 THEN '4. 7-10 instalments'
                ELSE '5. 11+ instalments' END AS band
    FROM pay
    WHERE payment_type = 'credit_card'
),
by_band AS (
    SELECT 'instalments' AS section,
           band AS grp,
           2 AS sort_key,
           COUNT(*) AS payments,
           ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                     AS pct_of_payments,
           ROUND(100.0 * SUM(payment_value) / SUM(SUM(payment_value)) OVER (), 1) AS pct_of_value,
           ROUND(CAST(AVG(payment_value) AS DOUBLE), 1)                           AS avg_value,
           ROUND(CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY payment_value) AS DOUBLE), 1) AS median_value
    FROM banded
    GROUP BY band
)
SELECT section, grp, payments, pct_of_payments, pct_of_value, avg_value, median_value
FROM (SELECT * FROM by_type UNION ALL SELECT * FROM by_band) u
ORDER BY sort_key, grp;
