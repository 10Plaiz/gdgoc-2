-- R1 shape A: storage select policy requires the file to be referenced by a
-- published Event's cover_path or by a Gallery row of a published Event.
create index if not exists events_cover_path on public.events (cover_path) where cover_path is not null;
drop policy "Anyone reads media of published Events; Administrators read all" on storage.objects;
create policy "Anyone reads referenced media of published Events"
  on storage.objects for select
  to anon, authenticated
  using (
    bucket_id = 'event-media'
    and (
      (select private.is_admin())
      or (
        private.event_is_published(private.event_media_owner(name))
        and (
          exists (select 1 from public.events e where e.cover_path = name)
          or exists (select 1 from public.event_photos p where p.path = name)
        )
      )
    )
  );
