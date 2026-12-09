
-- 01_cohorts_funnels


/*C1 · Cohort sizes. How many customers are in each quarterly cohort 
 * (the quarter of their first completed order)?*/

-- GRAIN:    one row per quarterly cohort
-- FILTERS:  first completed order date of customers 
-- MEASURES: count of customers in each quarterly cohort 
-- TIME: 6 mins

with customer_cohort as(
	select customer_id,
	date_trunc('quarter', MIN(order_date))::date as cohort_quarter
	from orders
	where status = 'completed'
	group by customer_id 
)
select cohort_quarter, count(*) as cohort_size
from customer_cohort
group by cohort_quarter
order by cohort_quarter asc;

-- result: 7 cohorts. The largest is 2026-Q2 with 16, and the largest in 2025 is 2025-Q4 with 11.


/*C2 · Next-quarter retention. For each cohort, what % of customers placed a completed order in the next quarter (Q+1)? 
Show NULL for cohorts where Q+1 isn't fully in the data yet.*/

-- GRAIN:    one row per cohort
-- FILTERS:  completed order date of customers 
-- MEASURES: % of customers placed a completed order in the next quarter (Q+1)
-- TIME: 20 mins


with customer_cohort as(
	select customer_id,
	-- Get Q0
	date_trunc('quarter', MIN(order_date))::date as cohort_quarter
	from orders
	where status = 'completed'
	group by customer_id 
),
activity as(
	select customer_id, cohort_quarter,
	-- Add 3 months to Q0 and truncate to get the 1st day of the next calendar quarter (Q+1)
	date_trunc('quarter', cohort_quarter + interval '3 month')::date as next_quarter
	from customer_cohort
),
counts as(
	select a.cohort_quarter, 
	-- Count all unique customers belonging to that Q0
	count(distinct a.customer_id) as cohort_size,
	-- Count unique cohort customers who placed at least one completed order in Q+1
	count(distinct o.customer_id) as retained_customers
	from activity a
	left join orders o on o.customer_id = a.customer_id 
	and o.status = 'completed'
	-- Restrict follow-up order matches strictly to the customer's Q+1 calendar quarter
	and date_trunc('quarter', o.order_date)::date = a.next_quarter 
	group by a.cohort_quarter
)
select cohort_quarter, cohort_size,retained_customers,
	case 
		-- Check whether the last day of Q+1 falls on or before the dataset end date (2026-10-31)
		when (cohort_quarter + interval '6 months' - interval '1 day')<= '2026-10-31'
		then round(100.0 * retained_customers / nullif(cohort_size,0)) 
		else null
	end as retained_pct
from counts
group by cohort_quarter, cohort_size, retained_customers
order by cohort_quarter desc;

-- result:  67% of customers placed a completed order in the 2025-Q2, 2025-Q4 18%. 2026-Q3 is NULL.


/*C3 · Activation by signup quarter. For each signup quarter, what % of customers completed an order within 90 days of signing up?*/

-- GRAIN:    one row per quarter
-- FILTERS:  completed an order within 90 days of signing up 
-- MEASURES: % of customers completed an order within 90 days of signing up?*/
-- TIME: 12:40 mins

with customer_cohort as(
	select c.customer_id, MAX(o.customer_id) AS activated_id,
	date_trunc('quarter', c.signup_date)::date as cohort_signup
	from customers c
	left join orders o on o.customer_id = c.customer_id 
	and o.status = 'completed'
	and o.order_date between c.signup_date and (c.signup_date + interval '90 days')::date 
	group by c.customer_id, c.signup_date 
)
select cohort_signup,count(distinct activated_id) as active_signups,
count(DISTINCT customer_id) AS total_signups,
round(100.0 * count(distinct activated_id)/NULLIF(count(DISTINCT customer_id),0),1) AS activation_pct
FROM customer_cohort
group by cohort_signup
order by cohort_signup asc;

-- result: 2025-Q1: 8 of 15 = 53.3% · 2026-Q2: 9 of 9 = 100%

/*C4 · Build the funnel. Reproduce the 5-step funnel table above in SQL, including step conversion and overall %.
*/

-- PATTERN:  Funnel = counts per step (UNION ALL) + LAG for step conversion + FIRST_VALUE for overall
-- GRAIN:    one row per funnel step
-- FILTERS:  depends on the step (any order / completed orders)
-- MEASURES: customers reaching each step; % of previous step; % of step 1
-- TIME: SKIP

WITH completed_counts AS (               -- helper: completed orders per paying customer
    SELECT customer_id, COUNT(*) AS completed_orders
    FROM orders
    WHERE status = 'completed'
    GROUP BY customer_id
),
funnel AS (                              -- Part 1 + 2: one row per step, stacked
    SELECT 1 AS step, 'Signed up' AS step_name,
           COUNT(*) AS customers
    FROM customers

    UNION ALL
    SELECT 2, 'Placed any order',
           COUNT(DISTINCT customer_id)
    FROM orders

    UNION ALL
    SELECT 3, 'Completed an order',
           COUNT(*)
    FROM completed_counts

    UNION ALL
    SELECT 4, '2+ completed orders',
           COUNT(*) FILTER (WHERE completed_orders >= 2)
    FROM completed_counts

    UNION ALL
    SELECT 5, '5+ completed orders',
           COUNT(*) FILTER (WHERE completed_orders >= 5)
    FROM completed_counts
)
SELECT step,                             -- Part 3: percentages
       step_name,
       customers,
       ROUND(100.0 * customers / LAG(customers) OVER (ORDER BY step), 1)         AS step_conversion_pct,
       ROUND(100.0 * customers / FIRST_VALUE(customers) OVER (ORDER BY step), 1) AS overall_pct
FROM funnel
ORDER BY step;

/*C5 · Funnel split ⭐. Split funnel step 4 (2+ completed orders) by the channel of the customer's first completed order. 
 Which channel's customers are most likely to come back?*/

WITH ranking_orders AS (               -- helper: completed orders per paying customer
    SELECT customer_id, channel,
    row_number() over(partition by customer_id order by order_date, order_id) as rnk
    FROM orders
    WHERE status = 'completed'
),
customer_summary AS (                              -- Part 1 + 2: one row per step, stacked
    select customer_id, MAX(channel) filter (where rnk = 1) as first_channel,
    count(*) as completed_orders
    from ranking_orders
    group by customer_id
)
SELECT first_channel,
count(*) as step_3_customers, -- Completed an order
count(*) filter (where completed_orders >=2) as step_4_customers, -- 2+ completed orders
round(100.0 * count(*) filter (where completed_orders >=2)/ nullif(count(*),0),1) as repeat_rate_pct
FROM customer_summary
GROUP BY first_channel
ORDER BY repeat_rate_pct DESC;

-- result: web: 23 of 29 = 79.3% · app : 9 of 13 = 69.2% · store : 8 of 12 = 66.7%