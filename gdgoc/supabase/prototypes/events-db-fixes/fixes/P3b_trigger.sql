-- R3 shape B: same rule as a trigger.
create or replace function private.require_complete_published_event()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if new.publish_status = 'published'
     and (new.venue is null or new.cover_path is null or btrim(new.summary) = '') then
    raise exception 'A published Event needs a venue, a cover image and a description'
      using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function private.require_complete_published_event() from public;
create trigger events_require_complete_when_published
  before insert or update on public.events
  for each row execute function private.require_complete_published_event();
