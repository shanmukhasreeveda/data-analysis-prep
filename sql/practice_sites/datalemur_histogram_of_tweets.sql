
-- DataLemur (Easy): Histogram of Tweets
-- https://datalemur.com/questions/sql-histogram-tweets
-- Date: 2026-12-10 · Time: 7 min · Passed: yes


-- PATTERN: PER-AGGREGATE
-- GRAIN:    one row per TWEET COUNT
-- FILTERS: tweets they posted in 2022
-- MEASURES: tweet count per user as the bucket  AND number of Twitter users who fall into that bucket

with tweet_count as(
  select count(tweet_id) as tweet_bucket, user_id
  from tweets
  where tweet_date >= '2022-01-01' and tweet_date < '2023-01-01'
  group by user_id
)
select tweet_bucket,
count(user_id) as users_num
from tweet_count
group by tweet_bucket
order by tweet_bucket;

