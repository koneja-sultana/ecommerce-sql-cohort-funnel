-- =============================================================================
-- 00_schema.sql
-- Business question : What does the data model look like, and which orders are
--                     "in scope" for every later query?
-- Technique         : CREATE TABLE with primary and foreign keys, plus shared
--                     views that hold the analysis scope in ONE place.
-- How to read it    : Tables mirror the 8 Olist CSVs. The views at the bottom
--                     are used by sql/02 to sql/15, so a change of date filter
--                     happens here only.
-- Scope filter      : order_purchase_timestamp >= '2017-01-01' AND
--                     order_purchase_timestamp <  '2018-09-01'
--                     (2016 has 329 orders in 3 months; Sep-Oct 2018 has 20.)
-- Portability       : ANSI / Postgres / Snowflake. Snowflake does not enforce
--                     PK/FK but accepts the syntax. Types: VARCHAR, TIMESTAMP,
--                     INTEGER, DECIMAL work everywhere.
-- =============================================================================

CREATE TABLE customers (
    customer_id              VARCHAR PRIMARY KEY,   -- one per ORDER (changes each order)
    customer_unique_id       VARCHAR NOT NULL,      -- the real person; use this for cohorts
    customer_zip_code_prefix VARCHAR,
    customer_city            VARCHAR,
    customer_state           VARCHAR
);

CREATE TABLE sellers (
    seller_id              VARCHAR PRIMARY KEY,
    seller_zip_code_prefix VARCHAR,
    seller_city            VARCHAR,
    seller_state           VARCHAR
);

CREATE TABLE category_translation (
    product_category_name         VARCHAR PRIMARY KEY,
    product_category_name_english VARCHAR
);

CREATE TABLE products (
    product_id                 VARCHAR PRIMARY KEY,
    product_category_name      VARCHAR,      -- 610 NULLs in the source; not a hard FK (a few names lack a translation)
    product_name_length        INTEGER,
    product_description_length INTEGER,
    product_photos_qty         INTEGER,
    product_weight_g           INTEGER,
    product_length_cm          INTEGER,
    product_height_cm          INTEGER,
    product_width_cm           INTEGER
);

CREATE TABLE orders (
    order_id                      VARCHAR PRIMARY KEY,
    customer_id                   VARCHAR NOT NULL REFERENCES customers (customer_id),
    order_status                  VARCHAR,
    order_purchase_timestamp      TIMESTAMP,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

CREATE TABLE order_items (
    order_id            VARCHAR NOT NULL REFERENCES orders (order_id),
    order_item_id       INTEGER NOT NULL,          -- 1..n inside the order
    product_id          VARCHAR NOT NULL REFERENCES products (product_id),
    seller_id           VARCHAR NOT NULL REFERENCES sellers (seller_id),
    shipping_limit_date TIMESTAMP,
    price               DECIMAL(10, 2),
    freight_value       DECIMAL(10, 2),
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE order_payments (
    order_id             VARCHAR NOT NULL REFERENCES orders (order_id),
    payment_sequential   INTEGER NOT NULL,
    payment_type         VARCHAR,
    payment_installments INTEGER,
    payment_value        DECIMAL(10, 2),
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE order_reviews (
    review_id               VARCHAR NOT NULL,
    order_id                VARCHAR NOT NULL REFERENCES orders (order_id),
    review_score            INTEGER,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP,
    PRIMARY KEY (review_id, order_id)    -- review_id alone repeats across orders
);

-- ---------------------------------------------------------------- shared views
-- All orders bought inside the reliable window, with the real person attached.
CREATE VIEW v_orders AS
SELECT o.*, c.customer_unique_id, c.customer_state
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_purchase_timestamp >= TIMESTAMP '2017-01-01 00:00:00'
  AND o.order_purchase_timestamp <  TIMESTAMP '2018-09-01 00:00:00';

-- In-scope orders that count as sales (cancelled / unavailable removed).
CREATE VIEW v_valid_orders AS
SELECT * FROM v_orders
WHERE order_status NOT IN ('canceled', 'unavailable');

-- Same sales filter, but NO date window. Cohort queries need a customer's true
-- first order even if it was placed in 2016.
CREATE VIEW v_customer_orders AS
SELECT o.order_id, c.customer_unique_id, o.order_purchase_timestamp
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status NOT IN ('canceled', 'unavailable');

-- Order value = items price + freight (see sql/02 for why).
CREATE VIEW v_order_value AS
SELECT order_id,
       COUNT(*)                      AS n_items,
       SUM(price)                    AS items_price,
       SUM(freight_value)            AS freight,
       SUM(price + freight_value)    AS order_value
FROM order_items
GROUP BY order_id;

-- One review per order: the most recently created one (ties: highest id).
CREATE VIEW v_review_latest AS
SELECT order_id, review_score, review_creation_date
FROM (
    SELECT r.*,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_creation_date DESC, review_id DESC) AS rn
    FROM order_reviews r
) x
WHERE rn = 1;
