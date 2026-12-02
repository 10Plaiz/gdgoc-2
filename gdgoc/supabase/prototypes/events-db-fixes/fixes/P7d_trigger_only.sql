-- Cap race shape C: shape B, raising 42501 like the policy it backs up.
-- counts, so it also runs on the Storage API's own write.
create or replace function private.cap_event_media()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_event uuid := private.event_media_owner(new.name);
begin
  if new.bucket_id <> 'event-media' or v_event is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.bucket_id = new.bucket_id
     and private.event_media_owner(old.name) is not distinct from v_event then
    return new;  -- overwrite or rename inside the same folder
  end if;
  perform 1 from public.events where id = v_event for update;
  if (select count(*) from storage.objects o
      where o.bucket_id = 'event-media'
        and private.event_media_owner(o.name) = v_event
        and o.name <> new.name
        and o.id <> new.id) >= 21 then
    raise exception 'An Event folder holds at most 21 files' using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function private.cap_event_media() from public;
create trigger event_media_cap
  before insert or update of name, bucket_id on storage.objects
  for each row execute function private.cap_event_media();
-- Shape D: the trigger is the only cap; the policies drop their room check.
alter policy "Administrators upload event media" on storage.objects
  with check (bucket_id = 'event-media' and (select private.is_admin()) and private.event_media_has_event(name));
alter policy "Administrators replace event media" on storage.objects
  using (bucket_id = 'event-media' and (select private.is_admin()))
  with check (bucket_id = 'event-media' and (select private.is_admin()) and private.event_media_has_event(name));
drop function private.event_media_has_room(text, uuid);
