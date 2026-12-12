-- 3. три самых дорогих места по ставке за час
select workspace_id, coworking_id, code, kind, hourly_rate
from workspace
order by hourly_rate desc, workspace_id
limit 3;
