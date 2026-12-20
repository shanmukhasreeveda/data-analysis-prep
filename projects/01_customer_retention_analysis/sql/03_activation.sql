
-- Project 1 · Query 3: Activation within 90 days, by signup quarter
-- Question: How many new sign-ups place a completed order within their first 90 days?
-- Approach: one row per customer with an explicit activated flag (1/0), built from customers
--           LEFT JOIN orders, with every order condition in ON so customers who never ordered
--           stay in the base. Then the flag is averaged per signup quarter.
-- Data: all 60 customers; completed orders only; "within 90 days" = before day 90 after signup.


WITH customer_activatiON AS(
	SELECT c.customer_id,
	DATE_TRUNC('QUARTER',c.signup_date)::DATE AS cohort_signup,
	MAX(
		CASE
			WHEN o.order_id IS NOT NULL THEN 1
			ELSE 0
		END
	) AS activatiON_id
	FROM customers c
	LEFT JOIN orders o ON o.customer_id  = c.customer_id AND o.status = 'completed'
	AND o.order_date >= c.signup_date AND o.order_date < (c.signup_date + interval '90 days') 
	GROUP BY c.customer_id
)
SELECT cohort_signup, SUM(activatiON_id) AS active_signup,
COUNT(*) AS total_signup,
round(100.0 *  SUM(activatiON_id)/NULLIF(COUNT(*),0),1) AS active_pct
FROM customer_activatiON
GROUP BY cohort_signup
ORDER BY cohort_signup ASC;

/* RESULT (6 rows, one per signup quarter)
   signup_quarter  activated / signups  activation_pct
   2025-Q1              8 / 15              53.3
   2025-Q2              3 / 10              30.0
   2025-Q3              3 / 14              21.4
   2025-Q4              4 /  6              66.7
   2026-Q1              4 /  6              66.7
   2026-Q2              9 /  9             100.0

   INSIGHTS
   - Activation is weakest for mid-2025 sign-ups (21–30%) and strongest for 2026-Q2 (all 9 activated).
   - Since 2025-Q4, every quarter has activated at least two-thirds of new sign-ups.

   CAVEAT
   - Quarters have only 6–15 sign-ups, so one customer moves a rate by 7–17 points.
*/