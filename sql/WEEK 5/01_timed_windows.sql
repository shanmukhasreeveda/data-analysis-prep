
-- 01_timed_windows


/*WA · Second-order channel.
"For customers who placed a second completed order, which channel did they use for it? Count the customers per channel."*/

-- ASKS:    1) second completed order
--			2) channel used
--			3) count customers per channel
-- POOL:     customers with 2+ completed orders (40)
-- GRAIN:    one row per channel
-- PATTERN:  ranking window
-- FILTERS:  status = 'completed'
-- MEASURES: Count the customers per channel
-- TIME: 3 MIN 20 SEC

with ranking_orders as(
	select customer_id, channel,
	row_number() over(partition by customer_id order by order_date, order_id) as rnk
	from orders
	where status = 'completed'
)
select channel, count(*) as customers
from ranking_orders
where rnk = 2
group by channel
order by customers desc;

-- result : web 18, store 13, app 9 (40 customers)

/*WB · Speeding up?
"On average, how many days pass between a customer's 1st and 2nd completed orders, and between their 2nd and 3rd? Are repeat customers ordering faster?"*/


-- ASKS:    1) average days pass between a customer's 1st and 2nd completed orders
--			2) average days pass between a customer's 2nd and 3rd completed orders
--			3) whether repeat customers ordering faster
-- POOL:     customers with >= 2 completed orders
-- GRAIN:   step 1 (ordered): one row per completed order
--          step 2 (final):   one row total (summary averages)
-- PATTERN:   Ranking (window) +  LAG  (window) +  Pre-aggregate, then calculate
-- FILTERS:  status = 'completed'
-- MEASURES: ROW_NUMBER() per customer, order_date - LAG(order_date) per customer, AVG(days_since_prev) for order 2 vs order 3
-- TIME: 4 mins 40 sec

with ordered as(
select customer_id,row_number() over(partition by customer_id order by order_date, order_id) as rnk,
order_date - lag(order_date) over(partition by customer_id order by  order_date, order_id) as date_diff
from orders
where status = 'completed'
)
select count(distinct customer_id) as customers,round( avg(date_diff) filter (where rnk = 2),1) as avg_days_1st_to_2nd,
round( avg(date_diff) filter (where rnk = 3),1) as avg_days_2nd_to_3rd,
round( avg(date_diff) filter (where rnk = 2),1) >
round( avg(date_diff) filter (where rnk = 3),1) as is_speeding_up
from ordered
where rnk in (2,3);

-- result:  1st → 2nd: 83.3 days (40 customers) · 2nd → 3rd: 55.3 days (34 customers). Yes, faster.

/*WC · Half-year mark.
"In 2025, in which month did cumulative completed revenue first pass 50% of the full year's revenue?"*/

-- ASKS:    1) month did cumulative completed revenue first pass 50% of the full year's revenue in 2025
-- POOL:     get month from order_date from ORDERS and calcualte the revenue from ORDER_ITEMS and PRODUCTS	
-- GRAIN:   step 1 (monthly_rev): one row per month in 2025
--           final answer:   one row (the first month passing 50% of 2025 completed revenue)
-- PATTERN:    Running totals 
-- FILTERS:  status = 'completed' and year = 2025
-- MEASURES: SUM(revenue) OVER (ORDER BY order_date) to calcuate the running total
-- TIME: 4 mins

with revenue_calc as(
	select date_trunc('month', order_date)::date as month,
	sum(oi.quantity * p.unit_price *(1- oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' and o.order_date >= '2025-01-01' and  o.order_date <'2026-01-01'
	group by month
),
running_total as(
select month, revenue,
sum(revenue) over (order by month) as cumulative_revenue,
round(100.0 * sum(revenue) over (order by month) / nullif(sum(revenue) over(),0),1) as cumulative_pct
from revenue_calc
)
select month, cumulative_pct
from running_total
where cumulative_pct >= 50
order by month
limit 1;

-- result: September 2025 (cumulative 50.6%)

/*WD · Typical gap.
"What's the median number of days between a customer's consecutive completed orders? How does it compare with the mean, and why might they differ?"*/

-- ASKS:    1) median number of days between a customer's consecutive completed orders
--			2) compare with the mean
-- POOL:     all consecutive completed-order pairs (201 gaps)
-- GRAIN:   step 1 (gaps): one row per consecutive completed-order pair (2nd+ completed order per customer)
--           final answer:  one row total (median and mean gap in days)
-- PATTERN:    Buckets and medians 
-- FILTERS:  status = 'completed' 
-- MEASURES: to calcuate date_diff = order_date - lag(order_date) over(partition by customer_id order by order_date, order_id)
--			 median PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY date_diff ) and 
--			for mean calculate the avg(date_diff)
-- TIME: 2 mins 30 sec

with gaps as(
	select order_date - lag(order_date) over(partition by customer_id order by order_date, order_id) as date_diff
	from orders
	where status = 'completed'
)
select count(date_diff) as total_gap_days,
round(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY date_diff)::numeric,1) as median,
round(avg(date_diff),1) as mean
from gaps ;

-- result: Median 36 days vs mean 54.9 (201 gaps)
-- (The distribution is right-skewed—most repeat orders happen around 36 days apart, while a small number of customers who took months to return pull the mean up to 54.9 days.)

/*WE · 80/20 within categories ⭐.
"For each category, how many of its top-selling products (by 2026 completed revenue) 
does it take to reach 80% of that category's 2026 revenue?"*/

-- ASKS:     1) for each category, count how many top-selling products (by 2026 completed revenue) it takes to reach 80% of that category's 2026 revenue
-- POOL:     all completed order items in 2026 joined to products (categories with 2026 completed sales)
-- GRAIN:    step 1 (product_rev): one row per (category, product_id)
--           step 2 (running_rev): one row per (category, product_id) with running revenue & category total
--           step 3 (final):       one row per category
-- PATTERN:  2. Pre-aggregate, then calculate + Running totals and shares (window)
-- FILTERS:  o.status = 'completed' AND o.order_date >= '2026-01-01' AND o.order_date < '2027-01-01'
-- MEASURES: SUM(oi.quantity * p.unit_price * (1 - oi.discount_pct)) per product; running SUM() OVER (PARTITION BY category ORDER BY rev DESC, product_id) vs 0.80 * SUM() OVER (PARTITION BY category); COUNT(*) of products needed to reach 80%
-- TIME: 7 mins 30 sec

with product_revenue as(
	select p.category, p.product_id,
	SUM(oi.quantity * p.unit_price * (1 - oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id
	join products p on p.product_id = oi.product_id
	where o.status = 'completed' and o.order_date >= '2026-01-01' AND o.order_date < '2027-01-01'
	group by p.category, p.product_id
),
running_total as(
	select category, product_id, revenue,
	SUM(revenue) OVER (PARTITION BY category ORDER BY revenue DESC, product_id) as cummu_revenue,
	SUM(revenue) OVER (PARTITION BY category) as category_total_revenue
	from product_revenue
)
select category, 
count(*) filter (where cummu_revenue - revenue < 0.80 * category_total_revenue) as products_to_reach_80_pct
from running_total
group by category 
order by category;
-- result: Coffee 3, Equipment 3, Merch 2, Tea 2


