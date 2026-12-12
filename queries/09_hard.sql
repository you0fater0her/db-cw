-- 9. рейтинг тарифов по часам в местах за ноябрь 2026(только состоявшиеся брони).
-- тариф учитываем если бронировали минимум 2 разных его участника.
-- плюс сколько вышло по ставкам мест
with nov as (
    select m.plan_id,
           b.member_id,
           extract(epoch from (upper(b.period) - lower(b.period))) / 3600.0 as hours,
           extract(epoch from (upper(b.period) - lower(b.period))) / 3600.0 * w.hourly_rate as cost
    from booking as b
    join member as m    using (member_id)
    join workspace as w using (workspace_id)
    where b.status = 'done'
      and lower(b.period) >= timestamptz '2026-11-01 00:00+03'
      and lower(b.period) <  timestamptz '2026-12-01 00:00+03'
),
stats as (
    select plan_id,
           sum(hours)                  as total_hours,
           sum(cost)                   as total_cost,
           count(distinct member_id)   as active_members
    from nov
    group by plan_id
    having count(distinct member_id) >= 2
)
select p.name,
       round(s.total_hours, 2) as total_hours,
       round(s.total_cost, 2)  as total_cost,
       s.active_members,
       rank() over (order by s.total_hours desc) as place
from stats as s
join plan as p using (plan_id)
order by place, p.name;
