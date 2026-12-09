

-- DataLemur (Easy): Page With No Likes, Facebook
-- https://datalemur.com/questions/sql-page-with-no-likes
-- Date: 2026-12-07 · Time: 3 min · Passed: yes

--PATTERN:  Anti-join
-- GRAIN:    one row per page
-- FILTERS:  page_id that have zero likes
-- MEASURES: list of page_id that have zero likes

SELECT p.page_id
from pages p
where not exists (select pl.page_id 
from page_likes pl
where pl.page_id = p.page_id)
order by page_id;