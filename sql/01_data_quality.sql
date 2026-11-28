-- =============================================================================
-- 01_data_quality.sql
-- Business question : Can we trust the tables? Which problems must later
--                     queries work around?
-- Technique         : One UNION ALL scorecard of anti-joins (orphan keys),
--                     GROUP BY / HAVING (duplicates), conditional counts
--                     (nulls) and date-logic predicates (impossible dates).
-- How to read it    : One row per check. failing_rows = 0 is clean. Non-zero
--                     rows come with a "handling" note saying what we did.
-- =============================================================================
SELECT category, check_name, failing_rows, handling FROM (

-- ---- duplicates ----
SELECT 'duplicates' AS category, 'orders: repeated order_id' AS check_name,
       COUNT(*) AS failing_rows, 'none needed' AS handling
FROM (SELECT order_id FROM orders GROUP BY order_id HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'duplicates', 'order_reviews: orders with more than one review',
       COUNT(*), 'keep latest review per order (v_review_latest)'
FROM (SELECT order_id FROM order_reviews GROUP BY order_id HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'duplicates', 'order_reviews: review_id reused on several orders',
       COUNT(*), 'PK is (review_id, order_id)'
FROM (SELECT review_id FROM order_reviews GROUP BY review_id HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'duplicates', 'customers: customer_unique_id with more than one customer_id',
       COUNT(*), 'expected: customer_id is per order; cohorts use customer_unique_id'
FROM (SELECT customer_unique_id FROM customers GROUP BY customer_unique_id HAVING COUNT(*) > 1) d

-- ---- nulls ----
UNION ALL
SELECT 'nulls', 'orders: order_approved_at is NULL', COUNT(*), 'funnel counts them as not approved'
FROM orders WHERE order_approved_at IS NULL
UNION ALL
SELECT 'nulls', 'orders: delivered status but no delivered date', COUNT(*), 'excluded from delivery metrics'
FROM orders WHERE order_status = 'delivered' AND order_delivered_customer_date IS NULL
UNION ALL
SELECT 'nulls', 'orders: delivered status but no carrier date', COUNT(*), 'funnel keeps them as delivered only via the date chain'
FROM orders WHERE order_status = 'delivered' AND order_delivered_carrier_date IS NULL
UNION ALL
SELECT 'nulls', 'products: product_category_name is NULL', COUNT(*), 'reported as "unknown" category'
FROM products WHERE product_category_name IS NULL
UNION ALL
SELECT 'nulls', 'products: category with no English translation', COUNT(*), 'fall back to Portuguese name'
FROM products p LEFT JOIN category_translation t ON t.product_category_name = p.product_category_name
WHERE p.product_category_name IS NOT NULL AND t.product_category_name IS NULL

-- ---- orphan keys ----
UNION ALL
SELECT 'orphans', 'orders without a customer', COUNT(*), 'none needed'
FROM orders o LEFT JOIN customers c ON c.customer_id = o.customer_id WHERE c.customer_id IS NULL
UNION ALL
SELECT 'orphans', 'order_items without an order', COUNT(*), 'none needed'
FROM order_items i LEFT JOIN orders o ON o.order_id = i.order_id WHERE o.order_id IS NULL
UNION ALL
SELECT 'orphans', 'order_items without a product', COUNT(*), 'none needed'
FROM order_items i LEFT JOIN products p ON p.product_id = i.product_id WHERE p.product_id IS NULL
UNION ALL
SELECT 'orphans', 'order_items without a seller', COUNT(*), 'none needed'
FROM order_items i LEFT JOIN sellers s ON s.seller_id = i.seller_id WHERE s.seller_id IS NULL
UNION ALL
SELECT 'orphans', 'payments without an order', COUNT(*), 'none needed'
FROM order_payments p LEFT JOIN orders o ON o.order_id = p.order_id WHERE o.order_id IS NULL
UNION ALL
SELECT 'orphans', 'reviews without an order', COUNT(*), 'none needed'
FROM order_reviews r LEFT JOIN orders o ON o.order_id = r.order_id WHERE o.order_id IS NULL
UNION ALL
SELECT 'orphans', 'orders with no items', COUNT(*), 'no revenue; stay in the funnel'
FROM orders o LEFT JOIN order_items i ON i.order_id = o.order_id WHERE i.order_id IS NULL
UNION ALL
SELECT 'orphans', 'orders with no payment row', COUNT(*), 'none needed'
FROM orders o LEFT JOIN order_payments p ON p.order_id = o.order_id WHERE p.order_id IS NULL

-- ---- impossible or odd dates ----
UNION ALL
SELECT 'dates', 'approved before purchase', COUNT(*), 'none needed'
FROM orders WHERE order_approved_at < order_purchase_timestamp
UNION ALL
SELECT 'dates', 'handed to carrier before purchase', COUNT(*), 'kept; funnel uses non-NULL only'
FROM orders WHERE order_delivered_carrier_date < order_purchase_timestamp
UNION ALL
SELECT 'dates', 'delivered to customer before carrier pickup', COUNT(*), 'kept; delay uses purchase and estimate only'
FROM orders WHERE order_delivered_customer_date < order_delivered_carrier_date
UNION ALL
SELECT 'dates', 'delivered before purchase', COUNT(*), 'none needed'
FROM orders WHERE order_delivered_customer_date < order_purchase_timestamp
UNION ALL
SELECT 'dates', 'estimated delivery before purchase date', COUNT(*), 'none needed'
FROM orders WHERE CAST(order_estimated_delivery_date AS DATE) < CAST(order_purchase_timestamp AS DATE)
UNION ALL
SELECT 'dates', 'delivery date present but status not delivered', COUNT(*), 'delivery metrics use dates, so these are included'
FROM orders WHERE order_delivered_customer_date IS NOT NULL AND order_status <> 'delivered'
UNION ALL
SELECT 'dates', 'review created before purchase', COUNT(*), 'none needed'
FROM order_reviews r JOIN orders o ON o.order_id = r.order_id
WHERE r.review_creation_date < o.order_purchase_timestamp
UNION ALL
SELECT 'dates', 'orders outside the reliable window (2016 and Sep-Oct 2018)', COUNT(*), 'excluded by v_orders'
FROM orders
WHERE order_purchase_timestamp <  TIMESTAMP '2017-01-01 00:00:00'
   OR order_purchase_timestamp >= TIMESTAMP '2018-09-01 00:00:00'

-- ---- money ----
UNION ALL
SELECT 'money', 'items with price <= 0', COUNT(*), 'none needed'
FROM order_items WHERE price <= 0
UNION ALL
SELECT 'money', 'orders where payments differ from items+freight by > 1 BRL', COUNT(*),
       'payments include instalment interest and vouchers; revenue uses items'
FROM (
    SELECT v.order_id
    FROM v_order_value v
    JOIN (SELECT order_id, SUM(payment_value) AS paid FROM order_payments GROUP BY order_id) p
      ON p.order_id = v.order_id
    WHERE ABS(p.paid - v.order_value) > 1
) d
) checks
ORDER BY category, check_name;
