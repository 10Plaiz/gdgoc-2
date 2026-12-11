-- Shared notifications inbox: table privileges, RLS, read-status RPCs, and
-- non-empty field constraints.

begin;
create extension if not exists pgtap with schema extensions;

select plan(26);

insert into auth.users (id, email, aud, role, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', 'member@example.com', 'authenticated', 'authenticated',
   '{"first_name": "John", "last_name": "Doe", "gdg_id": "26001", "campus": "makati"}'),
  ('00000000-0000-0000-0000-0000000000b2', 'other@example.com',  'authenticated', 'authenticated',
   '{"first_name": "Jim", "last_name": "Doe", "gdg_id": "26002", "campus": "intramuros"}');

insert into public.notifications (id, recipient_id, category, title, body) values
  ('00000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-0000000000b1',
   'system', 'Welcome', 'Welcome to GDGoC Mapua.'),
  ('00000000-0000-0000-0000-000000000102', '00000000-0000-0000-0000-0000000000b1',
   'event', 'New Event', 'Registration is now open.'),
  ('00000000-0000-0000-0000-000000000103', '00000000-0000-0000-0000-0000000000b2',
   'announcement', 'Other Notice', 'For another member.');

create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('role', 'authenticated', true),
         set_config('request.jwt.claims',
                    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
$$;

-- ---------------------------------------------------------------------------
-- Table privileges
-- ---------------------------------------------------------------------------
select ok(not has_table_privilege('anon', 'public.notifications', 'select'),
          'anon has no select privilege on notifications');
select ok(not has_table_privilege('anon', 'public.notifications', 'insert'),
          'anon has no insert privilege on notifications');
select ok(not has_table_privilege('anon', 'public.notifications', 'update'),
          'anon has no update privilege on notifications');
select ok(not has_table_privilege('anon', 'public.notifications', 'delete'),
          'anon has no delete privilege on notifications');
select ok(not has_table_privilege('authenticated', 'public.notifications', 'insert'),
          'authenticated has no insert privilege on notifications');
select ok(not has_table_privilege('authenticated', 'public.notifications', 'delete'),
          'authenticated has no delete privilege on notifications');
select ok(not has_function_privilege('anon', 'public.mark_notification_read(uuid)', 'execute'),
          'anon cannot execute mark_notification_read');
select ok(not has_function_privilege('anon', 'public.mark_all_notifications_read()', 'execute'),
          'anon cannot execute mark_all_notifications_read');

-- ---------------------------------------------------------------------------
-- RLS and column-level update restrictions
-- ---------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b1');

select is((select count(*)::int from public.notifications), 2,
          'a Member reads only their own notifications');

select throws_ok(
  $$ update public.notifications set title = 'Tampered' where id = '00000000-0000-0000-0000-000000000101' $$,
  '42501', null, 'a Member cannot update notification title');

select throws_ok(
  $$ update public.notifications set body = 'Tampered' where id = '00000000-0000-0000-0000-000000000101' $$,
  '42501', null, 'a Member cannot update notification body');

select throws_ok(
  $$ update public.notifications set category = 'tampered' where id = '00000000-0000-0000-0000-000000000101' $$,
  '42501', null, 'a Member cannot update notification category');

select throws_ok(
  $$ update public.notifications set recipient_id = '00000000-0000-0000-0000-0000000000b2' where id = '00000000-0000-0000-0000-000000000101' $$,
  '42501', null, 'a Member cannot update notification recipient_id');

-- Direct read_at updates respect RLS: own row updates, another Member's row does not.
select lives_ok(
  $$ update public.notifications set read_at = now() where id = '00000000-0000-0000-0000-000000000101' $$,
  'a Member can update read_at on their own notification directly');
update public.notifications set read_at = now() where id = '00000000-0000-0000-0000-000000000103';
reset role;
select is((select read_at from public.notifications where id = '00000000-0000-0000-0000-000000000103'),
          null,
          'a Member cannot directly update read_at on another Member''s notification');
-- Reset own notification to unread before testing mark_notification_read.
update public.notifications set read_at = null where id = '00000000-0000-0000-0000-000000000101';
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b1');

-- ---------------------------------------------------------------------------
-- mark_notification_read
-- ---------------------------------------------------------------------------
select is(public.mark_notification_read('00000000-0000-0000-0000-000000000101'), true,
          'mark_notification_read returns true for the caller''s notification');

select ok((select read_at is not null from public.notifications where id = '00000000-0000-0000-0000-000000000101'),
          'mark_notification_read sets read_at');

-- Backdate read_at so a second call proves coalesce(read_at, now()) keeps it.
reset role;
update public.notifications
set read_at = '2026-01-01 00:00:00+00'::timestamptz
where id = '00000000-0000-0000-0000-000000000101';

select pg_temp.act_as('00000000-0000-0000-0000-0000000000b1');
do $$
begin
  perform public.mark_notification_read('00000000-0000-0000-0000-000000000101');
end;
$$;
select is((select read_at from public.notifications where id = '00000000-0000-0000-0000-000000000101'),
          '2026-01-01 00:00:00+00'::timestamptz,
          'calling mark_notification_read a second time keeps the original read_at');

select is(public.mark_notification_read('00000000-0000-0000-0000-000000000103'), false,
          'mark_notification_read returns false for another Member''s notification');

reset role;
select is((select read_at from public.notifications where id = '00000000-0000-0000-0000-000000000103'),
          null,
          'mark_notification_read does not modify another Member''s notification');

-- ---------------------------------------------------------------------------
-- mark_all_notifications_read
-- ---------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000b1');
select is(public.mark_all_notifications_read(), 1,
          'mark_all_notifications_read marks only the caller''s unread notifications and returns the count');

select is(public.mark_all_notifications_read(), 0,
          'mark_all_notifications_read returns 0 on a repeat call');

reset role;
select is((select read_at from public.notifications where id = '00000000-0000-0000-0000-000000000103'),
          null,
          'mark_all_notifications_read leaves another Member''s notifications unread');

-- ---------------------------------------------------------------------------
-- Non-empty field check constraints
-- ---------------------------------------------------------------------------
select throws_ok(
  $$ insert into public.notifications (recipient_id, category, title, body)
     values ('00000000-0000-0000-0000-0000000000b1', '   ', 'Title', 'Body') $$,
  '23514', null, 'empty or whitespace category is rejected');

select throws_ok(
  $$ insert into public.notifications (recipient_id, category, title, body)
     values ('00000000-0000-0000-0000-0000000000b1', 'system', '', 'Body') $$,
  '23514', null, 'empty or whitespace title is rejected');

select throws_ok(
  $$ insert into public.notifications (recipient_id, category, title, body)
     values ('00000000-0000-0000-0000-0000000000b1', 'system', 'Title', '  ') $$,
  '23514', null, 'empty or whitespace body is rejected');

select * from finish();
rollback;
