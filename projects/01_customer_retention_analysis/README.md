# Customer Retention & Funnel Analysis (SQL)

**Question:** Where does a small online coffee retailer lose customers, how quickly do customers come back, and how much does revenue depend on its best customers?

**Tools:** PostgreSQL · DBeaver · Google Sheets (charts)

**Data:** A synthetic practice dataset for a fictional coffee retailer: 60 customers, 287 orders, 509 order lines and 13 products, with orders from January 2025 to October 2026.
The data is generated for practice; what this project demonstrates is the analysis method, not real business results.

| Table | Contents |
|---|---|
| `customers` | sign-up date, city, province |
| `orders` | order date, status (completed / cancelled / refunded), channel (web / app / store) |
| `order_items` | product, quantity, discount per order line |
| `products` | name, category, unit price |

---

## Key findings

### 1. About 1 in 4 paying customers never place a second order
54 of 60 sign-ups completed an order, but 14 of them (26%) never came back for a second one. 40 reached two or more completed orders, and 26 reached five or more.

![Funnel](images/funnel.png)

### 2. Retention varies widely between cohorts
Next-quarter retention ranged from 18% (customers who started in 2025-Q4) to 71% (2025-Q3). The 2025-Q4 cohort was the largest of 2025 (11 customers) but only 2 returned the following quarter, although 5 of the 11 were active again in each of the next two quarters.

![Cohort retention](images/cohort_retention.png)

### 3. Customers who return speed up
The average gap between a customer's 1st and 2nd completed orders is 83 days; between the 2nd and 3rd it falls to 55 days.

### 4. Revenue is concentrated in a small group
The top 25% of customers bring in 55% of revenue and order about 8× as often as the bottom 25%. The top 10 customers alone account for 43% of revenue.

### 5. Customers whose first order was on the web return most often
79% of customers whose first completed order was on the web placed another, compared with 69% for the app and 67% for the store.

### 6. Most recent sign-ups activate quickly
Since 2025-Q4, at least two-thirds of each quarter's sign-ups completed an order within 90 days (all 9 in 2026-Q2), up from 21–30% for mid-2025 sign-ups.

---

## Recommendations (to test)
- **Second-order campaign:** a quarter of paying customers never order again, and returning customers take 83 days on average to come back, so follow up with new customers well before that point.
- **Investigate the 2025-Q4 cohort:** find out why the holiday-season starters were slow to return.
- **Protect top customers:** a loyalty or VIP programme for the top quartile, since revenue depends heavily on them.
- **Look into the web experience:** check whether something in the web journey could be copied for app and store customers.

---

## Methods (SQL)
- Funnel built with `UNION ALL`, with step conversion via `LAG` and overall conversion via `FIRST_VALUE`
- Quarterly cohort retention: first-order cohorts, quarters-since-start, and a full cohort × quarter grid with `generate_series`
- Unfinished periods shown as NULL rather than 0%, so recent cohorts aren't unfairly penalised
- Activation within 90 days using `LEFT JOIN` from customers with an explicit activated flag
- Window functions: `ROW_NUMBER`, `RANK`, `LAG`, `FIRST_VALUE`, `NTILE`, `SUM() OVER`
- Conditional aggregation with `FILTER`

## Project structure
```
01_customer_retention_analysis/
├── README.md
├── bean_and_byte.sql             ← creates and loads the practice database
├── sql/
│   ├── 01_funnel.sql
│   ├── 02_cohort_retention.sql
│   ├── 03_activation.sql
│   ├── 04_repeat_behaviour.sql
│   └── 05_revenue_concentration.sql
├── results/                      ← CSV output of each query
└── images/                       ← charts
```

## How to run
1. Create a PostgreSQL database and load `bean_and_byte.sql`.
2. Run the files in `sql/` in order. Each file starts with the question it answers and ends with its result.

## Limitations
- The dataset is small and synthetic. Cohorts contain only 4–16 customers, so a single customer can move a percentage by 6–25 points.
- Differences between cohorts and channels are signals worth investigating, not proven effects.
- "Revenue" is the value of completed orders after discounts; costs and margins aren't included.