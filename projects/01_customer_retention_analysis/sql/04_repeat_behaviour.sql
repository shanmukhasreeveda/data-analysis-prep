
-- Project 1 · Query 4: Repeat-purchase behaviour
-- Questions: (a) How long do customers take to place their 2nd and 3rd orders?
--            (b) Does the channel of a customer's first order predict whether they come back?
-- Approach: (a) ROW_NUMBER numbers each customer's completed orders; LAG gives the days since
--               the previous one; averages are taken for order 2 and order 3.
--           (b) ROW_NUMBER picks each customer's first completed order and its channel;
--               a per-customer count of completed orders gives the repeat rate (2+ orders) per channel.
-- Data: completed orders only; same-day ties broken by order_id.


-- (a) How long do customers take to place their 2nd and 3rd orders?

WITH ordered AS (
    SELECT customer_id, ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS rnk,
           order_date - LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS date_diff
    FROM orders
    WHERE status = 'completed'
)
SELECT COUNT(DISTINCT customer_id) AS customers,
       ROUND(AVG(date_diff) FILTER (WHERE rnk = 2), 1) AS avg_days_1st_to_2nd,
       ROUND(AVG(date_diff) FILTER (WHERE rnk = 3), 1) AS avg_days_2nd_to_3rd,
       ROUND(AVG(date_diff) FILTER (WHERE rnk = 2), 1) >
       ROUND(AVG(date_diff) FILTER (WHERE rnk = 3), 1) AS is_speeding_up
FROM ordered
WHERE rnk IN (2, 3);



-- (b) Does the channel of a customer's first order predict whether they come back?

WITH ranking_orders AS (               -- helper: completed orders per paying customer
    SELECT customer_id, channel,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date, order_id) AS rnk
    FROM orders
    WHERE status = 'completed'
),
customer_summary AS (                  -- one row per paying customer: first channel + order count
    SELECT customer_id,
           MAX(channel) FILTER (WHERE rnk = 1) AS first_channel,
           COUNT(*) AS completed_orders
    FROM ranking_orders
    GROUP BY customer_id
)
SELECT first_channel,
       COUNT(*) FILTER (WHERE completed_orders >= 2) AS repeat_customers, -- 2+ completed orders
       COUNT(*) AS paying_customers, -- 1+ completed orders
       ROUND(100.0 * COUNT(*) FILTER (WHERE completed_orders >= 2) / NULLIF(COUNT(*), 0), 1) AS repeat_rate_pct
FROM customer_summary
GROUP BY first_channel
ORDER BY repeat_rate_pct DESC;


/* RESULT (a): one row
   avg days 1st → 2nd: 83.3 (40 customers)   ·   avg days 2nd → 3rd: 55.3 (34 customers)

   RESULT (b): one row per first-order channel
   first_channel  repeat / customers  repeat_rate_pct
   web                 23 / 29             79.3
   app                  9 / 13             69.2
   store                8 / 12             66.7

   INSIGHTS
   - Customers who come back speed up: the gap shrinks from about 83 to about 55 days.
   - Customers whose first order was on the web are the most likely to return (79% vs 67% in store).

   CAVEAT
   - Channel groups are small (12–29 customers); the channel gap is a lead to test, not proof.
*/