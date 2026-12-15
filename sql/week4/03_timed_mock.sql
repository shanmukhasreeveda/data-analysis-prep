
/*Q1 · Lapsed customers.
"How many customers who bought from us in 2025 haven't completed an order in the last 90 days?"*/

-- PATTERN: conditional counting
-- GRAIN:    one row per customer
-- FILTERS:  customers who bought from us in 2025 haven't completed an order in the last 90 days
-- MEASURES: count of customers who bought from us in 2025 haven't completed an order in the last 90 days
-- TIME: 7 mins


	with active_customers as(
	select customer_id,
	count(*) filter (where order_date >= '2025-01-01' and order_date<'2026-01-01') as orders_2025,
	MAX(order_date) as last_completed_order
	from orders
	where status = 'completed' 
	group by customer_id
	),
	cutoff as(
		select (MAX(order_date) - interval '90 days')::date as cutoff_date
		from orders
		where status = 'completed'  
	)
	select count(*) as lapsed_2025_customers
	from active_customers ac
	cross join cutoff c
	where ac.orders_2025 >=1 and ac.last_completed_order < c.cutoff_date;
	 
-- RESULT: There are 12 customers.
	
/*Q2 · Problem months.
"For each month of 2026, what % of orders ended up cancelled or refunded? Which month was worst?"
(Here, every order counts in the base, whatever its status.)*/
	
-- PATTERN:  conditional counting
-- GRAIN:    one row per month
-- FILTERS:  orders ended up cancelled or refunded
-- MEASURES: % of orders ended up cancelled or refunded
-- TIME: 7:40 mins
	
select date_trunc('month', order_date)::date as month,
	count(*) filter (where status in('cancelled', 'refunded'))as customer_count,
	count(*) as total,
	round(100.0 * count(*) filter (where status in('cancelled', 'refunded'))/ nullif(count(*),0),1) as order_pct
from orders
where order_date >= '2026-01-01' and order_date < '2026-11-01'
group by month
order by order_pct desc;

-- RESULT: 21.4% of orders ended up cancelled or refunded in January 2026,and then Maech with 20 %

/*Q3 · Coffee loyalists.
"Among customers with at least 2 completed orders, how many included a Coffee product in every completed order?"*/

-- PATTERN:  ALL or None
-- GRAIN:    one row per completed orders
-- FILTERS:  orders included a Coffee product
-- MEASURES: count of customers with at least 2 completed orders, that included a Coffee product in every completed order
-- TIME: 7 mins

with order_coffee_flag as(
	select o.order_id, o.customer_id,
	MAX(case when lower(trim(p.category)) ='coffee' then 1 else 0 end) as has_coffee
	from orders o
	join order_items oi on oi.order_id = o.order_id
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed'
	group by o.order_id, o.customer_id
),
coffee_loyalists as(
	select customer_id
	from order_coffee_flag
	group by customer_id
	having count(*) >=2 and min(has_coffee) = 1
)
select count(*) as coffee_loyalists_count
from coffee_loyalists;

--RESULT: There are 5 customers 

/*Q4 · City concentration.
"What share of completed revenue comes from our top 3 cities, individually and combined?"
(Remember that the city names need cleaning.)*/

-- PATTERN:  Share of a total
-- GRAIN:    one row per city
-- FILTERS:  top 3 cities
-- MEASURES: share of completed revenue comes from our top 3 cities, individually and combined
-- TIME: 7 mins

WITH city_total AS (
	SELECT 
		INITCAP(TRIM(c.city)) AS cleaned_city,
		SUM(oi.quantity * p.unit_price * (1 - oi.discount_pct)) AS revenue
	FROM customers c
	JOIN orders o       ON o.customer_id = c.customer_id
	JOIN order_items oi ON oi.order_id = o.order_id 
	JOIN products p     ON p.product_id = oi.product_id 
	WHERE o.status = 'completed'
	GROUP BY INITCAP(TRIM(c.city))
),
ranked_cities AS (
	SELECT 
		cleaned_city,
		revenue,
		SUM(revenue) OVER () AS grand_total,
		ROW_NUMBER() OVER (ORDER BY revenue DESC, cleaned_city ASC) AS rnk
	FROM city_total
)
SELECT 
	cleaned_city,
	ROUND(revenue, 2) AS city_revenue,
	ROUND(100.0 * revenue / NULLIF(grand_total, 0), 1) AS individual_share_pct,
	ROUND(100.0 * SUM(revenue) OVER () / NULLIF(grand_total, 0), 1) AS combined_top_3_share_pct
FROM ranked_cities
WHERE rnk <= 3
ORDER BY rnk ASC;

-- RESULT: Calgary 24.2%, Burnaby 17.4%, Surrey 15.2%. Combined: 56.7%