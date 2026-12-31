-- A player can report a specific chat message only once per room.
create unique index if not exists usermods_reports_one_reporter_per_message_uidx
  on public.usermods_reports (room_id, message_id, reporter_sub)
  where message_id is not null;
