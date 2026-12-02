-- R6: policy-only helpers lose execute for service_role (it bypasses RLS).
revoke execute on function private.event_media_has_room(text, uuid) from service_role;
revoke execute on function private.event_media_has_event(text) from service_role;
revoke execute on function private.event_is_published(uuid) from service_role;
