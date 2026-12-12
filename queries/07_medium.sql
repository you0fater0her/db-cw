-- 7. места где 4 и больше видов удобств(amenity), и что именно там есть
select c.name                                    as coworking_name,
       w.code,
       count(*)                                  as amenity_types,
       string_agg(a.name, ', ' order by a.name)  as amenity_list
from workspace as w
join coworking as c         using (coworking_id)
join workspace_amenity as wa using (workspace_id)
join amenity as a            using (amenity_id)
group by w.workspace_id, c.name, w.code
having count(*) >= 4
order by amenity_types desc, c.name, w.code;
