-- 4. сводка по типам мест: сколько, средняя ставка, макс вместимость
select kind,
       count(*)                   as workspaces_count,
       round(avg(hourly_rate), 2) as avg_hourly_rate,
       max(capacity)              as max_capacity
from workspace
group by kind
order by kind;
