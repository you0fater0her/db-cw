-- Планы выполнения на НАСТОЯЩЕЙ базе (без генерации данных, ничего не создаёт и не удаляет).
-- Подходит для pgAdmin (Query Tool) и psql. Без команд psql (\echo, \i и т.п.).
--
-- Как пользоваться: выделяй один блок (от «-- ===== ... =====» до точки с запятой у EXPLAIN) и выполняй
-- выделенное (F5 в pgAdmin). Каждый блок самодостаточен: в начале сбрасывает настройки, в конце EXPLAIN.
-- pgAdmin показывает результат последней команды, поэтому EXPLAIN всегда стоит последним.
--
-- «ДО индекса»  : запрещаем планировщику индексы (enable_indexscan/enable_bitmapscan/enable_indexonlyscan = off),
--                 получается план, как будто индекса нет.
-- «ПОСЛЕ индекса»: запрещаем последовательное чтение (enable_seqscan = off), чтобы планировщик взял индекс.
--
-- ВАЖНО: в базе 20–50 строк, и без этих переключателей планировщик чаще выбирает Seq Scan, потому что на
-- маленькой таблице он дешевле. Поэтому здесь видно, что индекс ПОДХОДИТ запросу и как выглядит план с ним,
-- а разницу во времени на таких объёмах не измерить. Измерение скорости: bench/explain.sql (большие данные).

analyze;   -- обновить статистику (безопасно)

-- ===== Запрос 1. ДО индекса =====
reset all;
set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off;
explain (analyze, buffers)
select workspace_id, coworking_id, code, capacity, hourly_rate
from workspace
where kind = 'meeting_room'
  and capacity >= 10
order by capacity desc, coworking_id, code;

-- ===== Запрос 1. ПОСЛЕ индекса ix_workspace_meeting_capacity =====
reset all;
set enable_seqscan = off;
explain (analyze, buffers)
select workspace_id, coworking_id, code, capacity, hourly_rate
from workspace
where kind = 'meeting_room'
  and capacity >= 10
order by capacity desc, coworking_id, code;

-- ===== Запрос 2. ДО индекса =====
reset all;
set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off;
explain (analyze, buffers)
select member_id, first_name, last_name, email
from member
where company is null
  and is_active
order by last_name, first_name;

-- ===== Запрос 2. ПОСЛЕ индекса ix_member_no_company =====
reset all;
set enable_seqscan = off;
explain (analyze, buffers)
select member_id, first_name, last_name, email
from member
where company is null
  and is_active
order by last_name, first_name;

-- ===== Запрос 3. ДО индекса =====
reset all;
set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off;
explain (analyze, buffers)
select workspace_id, coworking_id, code, kind, hourly_rate
from workspace
order by hourly_rate desc, workspace_id
limit 3;

-- ===== Запрос 3. ПОСЛЕ индекса ix_workspace_hourly_rate =====
reset all;
set enable_seqscan = off;
explain (analyze, buffers)
select workspace_id, coworking_id, code, kind, hourly_rate
from workspace
order by hourly_rate desc, workspace_id
limit 3;

-- ===== Запрос 4. План (специального индекса нет, читаются все места) =====
reset all;
explain (analyze, buffers)
select kind,
       count(*)                   as workspaces_count,
       round(avg(hourly_rate), 2) as avg_hourly_rate,
       max(capacity)              as max_capacity
from workspace
group by kind
order by kind;

-- ===== Запрос 5. ДО индекса =====
reset all;
set enable_indexscan = off; set enable_bitmapscan = off; set enable_indexonlyscan = off;
explain (analyze, buffers)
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
join member as m using (member_id)
where b.status = 'confirmed'
  and lower(b.period) >= timestamptz '2026-12-08 00:00+03'
order by starts_at, c.name, w.code;

-- ===== Запрос 5. ПОСЛЕ индекса ix_booking_confirmed_start =====
reset all;
set enable_seqscan = off;
explain (analyze, buffers)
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
join member as m using (member_id)
where b.status = 'confirmed'
  and lower(b.period) >= timestamptz '2026-12-08 00:00+03'
order by starts_at, c.name, w.code;

-- ===== Запрос 6. План (существующие индексы) =====
reset all;
explain (analyze, buffers)
select c.name,
       c.city,
       count(w.workspace_id) as workspaces_count
from coworking as c
left join workspace as w using (coworking_id)
group by c.coworking_id, c.name, c.city
order by workspaces_count desc, c.name;

-- ===== Запрос 7. План (существующие индексы) =====
reset all;
explain (analyze, buffers)
select c.name as coworking_name,
       w.code,
       count(*) as amenity_types,
       string_agg(a.name, ', ' order by a.name) as amenity_list
from workspace as w
join coworking as c using (coworking_id)
join workspace_amenity as wa using (workspace_id)
join amenity as a using (amenity_id)
group by w.workspace_id, c.name, w.code
having count(*) >= 4
order by amenity_types desc, c.name, w.code;

reset all;
