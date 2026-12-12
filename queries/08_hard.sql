-- 8. самое популярное место(несколько если ничья) по числу неотменённых броней
with cnt as (
    select w.workspace_id,
           c.name as coworking_name,
           w.code,
           count(b.booking_id) as bookings_count
    from workspace as w
    join coworking as c using (coworking_id)
    join booking as b on b.workspace_id = w.workspace_id
                     and b.status <> 'cancelled'
    group by w.workspace_id, c.name, w.code
),
ranked as (
    select cnt.*, rank() over (order by bookings_count desc) as place
    from cnt
)
select coworking_name, code, bookings_count
from ranked
where place = 1
order by coworking_name, code;
