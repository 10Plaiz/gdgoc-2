-- R1 shape B: same rule behind a helper function used by the policy.
create index if not exists events_cover_path on public.events (cover_path) where cover_path is not null;
create or replace function private.event_media_is_listed(p_name text)
returns boolean language sql stable security invoker set search_path = '' as $$
  select exists (select 1 from public.events e
                 where e.cover_path = p_name and private.is_public(e.publish_status))
      or exists (select 1 from public.event_photos p join public.events e on e.id = p.event_id
                 where p.path = p_name and private.is_public(e.publish_status));
$$;
revoke all on function private.event_media_is_listed(text) from public;
grant execute on function private.event_media_is_listed(text) to anon, authenticated;
drop policy "Anyone reads media of published Events; Administrators read all" on storage.objects;
create policy "Anyone reads listed media of published Events; Administrators read all"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'event-media' and (private.event_media_is_listed(name) or (select private.is_admin())));
