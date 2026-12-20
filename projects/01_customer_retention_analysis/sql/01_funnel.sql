
-- Project 1 · Query 1: Customer lifecycle funnel
-- Question: Where do customers drop off between signing up and becoming loyal?

-- Approach: one row per funnel step, built with UNION ALL. A helper CTE COUNTs completed
--           orders per customer. LAG gives step-to-step conversion; FIRST_VALUE gives % of sign-ups.
-- Data: completed orders only from step 3 onward.

WITH completed_count AS(
    SELECT customer_id, COUNT(*) AS orders_completed
    FROM orders 
    WHERE status = 'completed'
    GROUP BY customer_id
),
funnel AS(
    SELECT 1 AS step, 'Signed up' AS step_name,
    COUNT(*) AS customers
    FROM customers 

    union all

    SELECT 2 , 'Placed any order',
    COUNT(distinct customer_id) 
    FROM orders 

    union all

    SELECT 3, 'Completed an order',
    COUNT(*)
    FROM completed_count

    union all

    SELECT 4, '2+ completed orders',
    COUNT(*) FILTER (WHERE orders_completed >= 2)
    FROM completed_count

    union all

    SELECT 5, '5+ completed orders',
    COUNT(*) FILTER (WHERE orders_completed >= 5)
    FROM completed_count
)
SELECT step, step_name, customers,
ROUND(100.0 * customers/ LAG(customers) OVER (ORDER BY step),1) AS step_conversion_pct,
ROUND(100.0 * customers/ FIRST_VALUE(customers) OVER (ORDER BY step),1) AS overall_pct
FROM funnel
ORDER BY step;

-- Result: 60 → 54 → 54 → 40 → 26
-- Insight: 14 of 54 paying customers (26%) never place a second completed order.
--          The 2+ → 5+ step converts at 65%, the same 14-customer drop in absolute terms.