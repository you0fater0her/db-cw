\encoding UTF8
-- Тестовый сид: большой объём сгенерированных данных для проверки индексов и планов.
-- Заполняет ПУСТУЮ базу со схемой db/schema.sql. С основным db/seed.sql не смешивать: брони пересеклись бы.
-- Загрузка: make test (создаёт отдельную базу cw_test, основная a.chesnokov не затрагивается).
-- Объём (можно менять числа в generate_series): 50 площадок, 100 000 участников, 100 000 мест, 300 000 броней.
-- Данные вымышленные, детерминированные: повторная загрузка даёт те же строки.

insert into coworking (name, city, address, opened_on)
select 'Hub ' || i, 'City ' || (i % 10), 'Street ' || i, date '2020-01-01' + i
from generate_series(1, 50) as i;

insert into plan (name, monthly_price, included_hours, can_book_meeting_rooms)
select 'Plan ' || i, i * 1000, case when i % 3 = 0 then null else i * 10 end, i % 2 = 0
from generate_series(1, 9) as i;

-- 100 000 участников, около 3 % без компании, около 5 % неактивных
insert into member (plan_id, first_name, last_name, email, company, joined_on, is_active)
select i % 9 + 1, 'Name' || i, substr(md5(i::text), 1, 8), 'user' || i || '@example.com',
       case when i % 33 = 0 then null else 'Company ' || (i % 5000) end,
       date '2020-01-01' + (i % 1500), i % 20 <> 0
from generate_series(1, 100000) as i;

-- 100 000 мест: 2 % переговорных (из них 5 % на 10 и более человек), 8 % кабинетов, 10 % закреплённых столов
insert into workspace (coworking_id, code, kind, floor, capacity, hourly_rate, is_active)
select i % 50 + 1, 'W-' || i, k.kind, i % 6,
       case k.kind
            when 'meeting_room'   then case when (i / 100) % 20 = 0 then 10 + i % 11 else 2 + i % 8 end
            when 'private_office' then 2 + i % 10
            else 1
       end,
       50 + (i % 400) * 10, true
from generate_series(1, 100000) as i
cross join lateral (
    select case when i % 100 < 2  then 'meeting_room'
                when i % 100 < 10 then 'private_office'
                when i % 100 < 20 then 'dedicated_desk'
                else 'hot_desk' end as kind
) as k;

insert into amenity (name, extra_price)
select 'Amenity ' || i, case when i = 5 then 800 else 0 end from generate_series(1, 9) as i;

-- у каждого места 3 вида оснащения, у каждого седьмого — 4
insert into workspace_amenity (workspace_id, amenity_id, quantity)
select w, a, 1
from generate_series(1, 100000) as w
cross join lateral (
    select (w + d) % 9 + 1 as a
    from unnest(case when w % 7 = 0 then array[0, 3, 5, 7] else array[0, 3, 5] end) as d
) as x;

-- 300 000 броней за три года: по 3 на место в разные дни (пересечений нет); с 11.12.2026 брони подтверждённые (около 2 %)
insert into booking (workspace_id, member_id, period, status, people_count, created_at)
select w, i % 100000 + 1, tstzrange(s, s + (1 + i % 4) * interval '1 hour', '[)'),
       case when s >= timestamptz '2026-12-11 00:00+03' then 'confirmed'
            when i % 20 = 0 then 'cancelled' else 'done' end,
       1, s - interval '3 days'
from (
    select i, i % 100000 + 1 as w,
           timestamptz '2024-01-01 09:00+03' + (((i % 100000 + 1) * 7 + (i / 100000) * 73) % 1095) * interval '1 day' as s
    from generate_series(0, 299999) as i
) as t;

vacuum analyze;
