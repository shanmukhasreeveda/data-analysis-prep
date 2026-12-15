

-- DataLemur (Easy): Data Science Skills (LinkedIn)
-- https://datalemur.com/questions/matching-skills
-- Date: 2026-12-14 · Time: 3 min · Passed: yes

-- PATTERN: ALL OR NONE 
-- GRAIN:    one row per candidate
-- FILTERS:  skills (Python, Tableau, and PostgreSQL.)
-- MEASURES: list the candidates who possess all of the required skills.


select candidate_id
from candidates
where skill in ('Python', 'Tableau','PostgreSQL')
group by candidate_id
having count(distinct skill)=3
order by candidate_id asc ;