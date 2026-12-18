
-- 02_cohorts_redo


/* C2 : For each quarterly cohort (the quarter of a customer's first completed order), what % placed a completed order in the next quarter (Q+1)?
 *  Show NULL where Q+1 isn't fully in the data. Data ends 2026-10-31."*/


-- ASKS:    1) For each quarterly cohort % placed a completed order in the next quarter (Q+1)
-- 			2) NULL where Q+1 isn't fully in the data.
-- POOL:     every completed order with in the order date '2026-10-31'
-- GRAIN:     one row per cohort (quarter of 1st completed order)
-- PATTERN: 	Cohorts and funnels
-- FILTERS:  status = 'completed' and q_after <= 1
-- MEASURES: cohort size (Q+0), active customers in (Q+1), (Q+1) retention & (NULL when Q+1 hasn't fully ended by the date end (2026-10-31))
-- TIME: 8 mins 20 sec

with first_orders as(
	select customer_id, MIN(order_date) as first_order
	from orders
	where status = 'completed'
	group by customer_id
),
activity as(
	select f.customer_id, 
	date_trunc('quarter',f.first_order)::date as cohort,
	(extract(year from o.order_date) * 4 + extract(quarter from o.order_date)) - 
	(extract(year from f.first_order) * 4 + extract(quarter from f.first_order)) as q_after
	from first_orders f
	join orders o on o.customer_id = f.customer_id and o.status = 'completed'
),
counts as(
	select cohort, 
	count(distinct customer_id) filter (where q_after = 0) as cohort_size,
	count(distinct customer_id) filter (where q_after = 1) as retention_q1
	from activity
	group by cohort
)
select cohort,cohort_size,retention_q1,
case
	when cohort + interval '6 months' <= '2026-11-01'
	then round(100.0 * retention_q1/ nullif(cohort_size,0),0)
end as q1_retention_pct
from counts
order by cohort;

/*Result: In total there are 7 cohorts till from 2025 to till 2026-10-31, 
  in which 2025 - Q3 has 71 % of retention rate (HIGHEST) , and 2025-Q4 HAS 18%(LOWEST)  and 2026-Q3 has null.
 */


/*C3: "For each signup quarter, what % of customers completed an order within 90 days of signing up?"*/

-- ASKS:     1) for each signup quarter, what % of customers completed an order within 90 days of signing up
-- POOL:     all customers in customers (including those with 0 orders; LEFT JOIN orders)
-- GRAIN:    step 1 (customer_activation): one row per customer
--           step 2 (final):               one row per signup quarter
-- PATTERN:  5. Keep all rows + 2. Pre-aggregate, then calculate + 3. Conditional counting
-- FILTERS:  right-table filters in ON: o.status = 'completed' AND o.order_date >= c.signup_date AND o.order_date < (c.signup_date + INTERVAL '90 days')::date
-- MEASURES: explicit activated_flag (1 or 0), COUNT(*) AS total_signups, SUM(activation_id) AS active_signups, round(100.0 *  sum(activation_id)/nullif(count(*),0),1) as active_pct
-- TIME: 4mins

with customer_activation as(
	select c.customer_id,
	date_trunc('quarter',c.signup_date)::date as cohort_signup,
	max(
		case
			when o.order_id is not null then 1
			else 0
		end
	) as activation_id
	from customers c
	left join orders o on o.customer_id  = c.customer_id and o.status = 'completed'
	and o.order_date >= c.signup_date and o.order_date < (c.signup_date + interval '90 days') 
	group by c.customer_id
)
select cohort_signup, sum(activation_id) as active_signup,
count(*) as total_signup,
round(100.0 *  sum(activation_id)/nullif(count(*),0),1) as active_pct
from customer_activation
group by cohort_signup
order by cohort_signup asc;

-- result: 6 quarters. 2025-Q1: 8 of 15 = 53.3% · 2025-Q2 3/10 = 30.0% · 2025-Q3 3/14 = 21.4% · 2025-Q4 4/6 = 66.7% · 2026-Q1 4/6 = 66.7% · 2026-Q2 9/9 = 100%