-- R4 shape B: keep event_listings for the admin panel; add a published-only
-- view for public pages, so the public filter lives in one place.
create view public.public_event_listings with (security_invoker = true) as
  select * from public.event_listings where publish_status = 'published';
revoke all on public.public_event_listings from anon, authenticated;
grant select on public.public_event_listings to anon, authenticated;
