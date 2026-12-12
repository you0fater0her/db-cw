-- 1. переговорные для встреч от 10 человек, сначала самые большие
select workspace_id, coworking_id, code, capacity, hourly_rate
from workspace
where kind = 'meeting_room'
  and capacity >= 10
order by capacity desc, coworking_id, code;
