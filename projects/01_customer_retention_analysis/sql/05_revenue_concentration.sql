

-- Project 1 · Query 5: Revenue concentration
-- Questions: (a) How is revenue split across customer quartiles?
--            (b) What share of revenue comes from the top 10 customers?
-- Approach: (a) one row per paying customer with lifetime revenue and order count; NTILE(4)
--               splits them into quartiles; SUM(...) OVER () gives each quartile's share.
--           (b) customers ranked by revenue; the top 10's revenue ÷ total revenue.
-- Data: completed orders only; revenue = quantity × unit_price × (1 − discount).

-- (a) How is revenue split across customer quartiles?

WITH customer_revenue AS (                     -- one row per paying customer
    SELECT o.customer_id,
           SUM(oi.quantity * p.unit_price * (1 - oi.discount_pct)) AS revenue,
           COUNT(DISTINCT o.order_id) AS completed_orders
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    JOIN products p     ON p.product_id = oi.product_id
    WHERE o.status = 'completed'
    GROUP BY o.customer_id
),
quartiles AS (                                 -- 4 equal-sized groups, top spenders = 1
    SELECT *, NTILE(4) OVER (ORDER BY revenue DESC, customer_id) AS quartile
    FROM customer_revenue
)
SELECT quartile,
       COUNT(*)                                                   AS customers,
       ROUND(SUM(revenue), 2)                                     AS revenue,
       ROUND(100.0 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 1) AS revenue_share_pct,
       ROUND(AVG(completed_orders), 1)                            AS avg_orders
FROM quartiles
GROUP BY quartile
ORDER BY quartile;


-- (b) What share of revenue comes from the top 10 customers? (RANK keeps any tie at 10th place)

WITH customer_revenue AS (
    SELECT o.customer_id,
           SUM(oi.quantity * p.unit_price * (1 - oi.discount_pct)) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    JOIN products p     ON p.product_id = oi.product_id
    WHERE o.status = 'completed'
    GROUP BY o.customer_id
),
ranked AS (
    SELECT customer_id, revenue,
           RANK() OVER (ORDER BY revenue DESC) AS revenue_rank
    FROM customer_revenue
)
SELECT COUNT(*) FILTER (WHERE revenue_rank <= 10)                                 AS top_customers,
       ROUND(SUM(revenue) FILTER (WHERE revenue_rank <= 10), 2)                    AS top10_revenue,
       ROUND(SUM(revenue), 2)                                                      AS total_revenue,
       ROUND(100.0 * SUM(revenue) FILTER (WHERE revenue_rank <= 10) / SUM(revenue), 1) AS top10_share_pct
FROM ranked;

/* RESULT (a): one row per quartile (54 paying customers)
   quartile  customers  revenue_share_pct  avg_orders
   1 (top)       14           55.1              9.3
   2             14           27.7              5.3
   3             13           12.9              2.7
   4 (bottom)    13            4.4              1.2

   RESULT (b): top 10 customers = 42.6% of revenue

   INSIGHTS
   - The top quarter of customers brings in over half of revenue and orders almost 8× as often
     as the bottom quarter.
   - Losing a handful of top customers would hit revenue hard: retention efforts should start there.

   CAVEAT
   - NTILE splits by customer count, not by value; quartile edges can split near-equal customers.
*/