-- расписание одного места по дням: строка = день, столбец = 30 минут с 08:00 до 20:00
--   #  состоялась,  +  подтверждена,  .  свободно
-- место и даты меняются в params

with params as (
    select 'Хаб Невский'::text as coworking_name,
           'MR-01'::text       as code,
           date '2026-11-16'   as d_from,
           date '2026-12-12'   as d_to
),
ws as (
    select w.workspace_id
    from workspace as w
    join coworking as c using (coworking_id)
    join params as p on p.coworking_name = c.name and p.code = w.code
),
days as (
    select g::date as day
    from params as p
    cross join generate_series(p.d_from, p.d_to, interval '1 day') as g
),
slots as (
    select n from generate_series(0, 23) as n
),
grid as (
    select d.day, s.n,
           coalesce(max(case b.status when 'done' then 2 when 'confirmed' then 1 end), 0) as state
    from days as d
    cross join slots as s
    cross join ws
    left join booking as b
           on b.workspace_id = ws.workspace_id
          and b.status <> 'cancelled'
          and b.period && tstzrange(
                (d.day::timestamp at time zone 'Europe/Moscow') + interval '8 hours' + s.n * interval '30 minutes',
                (d.day::timestamp at time zone 'Europe/Moscow') + interval '8 hours' + (s.n + 1) * interval '30 minutes',
                '[)')
    group by d.day, s.n
),
lines as (
    select date '0001-01-01' as day,
           'день' as label,
           (select string_agg(case when n % 2 = 0 then lpad((8 + n / 2)::text, 2, '0') else '' end, '' order by n)
            from slots) as schedule
    union all
    select day,
           to_char(day, 'DD.MM') || ' ' || (array['вс','пн','вт','ср','чт','пт','сб'])[extract(dow from day)::int + 1],
           string_agg(case state when 2 then '#' when 1 then '+' else '.' end, '' order by n)
    from grid
    group by day
)
select label, schedule
from lines
order by day;
