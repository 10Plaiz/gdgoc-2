-- R2 shape B: a trigger refuses any change to events.id.
create or replace function private.refuse_event_id_change()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  raise exception 'An Event id never changes' using errcode = '42501';
end;
$$;
revoke all on function private.refuse_event_id_change() from public;
create trigger events_refuse_id_change
  before update of id on public.events
  for each row when (new.id is distinct from old.id)
  execute function private.refuse_event_id_change();
