-- S4 fix: lock the Event row with FOR NO KEY UPDATE, which still serializes
-- photo inserts but no longer blocks foreign-key checks (FOR KEY SHARE).
create or replace function private.cap_event_photos()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  perform 1 from public.events where id = new.event_id for no key update;
  if (select count(*) from public.event_photos p
      where p.event_id = new.event_id and p.id <> new.id) >= 20 then
    raise exception 'An Event can have at most 20 Gallery photos'
      using errcode = '23514';
  end if;
  return new;
end;
$$;
