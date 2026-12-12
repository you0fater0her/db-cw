\encoding UTF8
-- Планы выполнения на ТЕСТОВОЙ базе cw_test (данные из bench/seed_test.sql):
-- запросы 1, 2, 3, 5 (до и после создания индекса), запрос 4 (проверка покрывающего индекса),
-- запросы 6 и 7 (существующие индексы).
--
-- Запуск:  make explain      (или: psql -v ON_ERROR_STOP=1 -d cw_test -f bench/explain.sql)
-- Скрипт сам убирает индексы под запросы 1, 2, 3, 5, снимает план «до», создаёт индекс, снимает план «после».
-- В конце все индексы на месте, поэтому скрипт можно запускать повторно.
-- НЕ запускать на основной базе a.chesnokov (там мало данных, планы бесполезны).
-- Каждый блок подписан строкой «=====»: под такой заголовок делается скриншот.

\set ON_ERROR_STOP on
\pset pager off

drop index if exists ix_workspace_meeting_capacity, ix_member_no_company, ix_workspace_hourly_rate,
                     ix_booking_confirmed_start;
analyze;

\echo
\echo ############ Query 1 ############
\echo ===== Query 1. BEFORE index =====
explain (analyze, buffers)
select workspace_id, coworking_id, code, capacity, hourly_rate
from workspace
where kind = 'meeting_room'
  and capacity >= 10
order by capacity desc, coworking_id, code;

create index ix_workspace_meeting_capacity on workspace (capacity) where kind = 'meeting_room';
analyze workspace;

\echo ===== Query 1. AFTER index ix_workspace_meeting_capacity =====
explain (analyze, buffers)
select workspace_id, coworking_id, code, capacity, hourly_rate
from workspace
where kind = 'meeting_room'
  and capacity >= 10
order by capacity desc, coworking_id, code;

\echo
\echo ############ Query 2 ############
\echo ===== Query 2. BEFORE index =====
explain (analyze, buffers)
select member_id, first_name, last_name, email
from member
where company is null
  and is_active
order by last_name, first_name;

create index ix_member_no_company on member (last_name, first_name) where company is null and is_active;
analyze member;

\echo ===== Query 2. AFTER index ix_member_no_company =====
explain (analyze, buffers)
select member_id, first_name, last_name, email
from member
where company is null
  and is_active
order by last_name, first_name;

\echo
\echo ############ Query 3 ############
\echo ===== Query 3. BEFORE index =====
explain (analyze, buffers)
select workspace_id, coworking_id, code, kind, hourly_rate
from workspace
order by hourly_rate desc, workspace_id
limit 3;

create index ix_workspace_hourly_rate on workspace (hourly_rate desc, workspace_id);
analyze workspace;

\echo ===== Query 3. AFTER index ix_workspace_hourly_rate =====
explain (analyze, buffers)
select workspace_id, coworking_id, code, kind, hourly_rate
from workspace
order by hourly_rate desc, workspace_id
limit 3;

\echo
\echo ############ Query 4: covering index check ############
\echo ===== Query 4. WITHOUT index =====
explain (analyze, buffers)
select kind,
       count(*)                    as workspaces_count,
       round(avg(hourly_rate), 2)  as avg_hourly_rate,
       max(capacity)               as max_capacity
from workspace
group by kind
order by kind;

-- пробуем покрывающий индекс; vacuum нужен для карты видимости, без неё index only scan невозможен
create index ix_workspace_kind_covering on workspace (kind) include (hourly_rate, capacity);
vacuum analyze workspace;

\echo ===== Query 4. WITH trial index ix_workspace_kind_covering (not in schema) =====
explain (analyze, buffers)
select kind,
       count(*)                    as workspaces_count,
       round(avg(hourly_rate), 2)  as avg_hourly_rate,
       max(capacity)               as max_capacity
from workspace
group by kind
order by kind;

\echo

drop index ix_workspace_kind_covering;

\echo ############ Query 5 ############
\echo ===== Query 5. BEFORE index =====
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

create index ix_booking_confirmed_start on booking (lower(period)) where status = 'confirmed';
analyze booking;

\echo ===== Query 5. AFTER index ix_booking_confirmed_start =====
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

\echo
\echo ############ Queries 6 and 7: existing indexes ############
\echo ===== Query 6. Plan (existing index: uq_workspace_coworking_code) =====
explain (analyze, buffers)
select c.name,
       c.city,
       count(w.workspace_id) as workspaces_count
from coworking as c
left join workspace as w using (coworking_id)
group by c.coworking_id, c.name, c.city
order by workspaces_count desc, c.name;

\echo ===== Query 7. Plan (existing indexes: pk_workspace_amenity, ix_workspace_amenity_amenity_id) =====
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
