-- R3 shape A: a published Event must have a venue, a cover and a description.
alter table public.events add constraint events_published_is_complete
  check (publish_status <> 'published'
         or (venue is not null and cover_path is not null and btrim(summary) <> ''))
  not valid;
