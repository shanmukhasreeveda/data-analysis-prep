
-- DataLemur: User's Third Transaction
-- https://datalemur.com/questions/sql-third-transaction
-- Date: 2026-12-18 · TIME: 4 MINS 8 SEC· Passed: yes


-- ASKS:    obtain the third transaction of every user.
-- POOL:     users with at least 3 transactions
-- GRAIN:   one row per user who has a 3rd transaction
-- PATTERN:  Ranking window
-- FILTERS:  there's no WHERE on the base table. The rnk = 3 condition is applied after the ranking.
-- MEASURES: list of user id, spend and transaction date for third transaction made by every user.


WITH user_transactions AS(
  select user_id, spend,transaction_date,
  ROW_NUMBER() OVER(PARTITION BY user_id ORDER BY transaction_date,spend) AS rnk
  FROM transactions
)
SELECT user_id, spend,transaction_date
FROM user_transactions
WHERE rnk = 3; 

