

-- DataLemur: Duplicate Job Listings
-- https://datalemur.com/questions/duplicate-job-listings
-- Date: 2026-12-15 · Time: 9 min (BOTH METHODS COMBINED)· Passed: yes


 -- METHOD :  1

-- ASKS:     1) find duplicate listings (same company + same title + same description)
--           2) count how many COMPANIES have at least one duplicate   ← the final answer is ONE number
-- POOL:     all rows in job_listings (no zeros needed; companies without duplicates simply aren't counted)
-- GRAIN:    step 1: one row per (company, title, description) group
--           step 2: one row (the count of distinct companies)
-- PATTERN:  2. Pre-aggregate, then calculate  (group to find duplicates → count companies)
-- FILTERS:  none in WHERE
-- MEASURES: step 1:  COUNT(*) of listings per group, keep groups with count > 1 (HAVING)
--           step 2: COUNT(DISTINCT company_id) over those groups


with duplicate_listings as (
select company_id,title,description
from job_listings
group by company_id,title,description
having count(*) >1
)
select count(distinct company_id) as duplicate_companies
from duplicate_listings;


-- METHOD : 2


-- ASKS:     1) find duplicate listings (same company + same title + same description)
--           2) count how many COMPANIES have at least one duplicate   ← the final answer is ONE number
-- POOL:     all rows in job_listings (no zeros needed; companies without duplicates simply aren't counted)
-- GRAIN:    step 1: one row per (company, title, description) group
--           step 2: one row (the count of distinct companies)
-- PATTERN:  2. RANKING WINDOW, then calculate  (group to find duplicates → count companies)
-- FILTERS:  none in WHERE
-- MEASURES: step 1: step 1: ROW_NUMBER() per (company_id, title, description) ordered by job_id ASC, keep rows where rnk > 1
--           step 2: COUNT(DISTINCT company_id) over those groups



with ranking_listings as(
 select company_id,title,description,
  row_number() over(PARTITION by company_id,title,description order by job_id) as rnk
from job_listings
 )
 select count(distinct company_id) as duplicate_companies
 from ranking_listings
 where rnk>1;



