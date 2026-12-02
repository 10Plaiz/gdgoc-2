-- Users: Members update only profile columns (not email, created_at, user_id).
revoke update on public."Users" from authenticated;
grant update (first_name, last_name, gdg_id, campus, is_admin) on public."Users" to authenticated;
