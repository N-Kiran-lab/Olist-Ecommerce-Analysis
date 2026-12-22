-- Olist analysis: does the business make money cleanly?  (PostgreSQL)
-- Run in pgAdmin's PSQL Tool. Point it at the project folder, then run this file:
--     \cd 'C:/path/to/Olist_Analysis'
--     \i SQL/olist_analysis.sql
-- Safe to run again. All of it is one transaction: after an error, type ROLLBACK;
-- To rebuild the clean tables from the raw tables only:  SELECT public.refresh_all();
\set ON_ERROR_STOP on
\encoding UTF8
SET client_min_messages = warning;
BEGIN;

-- ============================================================
-- 1. LOAD: raw tables, all text
-- ============================================================
CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE IF NOT EXISTS stg.orders (order_id text, customer_id text, order_status text, order_purchase_timestamp text,
  order_approved_at text, order_delivered_carrier_date text, order_delivered_customer_date text, order_estimated_delivery_date text);
CREATE TABLE IF NOT EXISTS stg.order_items (order_id text, order_item_id text, product_id text, seller_id text,
  shipping_limit_date text, price text, freight_value text);
CREATE TABLE IF NOT EXISTS stg.order_payments (order_id text, payment_sequential text, payment_type text, payment_installments text, payment_value text);
CREATE TABLE IF NOT EXISTS stg.order_reviews (review_id text, order_id text, review_score text, review_comment_title text,
  review_comment_message text, review_creation_date text, review_answer_timestamp text);
CREATE TABLE IF NOT EXISTS stg.customers (customer_id text, customer_unique_id text, customer_zip_code_prefix text, customer_city text, customer_state text);
CREATE TABLE IF NOT EXISTS stg.products (product_id text, product_category_name text, product_name_lenght text, product_description_lenght text,
  product_photos_qty text, product_weight_g text, product_length_cm text, product_height_cm text, product_width_cm text);
CREATE TABLE IF NOT EXISTS stg.category_translation (product_category_name text, product_category_name_english text);

TRUNCATE stg.orders, stg.order_items, stg.order_payments, stg.order_reviews, stg.customers, stg.products, stg.category_translation;
\copy stg.orders FROM 'Data/olist_orders_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy stg.order_items FROM 'Data/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy stg.order_payments FROM 'Data/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy stg.order_reviews FROM 'Data/olist_order_reviews_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy stg.customers FROM 'Data/olist_customers_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy stg.products FROM 'Data/olist_products_dataset.csv' WITH (FORMAT csv, HEADER true)
\copy stg.category_translation FROM 'Data/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true)

-- ============================================================
-- 2. CLEAN: typed tables with keys (filled by the refresh in section 5)
-- ============================================================
CREATE SCHEMA IF NOT EXISTS core;

-- core.reviews keeps one review per order: the latest answered one.
CREATE TABLE IF NOT EXISTS core.customers (
  customer_id text PRIMARY KEY,
  customer_unique_id text NOT NULL,
  city text,
  state text);

CREATE TABLE IF NOT EXISTS core.products (
  product_id text PRIMARY KEY,
  category text NOT NULL);

CREATE TABLE IF NOT EXISTS core.orders (
  order_id text PRIMARY KEY,
  customer_id text NOT NULL REFERENCES core.customers,
  order_status text NOT NULL,
  purchased_at timestamp NOT NULL,
  approved_at timestamp,
  carrier_at timestamp,
  delivered_at timestamp,
  estimated_date date NOT NULL);

CREATE TABLE IF NOT EXISTS core.order_items (
  order_id text REFERENCES core.orders,
  order_item_id int,
  product_id text NOT NULL REFERENCES core.products,
  price numeric(10,2) NOT NULL CHECK (price >= 0),
  freight numeric(10,2) NOT NULL CHECK (freight >= 0),
  PRIMARY KEY (order_id, order_item_id));

CREATE TABLE IF NOT EXISTS core.payments (
  order_id text REFERENCES core.orders,
  payment_sequential int,
  payment_type text NOT NULL,
  installments int NOT NULL CHECK (installments >= 0),
  amount numeric(10,2) NOT NULL CHECK (amount >= 0),
  PRIMARY KEY (order_id, payment_sequential));

CREATE TABLE IF NOT EXISTS core.reviews (
  order_id text PRIMARY KEY REFERENCES core.orders,
  score int NOT NULL CHECK (score BETWEEN 1 AND 5));


-- ============================================================
-- 3. CHECKS: PASS/FAIL = a rule, INFO = a known quirk
-- ============================================================
CREATE OR REPLACE VIEW core.checks AS
WITH i AS (SELECT order_id, sum(price + freight) AS billed FROM core.order_items GROUP BY order_id),
p AS (SELECT order_id, sum(amount) AS paid FROM core.payments GROUP BY order_id),
j AS (SELECT i.billed, p.paid FROM i FULL JOIN p USING (order_id)),
rules(area, check_name, expected, actual) AS (
  VALUES
  ('rows','orders: raw = clean', (SELECT count(*) FROM stg.orders)::numeric, (SELECT count(*) FROM core.orders)::numeric),
  ('rows','items: raw = clean', (SELECT count(*) FROM stg.order_items), (SELECT count(*) FROM core.order_items)),
  ('rows','payments: raw = clean', (SELECT count(*) FROM stg.order_payments), (SELECT count(*) FROM core.payments)),
  ('rows','customers: raw = clean', (SELECT count(*) FROM stg.customers), (SELECT count(*) FROM core.customers)),
  ('rows','products: raw = clean', (SELECT count(*) FROM stg.products), (SELECT count(*) FROM core.products)),
  ('rows','reviews: one per reviewed order', (SELECT count(DISTINCT order_id) FROM stg.order_reviews), (SELECT count(*) FROM core.reviews)),
  ('duplicates','repeated order_id in raw orders', 0, (SELECT count(*) - count(DISTINCT order_id) FROM stg.orders)),
  ('duplicates','repeated item key in raw items', 0, (SELECT count(*) - count(DISTINCT (order_id, order_item_id)) FROM stg.order_items)),
  ('duplicates','repeated payment key in raw payments', 0, (SELECT count(*) - count(DISTINCT (order_id, payment_sequential)) FROM stg.order_payments)),
  ('orphans','items without an order', 0, (SELECT count(*) FROM stg.order_items x WHERE NOT EXISTS (SELECT 1 FROM stg.orders o WHERE o.order_id = x.order_id))),
  ('orphans','payments without an order', 0, (SELECT count(*) FROM stg.order_payments x WHERE NOT EXISTS (SELECT 1 FROM stg.orders o WHERE o.order_id = x.order_id))),
  ('orphans','items without a product', 0, (SELECT count(*) FROM stg.order_items x WHERE NOT EXISTS (SELECT 1 FROM stg.products q WHERE q.product_id = x.product_id))),
  ('orphans','reviews without an order', 0, (SELECT count(*) FROM stg.order_reviews x WHERE NOT EXISTS (SELECT 1 FROM stg.orders o WHERE o.order_id = x.order_id))),
  ('totals','item price: raw = clean', (SELECT sum(price::numeric) FROM stg.order_items), (SELECT sum(price) FROM core.order_items)),
  ('totals','freight: raw = clean', (SELECT sum(freight_value::numeric) FROM stg.order_items), (SELECT sum(freight) FROM core.order_items)),
  ('totals','payments: raw = clean', (SELECT sum(payment_value::numeric) FROM stg.order_payments), (SELECT sum(amount) FROM core.payments)),
  ('bridge','billed + gaps = paid',
     (SELECT sum(amount) FROM core.payments),
     (SELECT sum(price + freight) FROM core.order_items)
     + (SELECT COALESCE(sum(paid),0) FROM j WHERE billed IS NULL)
     - (SELECT COALESCE(sum(billed),0) FROM j WHERE paid IS NULL)
     + (SELECT sum(paid - billed) FROM j))
),
info(area, check_name, actual) AS (
  VALUES
  ('nulls','orders with no approval date', (SELECT count(*) FROM core.orders WHERE approved_at IS NULL)::numeric),
  ('nulls','orders with no carrier date', (SELECT count(*) FROM core.orders WHERE carrier_at IS NULL)),
  ('nulls','orders with no delivery date', (SELECT count(*) FROM core.orders WHERE delivered_at IS NULL)),
  ('quirk','products with no category', (SELECT count(*) FROM core.products WHERE category = 'unknown')),
  ('quirk','payment rows with 0 instalments', (SELECT count(*) FROM core.payments WHERE installments = 0)),
  ('quirk','extra review rows removed', (SELECT count(*) FROM stg.order_reviews) - (SELECT count(*) FROM core.reviews)),
  ('match','orders matched within R$0.01', (SELECT count(*) FROM j WHERE abs(paid - billed) <= 0.01)),
  ('match','orders overpaid', (SELECT count(*) FROM j WHERE paid - billed > 0.01)),
  ('match','orders underpaid', (SELECT count(*) FROM j WHERE billed - paid > 0.01)),
  ('match','orders paid but no items', (SELECT count(*) FROM j WHERE billed IS NULL)),
  ('match','orders billed but no payment', (SELECT count(*) FROM j WHERE paid IS NULL))
)
SELECT area, check_name, expected, actual, CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END AS result FROM rules
UNION ALL
SELECT area, check_name, NULL, actual, 'INFO' FROM info;


-- ============================================================
-- 4. REPORTING VIEWS: date table and three fact views
-- ============================================================
CREATE SCHEMA IF NOT EXISTS rpt;

-- Every day, no gaps. full_month = Jan 2017 to Aug 2018.
CREATE OR REPLACE VIEW rpt.dim_date AS
SELECT d::date AS date,
       EXTRACT(year FROM d)::int AS year,
       EXTRACT(month FROM d)::int AS month_no,
       to_char(d, 'Mon') AS month_name,
       to_char(d, 'YYYY-MM') AS year_month,
       (d >= DATE '2017-01-01' AND d < DATE '2018-09-01') AS full_month
FROM generate_series(DATE '2016-01-01', DATE '2018-12-31', INTERVAL '1 day') AS d;

CREATE OR REPLACE VIEW rpt.fact_orders AS
WITH i AS (SELECT order_id, sum(price) AS item_price, sum(freight) AS freight FROM core.order_items GROUP BY order_id),
p AS (SELECT order_id, sum(amount) AS paid FROM core.payments GROUP BY order_id),
base AS (
  SELECT o.order_id, o.purchased_at::date AS order_date, o.order_status, c.customer_unique_id,
         i.item_price, i.freight, i.item_price + i.freight AS billed, p.paid, r.score,
         CASE WHEN o.order_status = 'delivered' AND o.delivered_at IS NOT NULL
              THEN o.delivered_at::date - o.estimated_date END AS days_vs_promise,
         count(*) FILTER (WHERE o.order_status = 'delivered')
           OVER (PARTITION BY c.customer_unique_id) AS customer_delivered_orders
  FROM core.orders o
  JOIN core.customers c USING (customer_id)
  LEFT JOIN i USING (order_id)
  LEFT JOIN p USING (order_id)
  LEFT JOIN core.reviews r USING (order_id))
SELECT base.*,
       paid - billed AS difference,
       CASE WHEN billed IS NULL THEN 'Paid, no items'
            WHEN paid IS NULL THEN 'Billed, no payment'
            WHEN paid - billed > 0.01 THEN 'Overpaid'
            WHEN billed - paid > 0.01 THEN 'Underpaid'
            ELSE 'Matched' END AS recon_status,
       CASE WHEN days_vs_promise > 0 THEN 1 WHEN days_vs_promise <= 0 THEN 0 END AS is_late,
       CASE WHEN days_vs_promise <= 0 THEN '1. On time'
            WHEN days_vs_promise <= 3 THEN '2. 1-3 days late'
            WHEN days_vs_promise <= 7 THEN '3. 4-7 days late'
            WHEN days_vs_promise > 7 THEN '4. 8+ days late' END AS delay_band
FROM base;

CREATE OR REPLACE VIEW rpt.fact_items AS
SELECT x.order_id, x.order_item_id, o.purchased_at::date AS order_date, o.order_status,
       q.category, x.price, x.freight
FROM core.order_items x
JOIN core.orders o USING (order_id)
JOIN core.products q USING (product_id);

CREATE OR REPLACE VIEW rpt.fact_payments AS
WITH i AS (SELECT order_id, sum(price) AS order_price FROM core.order_items GROUP BY order_id)
SELECT p.order_id, p.payment_sequential, o.purchased_at::date AS order_date, o.order_status,
       p.payment_type, p.installments, p.amount, i.order_price,
       CASE WHEN i.order_price <= 50 THEN '1. Up to 50'
            WHEN i.order_price <= 100 THEN '2. 50-100'
            WHEN i.order_price <= 200 THEN '3. 100-200'
            WHEN i.order_price <= 500 THEN '4. 200-500'
            WHEN i.order_price > 500 THEN '5. Over 500' END AS price_band,
       count(*) OVER (PARTITION BY p.order_id) AS payment_rows_in_order
FROM core.payments p
JOIN core.orders o USING (order_id)
LEFT JOIN i USING (order_id);


-- ============================================================
-- 5. REFRESH
-- ============================================================
CREATE OR REPLACE FUNCTION public.refresh_all() RETURNS text LANGUAGE plpgsql AS $fn$
DECLARE bad text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM stg.orders) OR NOT EXISTS (SELECT 1 FROM stg.order_items)
     OR NOT EXISTS (SELECT 1 FROM stg.order_payments) THEN
    RAISE EXCEPTION 'STOP: a raw table is empty. Nothing was changed.';
  END IF;

  TRUNCATE core.payments, core.order_items, core.reviews, core.orders, core.products, core.customers;

INSERT INTO core.customers
SELECT customer_id, customer_unique_id, customer_city, customer_state FROM stg.customers;

INSERT INTO core.products
SELECT p.product_id,
       COALESCE(t.product_category_name_english, p.product_category_name, 'unknown')
FROM stg.products p
LEFT JOIN stg.category_translation t USING (product_category_name);

INSERT INTO core.orders
SELECT order_id, customer_id, order_status, order_purchase_timestamp::timestamp, order_approved_at::timestamp,
       order_delivered_carrier_date::timestamp, order_delivered_customer_date::timestamp,
       order_estimated_delivery_date::date
FROM stg.orders;

INSERT INTO core.order_items
SELECT order_id, order_item_id::int, product_id, price::numeric, freight_value::numeric FROM stg.order_items;

INSERT INTO core.payments
SELECT order_id, payment_sequential::int, payment_type, payment_installments::int, payment_value::numeric
FROM stg.order_payments;

INSERT INTO core.reviews
SELECT DISTINCT ON (order_id) order_id, review_score::int
FROM stg.order_reviews
ORDER BY order_id, review_answer_timestamp::timestamp DESC, review_creation_date::timestamp DESC, review_id;

  SELECT string_agg(check_name, ', ') INTO bad FROM core.checks WHERE result = 'FAIL';
  IF bad IS NOT NULL THEN
    RAISE EXCEPTION 'STOP: failed checks: %. Nothing was changed.', bad;
  END IF;
  RETURN 'REFRESH OK: ' || (SELECT count(*) FROM core.orders) || ' orders, R$'
         || (SELECT sum(amount) FROM core.payments) || ' paid';
END $fn$;

SELECT public.refresh_all();
COMMIT;

SELECT result, count(*) AS checks FROM core.checks GROUP BY result ORDER BY result DESC;
SELECT recon_status, count(*) AS orders, sum(billed) AS billed, sum(paid) AS paid
FROM rpt.fact_orders GROUP BY recon_status ORDER BY recon_status;
