-- Role-switched probes against the running local DB. Everything runs in one
-- transaction and rolls back. Fake placeholder data only.
\pset pager off
\pset format unaligned
\pset fieldsep ' | '
\pset tuples_only on
begin;
select set_config('storage.allow_delete_query', 'true', true);

-- try(): run a statement as the current role and report what happened.
create function pg_temp.try(p_sql text) returns text language plpgsql as $$
declare v text; n bigint;
begin
  if p_sql ~* '^\s*select' then
    execute p_sql into v;
    return 'ok: ' || coalesce(v, 'NULL');
  end if;
  execute p_sql;
  get diagnostics n = row_count;
  return 'ok: ' || n || ' row(s)';
exception when others then
  return 'ERR ' || sqlstate || ': ' || sqlerrm;
end $$;
grant execute on function pg_temp.try(text) to anon, authenticated;

create function pg_temp.as_anon() returns void language sql as $$
  select set_config('role', 'anon', true), set_config('request.jwt.claims', '{"role":"anon"}', true);
$$;
create function pg_temp.as_user(p uuid) returns void language sql as $$
  select set_config('role', 'authenticated', true),
         set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
$$;

-- fixtures
insert into auth.users (id, email, aud, role) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@example.com',   'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000000000b', 'member@example.com',  'authenticated', 'authenticated'),
  ('00000000-0000-0000-0000-00000000000c', 'officer@example.com', 'authenticated', 'authenticated');
insert into public."Users" (user_id, first_name, last_name, email, is_admin) values
  ('00000000-0000-0000-0000-00000000000a', 'Jane', 'Doe', 'admin@example.com',  true),
  ('00000000-0000-0000-0000-00000000000b', 'John', 'Doe', 'member@example.com', false);
delete from public.events;
insert into public.events (id, title, category, starts_at, ends_at, publish_status, is_featured) values
  ('e0000000-0000-0000-0000-000000000001', 'Published',   'talk',     now() + interval '1 day',  now() + interval '2 days',  'published',   false),
  ('e0000000-0000-0000-0000-000000000002', 'Draft',       'talk',     now() + interval '3 days', now() + interval '4 days',  'draft',       false),
  ('e0000000-0000-0000-0000-000000000003', 'Unpublished', 'workshop', now() + interval '3 days', now() + interval '4 days',  'unpublished', false),
  ('e0000000-0000-0000-0000-000000000004', 'Archived',    'social',   now() - interval '9 days', now() - interval '8 days',  'archived',    false);
insert into public.event_timeline_items (event_id, position, starts_at, title) values
  ('e0000000-0000-0000-0000-000000000001', 0, now() + interval '1 day', 'Pub item'),
  ('e0000000-0000-0000-0000-000000000002', 0, now() + interval '3 days', 'Draft item');
insert into storage.objects (bucket_id, name) values
  ('event-media', 'e0000000-0000-0000-0000-000000000001/cover.webp'),
  ('event-media', 'e0000000-0000-0000-0000-000000000002/cover.webp'),
  ('event-media', 'e0000000-0000-0000-0000-000000000003/cover.webp');
insert into public.event_photos (event_id, path, alt_text, position) values
  ('e0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001/p.webp', 'alt', 0),
  ('e0000000-0000-0000-0000-000000000002', 'e0000000-0000-0000-0000-000000000002/p.webp', 'alt', 0);

-- =========================== anon ===========================
select pg_temp.as_anon();
select 'A01 anon: events visible (expect 1 = published only)', pg_temp.try($$select count(*) from public.events$$);
select 'A02 anon: draft event by id (expect 0)', pg_temp.try($$select count(*) from public.events where id = 'e0000000-0000-0000-0000-000000000002'$$);
select 'A03 anon: event_listings non-published (expect 0)', pg_temp.try($$select count(*) from public.event_listings where publish_status <> 'published'$$);
select 'A04 anon: timeline of draft (expect 0)', pg_temp.try($$select count(*) from public.event_timeline_items where event_id = 'e0000000-0000-0000-0000-000000000002'$$);
select 'A05 anon: photos of draft (expect 0)', pg_temp.try($$select count(*) from public.event_photos where event_id = 'e0000000-0000-0000-0000-000000000002'$$);
select 'A06 anon: event-media objects visible (expect only e..01/cover.webp)', pg_temp.try($$select string_agg(name, ',' order by name) from storage.objects where bucket_id = 'event-media'$$);
select 'A07 anon: insert event (expect 42501)', pg_temp.try($$insert into public.events (title, category, starts_at, ends_at) values ('x','talk',now(),now()+interval '1 hour')$$);
select 'A08 anon: update event (expect 42501)', pg_temp.try($$update public.events set title = 'Hacked'$$);
select 'A09 anon: delete event (expect 42501)', pg_temp.try($$delete from public.events$$);
select 'A10 anon: insert timeline (expect 42501)', pg_temp.try($$insert into public.event_timeline_items (event_id, position, starts_at, title) values ('e0000000-0000-0000-0000-000000000001', 1, now(), 'x')$$);
select 'A11 anon: insert photo row (expect 42501)', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) values ('e0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001/z.webp', 'a', 1)$$);
select 'A12 anon: upload object (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-000000000001/anon.webp')$$);
select 'A13 anon: set_featured_event (expect 42501)', pg_temp.try($$select public.set_featured_event('e0000000-0000-0000-0000-000000000001')::text$$);
select 'A14 anon: read Users (expect 42501)', pg_temp.try($$select count(*) from public."Users"$$);
select 'A15 anon: insert Users is_admin (expect 42501)', pg_temp.try($$insert into public."Users" (user_id, first_name, last_name, email, is_admin) values ('00000000-0000-0000-0000-00000000000c','x','y','z@example.com',true)$$);
select 'A16 anon: delete storage object (expect 0 rows)', pg_temp.try($$delete from storage.objects where bucket_id = 'event-media'$$);
select 'A17 anon: is_admin() (expect false)', pg_temp.try($$select private.is_admin()::text$$);
reset role;

-- ====================== member (not admin) ======================
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select 'M01 member: events visible (expect 1)', pg_temp.try($$select count(*) from public.events$$);
select 'M02 member: listings non-published (expect 0)', pg_temp.try($$select count(*) from public.event_listings where publish_status <> 'published'$$);
select 'M03 member: timeline of draft (expect 0)', pg_temp.try($$select count(*) from public.event_timeline_items where event_id = 'e0000000-0000-0000-0000-000000000002'$$);
select 'M04 member: photos of draft (expect 0)', pg_temp.try($$select count(*) from public.event_photos where event_id = 'e0000000-0000-0000-0000-000000000002'$$);
select 'M05 member: event-media objects visible (expect e..01 only)', pg_temp.try($$select string_agg(name, ',' order by name) from storage.objects where bucket_id = 'event-media'$$);
select 'M06 member: insert event (expect 42501)', pg_temp.try($$insert into public.events (title, category, starts_at, ends_at) values ('x','talk',now(),now()+interval '1 hour')$$);
select 'M07 member: update published event title (expect 0 rows)', pg_temp.try($$update public.events set title = 'Hacked' where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'M08 member: publish draft (expect 0 rows)', pg_temp.try($$update public.events set publish_status = 'published' where id = 'e0000000-0000-0000-0000-000000000002'$$);
select 'M09 member: delete event (expect 0 rows)', pg_temp.try($$delete from public.events$$);
select 'M10 member: insert timeline (expect 42501)', pg_temp.try($$insert into public.event_timeline_items (event_id, position, starts_at, title) values ('e0000000-0000-0000-0000-000000000001', 1, now(), 'x')$$);
select 'M11 member: update timeline (expect 0 rows)', pg_temp.try($$update public.event_timeline_items set title = 'Hacked'$$);
select 'M12 member: delete timeline (expect 0 rows)', pg_temp.try($$delete from public.event_timeline_items$$);
select 'M13 member: insert photo row (expect 42501)', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) values ('e0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001/z.webp', 'a', 1)$$);
select 'M14 member: update photo (expect 0 rows)', pg_temp.try($$update public.event_photos set caption = 'Hacked'$$);
select 'M15 member: delete photo (expect 0 rows)', pg_temp.try($$delete from public.event_photos$$);
select 'M16 member: upload to published event folder (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-000000000001/m.webp')$$);
select 'M17 member: rename object (expect 0 rows)', pg_temp.try($$update storage.objects set name = 'e0000000-0000-0000-0000-000000000001/r.webp' where name = 'e0000000-0000-0000-0000-000000000001/cover.webp'$$);
select 'M18 member: delete object (expect 0 rows)', pg_temp.try($$delete from storage.objects where bucket_id = 'event-media'$$);
select 'M19 member: set_featured_event (expect 42501)', pg_temp.try($$select public.set_featured_event('e0000000-0000-0000-0000-000000000001')::text$$);
select 'M20 member: clear featured via null (expect 42501)', pg_temp.try($$select public.set_featured_event(null)::text$$);
select 'M21 member: set own is_admin (expect 42501)', pg_temp.try($$update public."Users" set is_admin = true where user_id = '00000000-0000-0000-0000-00000000000b'$$);
select 'M22 member: read other Users rows (expect 1 = own)', pg_temp.try($$select count(*) from public."Users"$$);
select 'M23 member: edit admin row (expect 0 rows)', pg_temp.try($$update public."Users" set first_name = 'Hacked' where user_id = '00000000-0000-0000-0000-00000000000a'$$);
select 'M24 member: move own row to admin user_id (expect 42501 or 23505)', pg_temp.try($$update public."Users" set user_id = '00000000-0000-0000-0000-00000000000a' where user_id = '00000000-0000-0000-0000-00000000000b'$$);
select 'M25 member: delete own Users row (expect 42501)', pg_temp.try($$delete from public."Users" where user_id = '00000000-0000-0000-0000-00000000000b'$$);
select 'M26 member: edit own created_at (no rule either way)', pg_temp.try($$update public."Users" set created_at = '2000-01-01' where user_id = '00000000-0000-0000-0000-00000000000b'$$);
select 'M27 member: draft-existence oracle via event_media_has_event (expect false)', pg_temp.try($$select private.event_media_has_event('e0000000-0000-0000-0000-000000000002/x.webp')::text$$);
select 'M28 member: draft-existence oracle via photo insert, draft id', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) values ('e0000000-0000-0000-0000-000000000002', 'e0000000-0000-0000-0000-000000000002/o.webp', 'a', 1)$$);
select 'M29 member: same insert, nonexistent id (must match M28)', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) values ('e0000000-0000-0000-0000-0000000000ff', 'e0000000-0000-0000-0000-0000000000ff/o.webp', 'a', 1)$$);
reset role;

-- spoofed JWT role claim while the real DB role is authenticated
select set_config('role', 'authenticated', true),
       set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000b","role":"service_role"}', true);
select 'M30 member with role=service_role claim: set own is_admin (expect 42501)', pg_temp.try($$update public."Users" set is_admin = true where user_id = '00000000-0000-0000-0000-00000000000b'$$);
reset role;

-- user c has an auth account but no Users row yet (the sign-up insert)
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select 'M31 new user: sign up as Administrator (expect 42501)', pg_temp.try($$insert into public."Users" (user_id, first_name, last_name, email, is_admin) values ('00000000-0000-0000-0000-00000000000c','Jim','Doe','officer@example.com',true)$$);
select 'M32 new user: create row for someone else (expect 42501)', pg_temp.try($$insert into public."Users" (user_id, first_name, last_name, email) values ('00000000-0000-0000-0000-0000000000dd','Jim','Doe','x@example.com')$$);
reset role;

-- First-Administrator: member b copies the incoming officer's email onto their own Users row,
-- then the project owner runs the README snippet for officer@example.com.
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select 'F01 member: copy officer email onto own Users row (README says allowed)', pg_temp.try($$update public."Users" set email = 'officer@example.com' where user_id = '00000000-0000-0000-0000-00000000000b'$$);
reset role;
insert into public."Users" (user_id, first_name, last_name, email) values ('00000000-0000-0000-0000-00000000000c','Jim','Doe','officer@example.com');
update public."Users" set is_admin = false where user_id = '00000000-0000-0000-0000-00000000000a';  -- no Administrators yet
select 'F02 owner runs README snippet', pg_temp.try($$update public."Users" set is_admin = true where user_id = (select id from auth.users where email = 'officer@example.com')$$);
select 'F03 who is Administrator now (expect only ...0c)', pg_temp.try($$select string_agg(user_id::text, ',') from public."Users" where is_admin$$);
select 'F04 naive snippet on Users.email would have matched (rows)', pg_temp.try($$select count(*) from public."Users" where email = 'officer@example.com'$$);
update public."Users" set is_admin = true where user_id = '00000000-0000-0000-0000-00000000000a';

-- =========================== admin ===========================
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select 'D01 admin: events visible (expect 4)', pg_temp.try($$select count(*) from public.events$$);
select 'D02 admin: feature a draft (expect 23514)', pg_temp.try($$select public.set_featured_event('e0000000-0000-0000-0000-000000000002')::text$$);
select 'D03 admin: feature published (ok)', pg_temp.try($$select public.set_featured_event('e0000000-0000-0000-0000-000000000001')::text$$);
update public.events set publish_status = 'unpublished' where id = 'e0000000-0000-0000-0000-000000000001';
select 'D04b featured after unpublish (expect false)', pg_temp.try($$select is_featured::text from public.events where id = 'e0000000-0000-0000-0000-000000000001'$$);
update public.events set publish_status = 'published' where id = 'e0000000-0000-0000-0000-000000000001';
select 'D05 admin: registration_url javascript: (expect 23514)', pg_temp.try($$update public.events set registration_url = 'javascript:alert(1)' where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D06 admin: registration_url http (expect 23514)', pg_temp.try($$update public.events set registration_url = 'http://example.com' where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D07 admin: ends_at = starts_at (expect 23514)', pg_temp.try($$update public.events set ends_at = starts_at where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D08 admin: ends_at null (expect 23502)', pg_temp.try($$update public.events set ends_at = null where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D09 admin: open registration without url (expect 23514)', pg_temp.try($$update public.events set registration_status = 'open', registration_url = null where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D10 admin: cover_path in another event folder (expect 23514)', pg_temp.try($$update public.events set cover_path = 'e0000000-0000-0000-0000-000000000002/cover.webp' where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D11 admin: photo path in another event folder (expect 23514)', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) values ('e0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000002/q.webp', 'a', 1)$$);
select 'D12 admin: traversal path (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-000000000001/../e0000000-0000-0000-0000-000000000002/t.webp')$$);
select 'D13 admin: upload to folder with no Event (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-0000000000ff/x.webp')$$);
select 'D14 admin: delete Event with media (expect 23503)', pg_temp.try($$delete from public.events where id = 'e0000000-0000-0000-0000-000000000003'$$);
select 'D15 admin: timeline item outside the Event window (no rule; allowed?)', pg_temp.try($$insert into public.event_timeline_items (event_id, position, starts_at, title) values ('e0000000-0000-0000-0000-000000000001', 5, now() - interval '1 year', 'Before the event')$$);
select 'D16 admin: registration_closes_at after ends_at (no rule; allowed?)', pg_temp.try($$update public.events set registration_closes_at = ends_at + interval '1 year' where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D17 admin: blank-only title (expect 23514)', pg_temp.try($$update public.events set title = '   ' where id = 'e0000000-0000-0000-0000-000000000001'$$);
select 'D18 admin: duplicate timeline position (no rule; allowed?)', pg_temp.try($$insert into public.event_timeline_items (event_id, position, starts_at, title) values ('e0000000-0000-0000-0000-000000000001', 0, now() + interval '1 day', 'Same position')$$);

-- cap: e..01 holds cover.webp + p.webp? (p.webp is a row only). Fill the folder with objects.
select 'D19 admin: objects in e..01 before fill', pg_temp.try($$select count(*) from storage.objects where name like 'e0000000-0000-0000-0000-000000000001/%'$$);
select 'D20 admin: upload 20 more (expect 20 rows, folder = 21)', pg_temp.try($$insert into storage.objects (bucket_id, name) select 'event-media', 'e0000000-0000-0000-0000-000000000001/f' || g || '.webp' from generate_series(1, 20) g$$);
select 'D21 admin: 22nd file (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-000000000001/f21.webp')$$);
select 'D22 admin: 22nd file, upper-case folder (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'E0000000-0000-0000-0000-000000000001/f21.webp')$$);
select 'D23 admin: 22nd file, nested folder (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-000000000001/sub/f21.webp')$$);
select 'D24 admin: 22nd file, other bucket-less trick: double slash (expect 42501)', pg_temp.try($$insert into storage.objects (bucket_id, name) values ('event-media', 'e0000000-0000-0000-0000-000000000001//f21.webp')$$);
select 'D25 admin: objects in e..01 after (expect 21)', pg_temp.try($$select count(*) from storage.objects where private.event_media_owner(name) = 'e0000000-0000-0000-0000-000000000001'$$);
reset role;

-- upper-case folder for a draft: does anon see it?
insert into storage.objects (bucket_id, name) values ('event-media', 'E0000000-0000-0000-0000-000000000002/upper.webp');
select pg_temp.as_anon();
select 'A18 anon: upper-case-folder draft object visible (expect none of e..02)', pg_temp.try($$select string_agg(name, ',' order by name) from storage.objects where bucket_id = 'event-media' and name ilike '%000000000002/%'$$);
reset role;

-- photo cap through the table (21 rows)
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select 'D26 admin: 19 more photo rows on e..01 (expect 19; total 20)', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) select 'e0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001/f' || g || '.webp', 'a', g from generate_series(1, 19) g$$);
select 'D27 admin: 21st photo row (expect 23514)', pg_temp.try($$insert into public.event_photos (event_id, path, alt_text, position) values ('e0000000-0000-0000-0000-000000000001', 'e0000000-0000-0000-0000-000000000001/f20.webp', 'a', 20)$$);
select 'D28 admin: move a photo row to another event at cap? (event_id update; expect path check 23514)', pg_temp.try($$update public.event_photos set event_id = 'e0000000-0000-0000-0000-000000000003' where path = 'e0000000-0000-0000-0000-000000000001/f1.webp'$$);
reset role;

rollback;
