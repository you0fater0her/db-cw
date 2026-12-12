-- -- 1. переговорные для встреч от 10 человек, сначала самые большие
-- select workspace_id, coworking_id, code, capacity, hourly_rate
-- from workspace
-- where kind = 'meeting_room'
--   and capacity >= 10
-- order by capacity desc, coworking_id, code;


-- -- 2. активные участники без компании, для рассылки
-- select member_id, first_name, last_name, email
-- from member
-- where company is null
--   and is_active
-- order by last_name, first_name;


-- -- 3. три самых дорогих места по ставке за час
-- select workspace_id, coworking_id, code, kind, hourly_rate
-- from workspace
-- order by hourly_rate desc, workspace_id
-- limit 3;


-- -- 4. сводка по типам мест: сколько, средняя ставка, макс вместимость
-- select kind,
--        count(*)                   as workspaces_count,
--        round(avg(hourly_rate), 2) as avg_hourly_rate,
--        max(capacity)              as max_capacity
-- from workspace
-- group by kind
-- order by kind;


-- -- 5. предстоящие подтверждённые брони: когда, где, кто, название
-- select lower(b.period) as starts_at,
--        upper(b.period) as ends_at,
--        c.name          as coworking_name,
--        w.code          as workspace_code,
--        w.kind,
--        m.last_name,
--        m.first_name,
--        b.title
-- from booking as b
-- join workspace as w using (workspace_id)
-- join coworking as c using (coworking_id)
-- join member as m    using (member_id)
-- where b.status = 'confirmed'
--   and lower(b.period) >= timestamptz '2026-12-08 00:00+03'
-- order by starts_at, c.name, w.code;


-- -- 6. сколько мест на каждой площадке, включая ещё не открытую
-- select c.name,
--        c.city,
--        count(w.workspace_id) as workspaces_count
-- from coworking as c
-- left join workspace as w using (coworking_id)
-- group by c.coworking_id, c.name, c.city
-- order by workspaces_count desc, c.name;


-- -- 7. места где 4 и больше видов удобств(amenity), и что именно там есть
-- select c.name                                    as coworking_name,
--        w.code,
--        count(*)                                  as amenity_types,
--        string_agg(a.name, ', ' order by a.name)  as amenity_list
-- from workspace as w
-- join coworking as c         using (coworking_id)
-- join workspace_amenity as wa using (workspace_id)
-- join amenity as a            using (amenity_id)
-- group by w.workspace_id, c.name, w.code
-- having count(*) >= 4
-- order by amenity_types desc, c.name, w.code;


-- -- 8. самое популярное место(несколько если ничья) по числу неотменённых броней
-- with cnt as (
--     select w.workspace_id,
--            c.name as coworking_name,
--            w.code,
--            count(b.booking_id) as bookings_count
--     from workspace as w
--     join coworking as c using (coworking_id)
--     join booking as b on b.workspace_id = w.workspace_id
--                      and b.status <> 'cancelled'
--     group by w.workspace_id, c.name, w.code
-- ),
-- ranked as (
--     select cnt.*, rank() over (order by bookings_count desc) as place
--     from cnt
-- )
-- select coworking_name, code, bookings_count
-- from ranked
-- where place = 1
-- order by coworking_name, code;


-- -- 9. рейтинг тарифов по часам в местах за ноябрь 2026(только состоявшиеся брони).
-- -- тариф учитываем если бронировали минимум 2 разных его участника.
-- -- плюс сколько вышло по ставкам мест
-- with nov as (
--     select m.plan_id,
--            b.member_id,
--            extract(epoch from (upper(b.period) - lower(b.period))) / 3600.0 as hours,
--            extract(epoch from (upper(b.period) - lower(b.period))) / 3600.0 * w.hourly_rate as cost
--     from booking as b
--     join member as m    using (member_id)
--     join workspace as w using (workspace_id)
--     where b.status = 'done'
--       and lower(b.period) >= timestamptz '2026-11-01 00:00+03'
--       and lower(b.period) <  timestamptz '2026-12-01 00:00+03'
-- ),
-- stats as (
--     select plan_id,
--            sum(hours)                  as total_hours,
--            sum(cost)                   as total_cost,
--            count(distinct member_id)   as active_members
--     from nov
--     group by plan_id
--     having count(distinct member_id) >= 2
-- )
-- select p.name,
--        round(s.total_hours, 2) as total_hours,
--        round(s.total_cost, 2)  as total_cost,
--        s.active_members,
--        rank() over (order by s.total_hours desc) as place
-- from stats as s
-- join plan as p using (plan_id)
-- order by place, p.name;


-- -- 10. последняя неотменённая бронь каждого участника и насколько заполнено место (в процентах).
-- -- участники без броней остаются в списке, у них будет null
-- -- (lateral = подзапрос который видит текущую строку слева, occupancy_pct = заполненность в %)
-- select m.last_name,
--        m.first_name,
--        lb.starts_at,
--        lb.coworking_name,
--        lb.workspace_code,
--        lb.occupancy_pct
-- from member as m
-- left join lateral (
--     select lower(b.period) as starts_at,
--            c.name          as coworking_name,
--            w.code          as workspace_code,
--            round(b.people_count * 100.0 / w.capacity, 0) as occupancy_pct
--     from booking as b
--     join workspace as w using (workspace_id)
--     join coworking as c using (coworking_id)
--     where b.member_id = m.member_id
--       and b.status <> 'cancelled'
--     order by lower(b.period) desc
--     limit 1
-- ) as lb on true
-- order by lb.starts_at desc nulls last, m.last_name;
