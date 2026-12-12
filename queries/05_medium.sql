-- 5. предстоящие подтверждённые брони: когда, где, кто, название
select lower(b.period) as starts_at,
       upper(b.period) as ends_at,
       c.name          as coworking_name,
       w.code          as workspace_code,
       w.kind,
       m.last_name,
       m.first_name,
       b.title
from booking as b
join workspace as w using (workspace_id)
join coworking as c using (coworking_id)
join member as m    using (member_id)
where b.status = 'confirmed'
  and lower(b.period) >= timestamptz '2026-12-08 00:00+03'
order by starts_at, c.name, w.code;
