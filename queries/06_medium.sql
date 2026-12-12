-- 6. сколько мест на каждой площадке, включая ещё не открытую
select c.name,
       c.city,
       count(w.workspace_id) as workspaces_count
from coworking as c
left join workspace as w using (coworking_id)
group by c.coworking_id, c.name, c.city
order by workspaces_count desc, c.name;
