-- R4 shape A: event_listings returns only published Events, for every role.
create or replace view public.event_listings with (security_invoker = true) as
 select id, title, summary, body, category, starts_at, ends_at, venue, cover_path,
    registration_url, registration_status, registration_closes_at, publish_status,
    is_featured, created_at, updated_at,
    private.event_timing(e.*, now()) as timing,
    private.event_status_label(e.*, now()) as status_label,
    private.event_registration_open(e.*, now()) as registration_open,
    private.event_year(starts_at) as event_year
   from public.events e
  where e.publish_status = 'published';
