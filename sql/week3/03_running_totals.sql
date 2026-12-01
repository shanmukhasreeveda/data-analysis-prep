
-- 03_running_totals

/*T1 · YTD milestone. In 2026, in which month did cumulative completed revenue first pass $10,000?*/

-- time: 4:40 mins

with monthly_revenue as(
	select date_trunc('month',o.order_date)::date as month,
	sum(oi.quantity * p.unit_price *(1-oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' and o.order_date >='2026-01-01'
	group by month
),
ytd_revenue_claculator as(
	select month, round(sum(revenue) over(order by month),2) as ytd_revenue
	from monthly_revenue
)
select month, ytd_revenue
from ytd_revenue_claculator
where ytd_revenue >= 10000
order by month
limit 1;

-- Result: August 2026 with YTD revenue of 12,007.96$.
-- NOTE: sum(revenue) over(order by month) - gives cummilative running total

/*T2 · Share with a window. Redo B6 (category share of revenue) in one query using SUM(...) OVER ().
 * B6 · Revenue mix. Each category's share (%) of total revenue.*/

-- time: 4:35 mins

with category_revenue as(
	select p.category,
	sum(oi.quantity * p.unit_price *(1-oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' 
	group by p.category
)
select category, 
	round( 100.0 * revenue/ sum(revenue) over(),1) as revenue_pct
	from category_revenue
group by category, revenue;

-- reult: Equipment 62.0%, Coffee 19.6%, Tea 11.9%, Merch 6.5%
-- NOTE:  SUM(revenue) OVER () with empty parentheses—which calculates the grand total revenue across all 4 categories on every row.

/*T3 · Moving average. What is the 3-month moving average of completed revenue for October 2026?*/
-- time: 2:25 mins

with monthly_revenue as(
	select date_trunc('month',o.order_date)::date as month,
	sum(oi.quantity * p.unit_price *(1-oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' and o.order_date >='2026-01-01'
	group by month
)
select month,
round(avg(revenue) over (order by month rows between 2 preceding and current row),2) as moving_avg
from monthly_revenue;
-- result: 2,251.4 $

/*T4 · Spend milestone. Using each customer's running lifetime spend (completed orders, in date order), 
 * how many customers ever reached $300, and on average on which order number did they reach it?*/

-- time: 10 mins

with order_revenue as(
	select o.customer_id, o.order_id, o.order_date,
	sum(oi.quantity * p.unit_price *(1-oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' 
	group by o.customer_id, o.order_id, o.order_date
),
running_total as(
	select customer_id, order_id, revenue,
	sum(revenue) over (partition by customer_id order by order_date, order_id) as cumulative_total,
	row_number() over (partition by customer_id order by order_date, order_id) as order_rnk
	from order_revenue
)
select count(*) as customers_reached_300,
round(avg(order_rnk) ,1) as avg_order_number
from running_total
where cumulative_total >= 300 and cumulative_total - revenue < 300;

-- result: 28 customers, on average at order number 3.9
-- Check: Confirmed cumulative_total - revenue equals prior spend (< $300), guaranteeing each qualifying customer matches on exactly one row at their first crossing order.

/*T5 · Pareto (80/20 thinking) ⭐. Rank customers by lifetime completed revenue. How many of the top customers does it take to reach 50% of total revenue?*/

-- time: 13 mins

with order_revenue as(
	select o.customer_id,
	sum(oi.quantity * p.unit_price *(1-oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' 
	group by o.customer_id
),
revenue_calculator as(
	select revenue , row_number() over (order by revenue desc, customer_id asc) as rnk,
	sum(revenue) over (order by revenue desc, customer_id asc) as running_revenue,
	sum(revenue) over () as total_revenue
	from order_revenue
)
select rnk as top_customers
from revenue_calculator
where running_revenue >= 0.50 * total_revenue and running_revenue - revenue < 0.50 * total_revenue;

-- result: 13 customers (out of 54 paying)

/*T6 · Share within a group. For each category, which product has the largest share of its category's revenue, and what is that share?*/

with product_revenue as(
	select p.category, p.product_name,
	sum(oi.quantity * p.unit_price *(1-oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed' 
	group by p.category, p.product_name
),
category_shares as(
	select category, product_name, revenue,
	sum(revenue) over(partition by category) as  running_sum,
	rank() over(partition by category order by revenue desc) as rnk
	from product_revenue
)
select category, product_name, round(revenue , 2) as product_revenue,
ROUND(running_sum, 2) AS category_revenue,
round(100.0 * revenue/ nullif(running_sum,0),1) as pct
from category_shares
where rnk = 1
order by pct desc;

-- result: Merch: Tote Bag 58.6% · Tea: Matcha 50g 57.3% · Equipment: Burr Grinder 53.5% · Coffee: House Blend 1kg 38.6%