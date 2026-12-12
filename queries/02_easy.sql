-- 2. активные участники без компании, для рассылки
select member_id, first_name, last_name, email
from member
where company is null
  and is_active
order by last_name, first_name;
