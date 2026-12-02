-- Cap race shape A: has_room takes a per-folder advisory lock before counting.
create or replace function private.event_media_has_room(p_name text, p_id uuid)
returns boolean language plpgsql volatile set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('event-media/' || coalesce(private.event_media_owner(p_name)::text, '')));
  return (select count(*) < 21
          from storage.objects o
          where o.bucket_id = 'event-media'
            and private.event_media_owner(o.name) = private.event_media_owner(p_name)
            and o.name <> p_name
            and o.id is distinct from p_id);
end;
$$;
