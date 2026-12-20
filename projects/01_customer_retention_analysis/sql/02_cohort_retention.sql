-- Project 1 · Query 2: Quarterly cohort retention (Q+0 to Q+3)
-- Question: Of the customers who started in each quarter, how many come back in later quarters?
-- Approach: cohort = quarter of first completed order. Every completed order is tagged with
--           q_after (quarters since the cohort start). A full cohort × q_after grid is built,
--           so periods with no activity show 0, and periods that haven't fully ended
--           by the data end (2026-10-31) show NULL, not 0%.

WITH first_orders AS (
    SELECT customer_id, MIN(order_date) AS first_date
    FROM orders
    WHERE status = 'completed'
    GROUP BY customer_id
),
activity AS (
    SELECT f.customer_id,
           DATE_TRUNC('quarter', f.first_date)::date AS cohort,
           (EXTRACT(YEAR FROM o.order_date) * 4 + EXTRACT(QUARTER FROM o.order_date))
         - (EXTRACT(YEAR FROM f.first_date) * 4 + EXTRACT(QUARTER FROM f.first_date)) AS q_after
    FROM first_orders f
    JOIN orders o ON o.customer_id = f.customer_id AND o.status = 'completed'
),
cohort_sizes AS (
    SELECT cohort, COUNT(DISTINCT customer_id) AS cohort_size
    FROM activity
    WHERE q_after = 0
    GROUP BY cohort
),
grid AS (                                     -- every cohort × Q+0..Q+3, even with no activity
    SELECT cs.cohort, cs.cohort_size, q.q_after
    FROM cohort_sizes cs
    CROSS JOIN generate_series(0, 3) AS q(q_after)
),
counts AS (
    SELECT cohort, q_after, COUNT(DISTINCT customer_id) AS active
    FROM activity
    GROUP BY cohort, q_after
)
SELECT g.cohort,
       g.cohort_size,
       g.q_after,
       COALESCE(c.active, 0) AS active_customers,
       CASE                                    -- NULL if that quarter hasn't fully ended
           WHEN g.cohort + (g.q_after + 1) * INTERVAL '3 months' <= DATE '2026-11-01'
           THEN ROUND(100.0 * COALESCE(c.active, 0) / g.cohort_size, 0)
       END AS retention_pct
FROM grid g
LEFT JOIN counts c ON c.cohort = g.cohort AND c.q_after = g.q_after
ORDER BY g.cohort, g.q_after;


/* RESULT (28 rows: 7 quarterly cohorts × Q+0..Q+3; NULL = quarter not finished by 2026-10-31)

   cohort      size  Q+0  Q+1  Q+2  Q+3
   2025-Q1        4  100   25  100   25
   2025-Q2        6  100   67   83   67
   2025-Q3        7  100   71   43   57
   2025-Q4       11  100   18   45   45
   2026-Q1        6  100   50   83   --
   2026-Q2       16  100   50   --   --
   2026-Q3        4  100   --   --   --

   INSIGHTS
   - Next-quarter (Q+1) retention ranges from 18% (2025-Q4) to 71% (2025-Q3).
   - 2025-Q4 was the largest 2025 cohort (11 customers) but kept only 2 the next quarter:
     the holiday-season buyers mostly didn't return right away, though 45% came back in Q+2 and Q+3.
   - 2025-Q2 is the most consistently loyal cohort (67–83% active in every later quarter).

   CAVEAT
   - Cohorts are small (4–16 customers), so one customer moves a percentage by 6–25 points.
     Treat differences between cohorts as signals to investigate, not firm conclusions.
*/