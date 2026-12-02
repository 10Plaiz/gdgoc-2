// HTTP probes against the local Supabase stack (PostgREST, Storage API, Auth).
// Local demo keys only; fake placeholder users. Run: node http-probes.mjs
import { execFileSync } from 'node:child_process';

const API = 'http://127.0.0.1:54321';
const STORAGE = process.env.STORAGE_URL || API + '/storage/v1';
const RUN = process.env.RUN || String(Date.now()).slice(-6);
const ANON = process.env.ANON_KEY;
const SERVICE = process.env.SERVICE_KEY;
const log = [];
const rec = (id, what, expected, actual) => {
  const line = `${id} | ${what} | expected: ${expected} | actual: ${actual}`;
  log.push(line);
  console.log(line);
};
const psql = (sql) =>
  execFileSync('docker', ['exec', '-i', 'supabase_db_gdgoc', 'psql', '-U', 'postgres', '-d', 'postgres', '-X', '-At', '-c', sql]).toString().trim();

async function req(method, path, { token = ANON, body, headers = {}, raw } = {}) {
  const h = { apikey: ANON, Authorization: `Bearer ${token}`, ...headers };
  let payload;
  if (raw !== undefined) payload = raw;
  else if (body !== undefined) { payload = JSON.stringify(body); h['Content-Type'] = 'application/json'; }
  const url = path.startsWith('/storage/v1') ? STORAGE + path.slice('/storage/v1'.length) : API + path;
  const r = await fetch(url, { method, headers: h, body: payload });
  const text = await r.text();
  let json; try { json = JSON.parse(text); } catch { json = text; }
  return { status: r.status, json };
}
const short = (r) => `${r.status} ${JSON.stringify(r.json).slice(0, 140)}`;

async function makeUser(email) {
  const r = await req('POST', '/auth/v1/admin/users', {
    token: SERVICE, headers: { apikey: SERVICE },
    body: { email, password: 'placeholder-pass-123', email_confirm: true },
  });
  if (r.status >= 300) throw new Error('create user ' + short(r));
  const s = await req('POST', '/auth/v1/token?grant_type=password', { body: { email, password: 'placeholder-pass-123' } });
  return { id: r.json.id, token: s.json.access_token };
}

// 1x1 PNG
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64');
const upload = (token, name, { upsert = false, type = 'image/png' } = {}) =>
  req('POST', `/storage/v1/object/event-media/${name}`, {
    token, raw: PNG, headers: { 'Content-Type': type, 'x-upsert': String(upsert) },
  });
const admin = await makeUser(`capadmin+${RUN}@example.com`);
psql(`insert into public."Users" (user_id, first_name, last_name, email) values ('${admin.id}', 'Jane', 'Doe', 'capadmin+${RUN}@example.com')`);
psql(`update public."Users" set is_admin = true where user_id = '${admin.id}'`);
const ev = psql(`insert into public.events (title, category, starts_at, ends_at, publish_status) values ('Cap race ${RUN}', 'talk', now() + interval '1 day', now() + interval '2 days', 'published') returning id`).split('\n')[0];
const res = await Promise.all(Array.from({ length: 40 }, (_, i) => upload(admin.token, `${ev}/par-${i}.png`)));
const ok = res.filter((r) => r.status === 200).length;
const stored = psql(`select count(*) from storage.objects where bucket_id = 'event-media' and name like '${ev}/%'`);
const codes = [...new Set(res.filter((r) => r.status !== 200).map((r) => `${r.status}:${r.json?.statusCode ?? ''}:${String(r.json?.message ?? '').slice(0, 50)}`))];
rec('C1', '40 parallel uploads into empty folder (cap 21)', '<= 21 stored', `${ok} accepted; ${stored} stored; refusals ${JSON.stringify(codes)}`);
const firstOk = res.findIndex((r) => r.status === 200);
const up = await upload(admin.token, `${ev}/par-${firstOk}.png`, { upsert: true });
rec('C2', 'upsert over an existing file in the full folder', '200', short(up));
const extra = await upload(admin.token, `${ev}/extra.png`);
rec('C3', 'one more new file into the full folder', '4xx', short(extra));
const mv = await req('POST', '/storage/v1/object/move', { token: admin.token, body: { bucketId: 'event-media', sourceKey: `${ev}/par-${firstOk}.png`, destinationKey: `${ev}/renamed.png` } });
rec('C4', 'rename inside the full folder', '200', short(mv));
const svc = await req('POST', `/storage/v1/object/event-media/${ev}/svc.png`, { token: SERVICE, raw: PNG, headers: { apikey: SERVICE, 'Content-Type': 'image/png' } });
rec('C5', 'service_role upload into the full folder (bypasses RLS)', 'informational', short(svc));
