
-- 02_explain_indexes

/*X1 · Read a plan. Run EXPLAIN on your B3 query (top 5 customers). What scan and join types does it use?*/

/*B3 · Top customers. Top 5 customers by lifetime revenue, with full name.*/

explain  with order_total as(
select c.customer_id, (c.first_name ||' '||c.last_name) as customer_name,
sum(oi.quantity * p.unit_price*(1-oi.discount_pct)) as revenue
from customers c
join orders o on o.customer_id = c.customer_id 
join order_items oi on oi.order_id = o.order_id 
join products p on p.product_id = oi.product_id 
where o.status = 'completed'
group by c.customer_id, customer_name)
select customer_id, customer_name,
round(revenue,2) as life_time_revenue
from order_total
order by life_time_revenue desc
limit 5;

-- RESULT:

/*Limit  (cost=51.12..51.13 rows=5 width=68)
  ->  Sort  (cost=51.12..51.27 rows=60 width=68)
        Sort Key: (round(order_total.revenue, 2)) DESC
        ->  Subquery Scan on order_total  (cost=48.92..50.12 rows=60 width=68)
              ->  HashAggregate  (cost=48.92..49.97 rows=60 width=68)
                    Group Key: c.customer_id, (((c.first_name)::text || ' '::text) || (c.last_name)::text)
                    ->  Nested Loop  (cost=12.28..41.01 rows=452 width=57)
                          ->  Hash Join  (cost=12.12..23.85 rows=452 width=25)
                                Hash Cond: (o.customer_id = c.customer_id)
                                ->  Hash Join  (cost=9.78..20.22 rows=452 width=15)
                                      Hash Cond: (oi.order_id = o.order_id)
                                      ->  Seq Scan on order_items oi  (cost=0.00..9.09 rows=509 width=15)
                                      ->  Hash  (cost=6.59..6.59 rows=255 width=8)
                                            ->  Seq Scan on orders o  (cost=0.00..6.59 rows=255 width=8)
                                                  Filter: ((status)::text = 'completed'::text)
                                ->  Hash  (cost=1.60..1.60 rows=60 width=14)
                                      ->  Seq Scan on customers c  (cost=0.00..1.60 rows=60 width=14)
                          ->  Memoize  (cost=0.16..0.27 rows=1 width=18)
                                Cache Key: oi.product_id
                                Cache Mode: logical
                                ->  Index Scan using products_pkey on products p  (cost=0.15..0.26 rows=1 width=18)
                                      Index Cond: (product_id = oi.product_id)*/

-- Observations:
-- Scan types: Uses Seq Scans on orders (filtering status = 'completed' down to 255 rows first), order_items (509 rows), and customers (60 rows), plus a cached Index Scan (products_pkey with Memoize) on products.
/* Join types: Combines orders, order_items, and customers via two Hash Joins, then attaches product prices via a Nested Loop paired with Memoize so repeated product IDs don't re-hit the index.
(product_id is its primary key, and every primary key gets an index automatically.) */
-- Cost & Sort: Aggregates into 60 customer buckets using HashAggregate and sorts them for the top-5 Limit at a very low total estimated cost of 51.13.
 
/*X2 · Before and after. Create big_orders and run the customer_id query before and after adding the index. Record both execution times and work out how many times faster it got.*/

CREATE TABLE big_orders AS
SELECT g AS order_id,
       (random()*20000)::int + 1 AS customer_id,
       DATE '2025-01-01' + (random()*669)::int AS order_date,
       (ARRAY['completed','completed','completed','cancelled'])[1 + (random()*3)::int] AS status
FROM generate_series(1, 500000) g;

ANALYZE big_orders;   -- updates the table statistics the planner uses

-- 1. BEFORE INDEX: (Execution Time: 34.510 ms)
explain analyze 
select * 
from big_orders
where customer_id = 42;

-- 2. AFTER INDEX : : (Execution Time: 1.539 ms)

CREATE INDEX idx_big_orders_customer ON big_orders(customer_id);
EXPLAIN ANALYZE SELECT * FROM big_orders WHERE customer_id = 42;

-- Result: Execution time dropped from 34.510 ms (Seq Scan) to 1.539 ms (Index/Bitmap Scan) after indexing customer_id — 22.4x faster 


/*X3 · Make it sargable. On big_orders, write "orders in March 2026" two ways: with EXTRACT, and with a date range (after creating an index on order_date). Compare the plans and the times.*/

-- 1. Create the index on order_date 
CREATE INDEX IF NOT EXISTS idx_big_orders_order_date ON big_orders(order_date);
ANALYZE big_orders;

-- 2. Non-sargable query (wraps order_date in EXTRACT, forcing a parallel Seq Scan) : Execution Time: 59.834 ms
EXPLAIN ANALYZE
SELECT *
FROM big_orders
WHERE EXTRACT(YEAR FROM order_date) = 2026
  AND EXTRACT(MONTH FROM order_date) = 3;

-- 3. Sargable query (uses an open column range, allowing an Index / Bitmap Index Scan) : Execution Time:  15.253 ms
EXPLAIN ANALYZE
SELECT *
FROM big_orders
WHERE order_date >= DATE '2026-03-01'
  AND order_date <  DATE '2026-04-01';

-- Result: Confirmed idx_big_orders_order_date is created and analyzed first, both queries return the exact same March 2026 rows (~23,000 rows), and the sargable range uses the index while EXTRACT falls back to a parallel Seq Scan.


/*X4 · When an index doesn't help ⭐. Create an index on big_orders(status). Then EXPLAIN a count of status = 'completed' and a count of status = 'cancelled'. Which one uses the index, and why?
Hint: compare what fraction of the table each one matches.*/

-- 1. Create the index on status 
CREATE INDEX IF NOT EXISTS idx_big_orders_status ON big_orders(status);
ANALYZE big_orders;

-- 2. Count 'completed' orders ( = 138836 * 3 = 416408 of the 500,000 rows i.e; 83.3%)
EXPLAIN ANALYZE
SELECT COUNT(*)
FROM big_orders
WHERE status = 'completed';

-- 3. Count 'cancelled' orders (16.7% of the 500,000 rows)
EXPLAIN ANALYZE
SELECT COUNT(*)
FROM big_orders
WHERE status = 'cancelled';

-- Result: 'cancelled' (16.7% of rows) used the index and finished twice as fast (21.5 ms vs. 43.8 ms), while 'completed' (83.3% of rows) skipped the index because reading the whole table straight through is faster when matching almost everything.

/*X5 · Deduplicate safely (STAT 331). Copy the customers table (CREATE TABLE customers_copy AS SELECT * FROM customers;). Using ROW_NUMBER (like R5), 
 * delete the duplicate-name accounts from the copy, keeping the lowest id.*/

-- 1. Create a safe copy of the customers table
DROP TABLE IF EXISTS customers_copy;
CREATE TABLE customers_copy AS 
SELECT * FROM customers;

-- 2. Delete duplicate-name accounts from customers_copy, keeping the lowest customer_id
WITH ranked_customers AS (
	SELECT 
		customer_id,
		ROW_NUMBER() OVER (
			PARTITION BY LOWER(TRIM(first_name)), LOWER(TRIM(last_name)) 
			ORDER BY customer_id ASC
		) AS rn
	FROM customers_copy
)
DELETE FROM customers_copy c
USING ranked_customers rc
WHERE c.customer_id = rc.customer_id
  AND rc.rn > 1;

SELECT COUNT(*) AS remaining_customers
FROM customers_copy;

-- result: 55 remaining customers

DROP TABLE big_orders, customers_copy;