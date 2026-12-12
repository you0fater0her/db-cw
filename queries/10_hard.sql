-- 10. последняя неотменённая бронь каждого участника и насколько заполнено место (в процентах).
-- участники без броней остаются в списке, у них будет null
-- (lateral = подзапрос который видит текущую строку слева, occupancy_pct = заполненность в %)
select m.last_name,
       m.first_name,
       lb.starts_at,
       lb.coworking_name,
       lb.workspace_code,
       lb.occupancy_pct
from member as m
left join lateral (
    select lower(b.period) as starts_at,
           c.name          as coworking_name,
           w.code          as workspace_code,
           round(b.people_count * 100.0 / w.capacity, 0) as occupancy_pct
    from booking as b
    join workspace as w using (workspace_id)
    join coworking as c using (coworking_id)
    where b.member_id = m.member_id
      and b.status <> 'cancelled'
    order by lower(b.period) desc
    limit 1
) as lb on true
order by lb.starts_at desc nulls last, m.last_name;
