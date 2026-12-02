-- Review B: reproductions of review findings. Each assertion states the SAFE
-- behaviour, so a failing assertion on feat/events-db means the finding
-- reproduces. Fake placeholder data only.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

select set_config('storage.allow_delete_query', 'true', true);

insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-0000000000a1', 'review-b-admin@example.com',  'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-0000000000b1', 'review-b-member@example.com', 'authenticated', 'authenticated');
insert into public."Users" (user_id, first_name, last_name, email, is_admin) values
  ('00000000-0000-0000-0000-0000000000a1', 'Jane', 'Doe', 'review-b-admin@example.com',  true),
  ('00000000-0000-0000-0000-0000000000b1', 'John', 'Doe', 'review-b-member@example.com', false);

delete from public.events;

insert into public.events (id, title, category, starts_at, ends_at, venue, summary, cover_path, publish_status) values
  ('b0000000-0000-0000-0000-000000000001', 'Published', 'talk', now() + interval '1 day', now() + interval '2 days',
   'Room 101', 'A talk', 'b0000000-0000-0000-0000-000000000001/cover.webp', 'published'),
  ('b0000000-0000-0000-0000-000000000002', 'Draft', 'talk', now() + interval '1 day', now() + interval '2 days',
   null, '', null, 'draft'),
  ('b0000000-0000-0000-0000-000000000003', 'Folder only', 'talk', now() + interval '1 day', now() + interval '2 days',
   null, '', null, 'draft');

insert into storage.objects (bucket_id, name) values
  ('event-media', 'b0000000-0000-0000-0000-000000000001/cover.webp'),
  ('event-media', 'b0000000-0000-0000-0000-000000000001/photo-1.webp'),
  ('event-media', 'b0000000-0000-0000-0000-000000000001/removed-photo.webp'),
  ('event-media', 'b0000000-0000-0000-0000-000000000003/orphan-me.webp');

insert into public.event_photos (event_id, path, alt_text, position) values
  ('b0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001/photo-1.webp', 'Photo', 0);

create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('role', 'authenticated', true),
         set_config('request.jwt.claims',
                    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
$$;
create function pg_temp.as_anon() returns void language sql as $$
  select set_config('role', 'anon', true),
         set_config('request.jwt.claims', '{"role":"anon"}', true);
$$;

-- R1 (Standards #1): a file no Event row points to stays public while the
-- Event is published (for example a Gallery photo whose row was deleted).
select pg_temp.as_anon();
select is((select count(*)::int from storage.objects
           where bucket_id = 'event-media' and name = 'b0000000-0000-0000-0000-000000000001/removed-photo.webp'), 0,
  'R1 a visitor cannot read a file in a published folder that no cover or Gallery row references');
select is((select count(*)::int from storage.objects
           where bucket_id = 'event-media' and name like 'b0000000-0000-0000-0000-000000000001/%'), 2,
  'R1 control: a visitor lists only the referenced cover and Gallery photo');
select is((select count(*)::int from storage.objects
           where bucket_id = 'event-media' and name = 'b0000000-0000-0000-0000-000000000001/cover.webp'), 1,
  'R1 control: the referenced cover stays readable');
reset role;

-- R2 (Standards #3): an Administrator can change events.id, which moves the
-- Event away from its storage folder and lets it be deleted with files left.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a1');
select throws_ok(
  $$ update public.events set id = 'b0000000-0000-0000-0000-0000000000ff'
     where id = 'b0000000-0000-0000-0000-000000000003' $$,
  null, null,
  'R2 an Administrator cannot change an Event id');
reset role;
-- consequence check, only meaningful when R2 reproduces
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a1');
select lives_ok(
  $$ delete from public.events where id = 'b0000000-0000-0000-0000-0000000000ff' $$,
  'R2 setup: delete the re-keyed Event (no-op when R2 is fixed)');
reset role;
select is((select count(*)::int from storage.objects o
           where o.bucket_id = 'event-media'
             and private.event_media_owner(o.name) is not null
             and not exists (select 1 from public.events e where e.id = private.event_media_owner(o.name))), 0,
  'R2 no event-media file is left without its Event');

-- R3 (Spec A1): a published Event can lack Venue, Cover Image and Description.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a1');
select throws_ok(
  $$ insert into public.events (title, category, starts_at, ends_at, publish_status)
     values ('Bare', 'talk', now() + interval '1 day', now() + interval '2 days', 'published') $$,
  '23514', null,
  'R3 an Event without venue, cover or description cannot be published');

-- R4 (Spec A3): the public-list rule is not in one place; an Administrator
-- reading event_listings gets drafts unless the page adds its own filter.
select is((select count(*)::int from public.event_listings where publish_status <> 'published'), 0,
  'R4 event_listings (the one listing source) returns only published Events, even to an Administrator');

-- R5 (Spec A2): cover_path can name a file that does not exist.
select throws_ok(
  $$ update public.events set cover_path = 'b0000000-0000-0000-0000-000000000001/missing.webp'
     where id = 'b0000000-0000-0000-0000-000000000001' $$,
  null, null,
  'R5 cover_path cannot name a file that is not in event-media');
reset role;

-- R6 (Standards #2): helpers used only inside RLS policies are executable by
-- service_role, which bypasses RLS.
select is(has_function_privilege('service_role', 'private.event_media_has_room(text, uuid)', 'execute'), false,
  'R6 service_role has no execute on event_media_has_room');
select is(has_function_privilege('service_role', 'private.event_media_has_event(text)', 'execute'), false,
  'R6 service_role has no execute on event_media_has_event');
select is(has_function_privilege('service_role', 'private.event_is_published(uuid)', 'execute'), false,
  'R6 service_role has no execute on event_is_published');

select * from finish();
rollback;
