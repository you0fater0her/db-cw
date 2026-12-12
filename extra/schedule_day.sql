-- расписание одного дня: строка = место, столбец = 30 минут с 08:00 до 20:00
--   #  состоялась (done)
--   +  подтверждена (confirmed), ещё впереди
--   .  свободно  (отменённые брони не считаем, они время не занимают)
-- чтобы поменять день, поменяй дату в params. символы можно заменить на █ ▒ · если консоль в utf-8
-- смотреть лучше в psql или в любом окне с моноширинным шрифтом (в сетке pgAdmin буквы "плывут")

with params as (
    select (timestamp '2026-11-05 00:00' at time zone 'Europe/Moscow') as day_start
),
slots as (
    select s.n,
           p.day_start + interval '8 hours' + s.n * interval '30 minutes' as slot_start
    from params as p
    cross join generate_series(0, 23) as s(n)
),
grid as (
    select w.workspace_id,
           c.name as coworking_name,
           w.code,
           s.n,
           coalesce(max(case b.status when 'done' then 2 when 'confirmed' then 1 end), 0) as state
    from workspace as w
    join coworking as c using (coworking_id)
    cross join slots as s
    left join booking as b
           on b.workspace_id = w.workspace_id
          and b.status <> 'cancelled'
          and b.period && tstzrange(s.slot_start, s.slot_start + interval '30 minutes', '[)')
    where w.is_active
    group by w.workspace_id, c.name, w.code, s.n
),
lines as (
    -- шапка с часами: на каждый час 2 символа
    select 0 as ord,
           'время' as coworking_name,
           '' as code,
           (select string_agg(case when n % 2 = 0 then lpad((8 + n / 2)::text, 2, '0') else '' end, '' order by n)
            from slots) as schedule
    union all
    select 1,
           coworking_name,
           code,
           string_agg(case state when 2 then '#' when 1 then '+' else '.' end, '' order by n)
    from grid
    group by workspace_id, coworking_name, code
)
select coworking_name, code, schedule
from lines
order by ord, coworking_name, code;
