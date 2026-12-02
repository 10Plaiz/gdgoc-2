-- R2 shape A: column-level update grant that leaves out id and created_at.
revoke update on public.events from authenticated;
grant update (title, summary, body, category, starts_at, ends_at, venue, cover_path,
              registration_url, registration_status, registration_closes_at,
              publish_status, is_featured, updated_at)
  on public.events to authenticated;
