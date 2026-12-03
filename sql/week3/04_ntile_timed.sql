
-- 04_ntile_timed


/* W1 · Typical order by channel. What's the median completed order value for each channel?*/
 
	-- GRAIN:    one row per channel
	-- FILTERS:  completed order value for each channel
	-- MEASURES: calculate median of completed order value for each channel
	-- time : 5 mins

	with order_total as(	
	select o.order_id , o.channel,
	sum(oi.quantity * p.unit_price *(1- oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where status = 'completed'
	group by o.order_id , o.channel 
	)
	select channel,
	round(percentile_cont(0.5) within group (order by revenue)::numeric,2) as median
	from order_total
	group by channel 
	order by median desc;
	
	-- result: app: 73.52, store: 66.14, web: 61.65

/*W2 · Quartile behaviour. Using the revenue quartiles above, what's the average number of days between orders for the top quartile versus the bottom quartile? (Only customers with 2 or more completed orders have a gap.)*/
	
	-- GRAIN:    one row per order
	-- FILTERS:  computes consecutive completed order gaps
	-- MEASURES: average number of days between orders for the top quartile versus the bottom quartile
	-- time : 10 mins
	
	WITH customer_revenue AS (
    SELECT o.customer_id, 
           SUM(oi.quantity * p.unit_price * (1 - oi.discount_pct)) AS revenue,
           COUNT(DISTINCT o.order_id) AS orders
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    JOIN products p     ON p.product_id = oi.product_id
    WHERE o.status = 'completed'
    GROUP BY o.customer_id
),
quartiles AS (
    SELECT *, NTILE(4) OVER (ORDER BY revenue DESC, customer_id) AS quartile
    FROM customer_revenue
),
order_gaps as(
	select q.quartile, q.customer_id,
	o.order_date - lag(o.order_date) over(partition by o.customer_id order by o.order_date, o.order_id) as days_between
	from quartiles q
	join orders o on o.customer_id = q.customer_id 
	where o.status = 'completed'
)
SELECT quartile,
       COUNT(customer_id) AS customers,
       count(*) as gap_count,
       ROUND(AVG(days_between), 1)  AS avg_days
FROM order_gaps
where quartile in (1,4) and days_between is not null
GROUP BY quartile
ORDER BY quartile;
	
/*W3 · Best seller each month. For each month of 2026, which product sold the most units? Keep ties. How many months had a tie for first place?*/

-- GRAIN:    one row per month
-- FILTERS:  product sold the most units
-- MEASURES: For each month of 2026, product sold the most units
-- time : 10 mins

with monthly_product_units as(
select date_trunc('month',o.order_date)::date as month,
 p.product_name,  sum(oi.quantity) as unit_sold
 from products p
join order_items oi on oi.product_id = p.product_id 
join orders o on o.order_id = oi.order_id 
where o.status = 'completed' and o.order_date >= '2026-01-01'
group by  month,p.product_name
),
ranking_products as(
	select * ,
	rank() over(partition by month order by unit_sold desc) as rnk
	from monthly_product_units
)
select month,product_name, unit_sold
from ranking_products
where rnk = 1
order by month, product_name desc;

-- correct query: 

-- PATTERN:  9. Ranking (window), RANK keeps ties
-- GRAIN:    one row per month × product (step 1), then one row per tied month (step 2)
-- FILTERS:  completed orders, 2026
-- MEASURES: units sold per product per month; rank within month; months where rank 1 is shared

WITH monthly_product_units AS (
    SELECT DATE_TRUNC('month', o.order_date)::date AS month,
           p.product_id,
           p.product_name,
           SUM(oi.quantity) AS units_sold
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    JOIN products p     ON p.product_id = oi.product_id
    WHERE o.status = 'completed'
      AND o.order_date >= '2026-01-01' AND o.order_date < '2027-01-01'
    GROUP BY 1, p.product_id, p.product_name
),
ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY month ORDER BY units_sold DESC) AS rnk
    FROM monthly_product_units
),
top_products AS (
    SELECT month, product_name, units_sold
    FROM ranked
    WHERE rnk = 1
)
-- /*
-- Part 1: the winners, ties included
SELECT month, product_name, units_sold
FROM top_products
ORDER BY month, product_name;
*/
-- part 2:

SELECT COUNT(*) AS months_with_tie
FROM (
    SELECT month
    FROM top_products
    GROUP BY month
    HAVING COUNT(*) > 1          -- more than one product at rank 1 = a tie
) tied_months;

/*W4 · Growing baskets. Among customers with 2 or more completed orders, what % had a most recent completed order larger than the one before it?*/

-- GRAIN:    one row per customer
-- FILTERS:  most recent completed order larger than the one before it
-- MEASURES: % of  most recent completed order larger than the one before it
-- time: 7:30 min

with order_details as(
	select o.customer_id, o.order_date , o.order_id,
	sum(oi.quantity * p.unit_price *(1- oi.discount_pct)) as revenue
	from orders o
	join order_items oi on oi.order_id = o.order_id 
	join products p on p.product_id = oi.product_id 
	where o.status = 'completed'
	group by o.customer_id , o.order_date , o.order_id
),
order_seq as(
	select customer_id, revenue,
	lag(revenue) over(partition by customer_id order by order_date, order_id ) as prev_revenue,
	row_number() over(partition by customer_id order by order_date desc, order_id desc) as rnk
	from order_details
)
select count(*) filter (where revenue>prev_revenue) as growing_basket_revenue,
count(*) as total_repeat_customers,
round(100.0 * count(*) filter (where revenue>prev_revenue)/nullif(count(*),0),2) as pct
from order_seq
where rnk = 1 and prev_revenue is not null;

-- result: 55% of customers had a most recent completed order larger than the one before it

/*W5 · Milestone. On what date was the 100th completed order placed (counting all time, in date order)?*/

-- GRAIN:    one row per order
-- FILTERS:  100th completed order placed 
-- MEASURES: date of the 100th completed order placed 
-- time: 2 min

with order_rnk as(
select order_id,order_date,
row_number() over( order by order_date , order_id ) as rnk
from orders
where status = 'completed'
)
select order_id, order_date
from order_rnk
where rnk = 100;

-- result: 2026-03-25 (order 81)

/* W6 · Channel mix. For each channel, which category has the largest share of that channel's revenue, and what's the share?*/

-- GRAIN:    one row per  channel
-- FILTERS:  category has the largest share of that channel's revenue 
-- MEASURES:  % of the category that has the largest share of that channel's revenue 
-- time: 7:30 mins

with channel_revenue as(
select o.channel, p.category,
sum(oi.quantity * p.unit_price *(1- oi.discount_pct)) as revenue
from orders o
join order_items oi on oi.order_id = o.order_id 
join products p on p.product_id = oi.product_id 
where o.status = 'completed'
group by o.channel, p.category
),
per_channels_total as(
select channel, category, revenue,
sum(revenue) over(partition by channel) as total_revenue,
rank() over(partition by channel order by revenue desc)as rnk
from channel_revenue
group by channel, category,revenue
)
select channel, category,
round(100.0 * revenue / nullif(total_revenue,0),1) as pct
from per_channels_total
where rnk = 1
group by channel, category,revenue, total_revenue
order by pct desc;

-- result: Equipment leads in every channel: web 63.1%, app 61.2%, store 60.4%
