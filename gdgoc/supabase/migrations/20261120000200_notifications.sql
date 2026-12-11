-- Notifications: shared per-Member inbox used across features.
--
-- See docs/adr/0008-foundation-owns-shared-database-objects.md.
-- Examples of category values: 'freedom_wall', 'announcement', 'event', 'system'.
-- reference_type and reference_id are intentionally polymorphic; they can point
-- at records in different feature tables, so there is no single FK for reference_id.

-- ---------------------------------------------------------------------------
-- Table and indexes
-- ---------------------------------------------------------------------------
create table public.notifications (
  id             uuid primary key default gen_random_uuid(),
  recipient_id   uuid not null references public."Users" (user_id) on delete cascade,
  category       text not null,
  title          text not null,
  body           text not null,
  action_url     text,
  reference_type text,
  reference_id   uuid,
  metadata       jsonb not null default '{}'::jsonb,
  created_at     timestamptz not null default now(),
  read_at        timestamptz,

  constraint notifications_category_not_empty
    check (char_length(btrim(category)) > 0),
  constraint notifications_title_not_empty
    check (char_length(btrim(title)) > 0),
  constraint notifications_body_not_empty
    check (char_length(btrim(body)) > 0)
);

create index notifications_recipient_created_idx
  on public.notifications (recipient_id, created_at desc);

create index notifications_recipient_unread_idx
  on public.notifications (recipient_id, created_at desc)
  where read_at is null;

-- ---------------------------------------------------------------------------
-- Row Level Security and table privileges
-- A signed-in Member reads only their own inbox and may update only read_at
-- (not title, body, category, or recipient_id). Trusted backend workflows and
-- feature RPCs create notifications using service_role or security definer.
-- ---------------------------------------------------------------------------
alter table public.notifications enable row level security;

revoke all on table public.notifications from public, anon, authenticated;
grant select on table public.notifications to authenticated;
grant update (read_at) on table public.notifications to authenticated;
grant all on table public.notifications to service_role;

create policy notifications_select_own
  on public.notifications for select
  to authenticated
  using (recipient_id = (select auth.uid()));

create policy notifications_mark_own_read
  on public.notifications for update
  to authenticated
  using (recipient_id = (select auth.uid()))
  with check (recipient_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- Read-status RPCs
-- ---------------------------------------------------------------------------
create or replace function public.mark_notification_read(
  p_notification_id uuid
)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_rows integer;
begin
  if (select auth.uid()) is null then
    raise exception 'You must be signed in.';
  end if;

  update public.notifications
  set read_at = coalesce(read_at, now())
  where id = p_notification_id
    and recipient_id = (select auth.uid());

  get diagnostics v_rows = row_count;
  return v_rows > 0;
end;
$$;

create or replace function public.mark_all_notifications_read()
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_rows integer;
begin
  if (select auth.uid()) is null then
    raise exception 'You must be signed in.';
  end if;

  update public.notifications
  set read_at = now()
  where recipient_id = (select auth.uid())
    and read_at is null;

  get diagnostics v_rows = row_count;
  return v_rows;
end;
$$;

revoke all on function public.mark_notification_read(uuid) from public, anon;
revoke all on function public.mark_all_notifications_read() from public, anon;
grant execute on function public.mark_notification_read(uuid) to authenticated;
grant execute on function public.mark_all_notifications_read() to authenticated;
