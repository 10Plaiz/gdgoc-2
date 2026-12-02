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

const admin = await makeUser(`admin+${RUN}@example.com`);
const member = await makeUser(`member+${RUN}@example.com`);
const fresh = await makeUser(`newcomer+${RUN}@example.com`);

// Sign-up path: each user inserts their own Users row with the anon key + their JWT.
rec('H01', 'admin signs up (Users insert, is_admin omitted)', '201',
  short(await req('POST', '/rest/v1/Users', { token: admin.token, body: { user_id: admin.id, first_name: 'Jane', last_name: 'Doe', email: `admin+${RUN}@example.com` } })));
rec('H02', 'member signs up (Users insert)', '201',
  short(await req('POST', '/rest/v1/Users', { token: member.token, body: { user_id: member.id, first_name: 'John', last_name: 'Doe', email: `member+${RUN}@example.com` } })));
rec('H03', 'newcomer signs up as Administrator (is_admin: true)', '403 / 42501',
  short(await req('POST', '/rest/v1/Users', { token: fresh.token, body: { user_id: fresh.id, first_name: 'Jim', last_name: 'Doe', email: `newcomer+${RUN}@example.com`, is_admin: true } })));
rec('H04', 'member PATCH own is_admin=true', '403 / 42501',
  short(await req('PATCH', `/rest/v1/Users?user_id=eq.${member.id}`, { token: member.token, body: { is_admin: true } })));
rec('H05', 'member PATCH admin row first_name', '200/204 with 0 rows',
  short(await req('PATCH', `/rest/v1/Users?user_id=eq.${admin.id}`, { token: member.token, body: { first_name: 'Hacked' }, headers: { Prefer: 'return=representation' } })));
rec('H06', 'member reads all Users rows', 'only own row',
  short(await req('GET', '/rest/v1/Users?select=user_id,is_admin', { token: member.token })));

// Owner makes the first Administrator with the README snippet.
psql(`update public."Users" set is_admin = true where user_id = (select id from auth.users where email = 'admin+${RUN}@example.com')`);

// Admin creates Events through the API.
const mk = async (title, publish_status) => {
  const r = await req('POST', '/rest/v1/events', {
    token: admin.token, headers: { Prefer: 'return=representation' },
    body: { title, category: 'talk', starts_at: new Date(Date.now() + 86400e3).toISOString(), ends_at: new Date(Date.now() + 2 * 86400e3).toISOString(), publish_status },
  });
  if (r.status !== 201) throw new Error('create event ' + short(r));
  return r.json[0].id;
};
const pub = await mk('HTTP published', 'published');
const draft = await mk('HTTP draft', 'draft');
rec('H07', 'admin uploads cover to published Event', '200', short(await upload(admin.token, `${pub}/cover.png`)));
rec('H08', 'admin uploads cover to draft Event', '200', short(await upload(admin.token, `${draft}/cover.png`)));
rec('H09', 'admin uploads SVG (image/svg+xml)', '4xx mime refused', short(await upload(admin.token, `${pub}/x.svg`, { type: 'image/svg+xml' })));

// anon reads
rec('H10', 'anon GET /events', 'no draft ids', (await req('GET', '/rest/v1/events?select=id,publish_status')).json.some((e) => e.id === draft) ? 'DRAFT LEAKED' : 'no draft');
rec('H11', 'anon GET /event_listings non-published', '[]', short(await req('GET', '/rest/v1/event_listings?select=id&publish_status=neq.published')));
rec('H12', 'anon GET authenticated object, draft cover', '400/404', short(await req('GET', `/storage/v1/object/authenticated/event-media/${draft}/cover.png`)));
rec('H13', 'anon GET public URL of published cover (bucket private)', '400', short(await req('GET', `/storage/v1/object/public/event-media/${pub}/cover.png`)));
rec('H14', 'anon sign draft cover', '400/404', short(await req('POST', `/storage/v1/object/sign/event-media/${draft}/cover.png`, { body: { expiresIn: 3600 } })));
rec('H15', 'anon list draft folder', '[]', short(await req('POST', '/storage/v1/object/list/event-media', { body: { prefix: `${draft}/` } })));
rec('H16', 'member sign draft cover', '400/404', short(await req('POST', `/storage/v1/object/sign/event-media/${draft}/cover.png`, { token: member.token, body: { expiresIn: 3600 } })));

// Signed URL lifetime vs unpublish.
const signed = await req('POST', `/storage/v1/object/sign/event-media/${pub}/cover.png`, { body: { expiresIn: 3600 } });
rec('H17', 'anon signs published cover', '200 signedURL', short(signed));
const surl = STORAGE + signed.json.signedURL;
const before = await fetch(surl);
rec('H18', 'anon fetches signed URL while published', '200', String(before.status));
rec('H19', 'admin unpublishes the Event', '200/204', short(await req('PATCH', `/rest/v1/events?id=eq.${pub}`, { token: admin.token, body: { publish_status: 'unpublished' } })));
const after = await fetch(surl);
rec('H20', 'anon fetches the SAME signed URL after unpublish', 'ideally 4xx; signed URLs skip RLS', String(after.status));
rec('H21', 'anon signs cover again after unpublish', '400/404', short(await req('POST', `/storage/v1/object/sign/event-media/${pub}/cover.png`, { body: { expiresIn: 3600 } })));
await req('PATCH', `/rest/v1/events?id=eq.${pub}`, { token: admin.token, body: { publish_status: 'published' } });

// member writes
rec('H22', 'member uploads into published folder', '400/403', short(await upload(member.token, `${pub}/m.png`)));
rec('H23', 'member upserts over published cover', '400/403', short(await upload(member.token, `${pub}/cover.png`, { upsert: true })));
rec('H24', 'member creates signed upload URL', '400/403', short(await req('POST', `/storage/v1/object/upload/sign/event-media/${pub}/m2.png`, { token: member.token })));
rec('H25', 'member deletes published cover', '200 with [] (nothing deleted)', short(await req('DELETE', `/storage/v1/object/event-media`, { token: member.token, body: { prefixes: [`${pub}/cover.png`] } })));
rec('H26', 'member POST /events', '403 / 42501', short(await req('POST', '/rest/v1/events', { token: member.token, body: { title: 'x', category: 'talk', starts_at: new Date().toISOString(), ends_at: new Date(Date.now() + 3600e3).toISOString() } })));
rec('H27', 'member PATCH draft to published', '0 rows', short(await req('PATCH', `/rest/v1/events?id=eq.${draft}`, { token: member.token, body: { publish_status: 'published' }, headers: { Prefer: 'return=representation' } })));
rec('H28', 'member rpc set_featured_event', '403 / 42501', short(await req('POST', '/rest/v1/rpc/set_featured_event', { token: member.token, body: { p_event_id: pub } })));
rec('H29', 'anon rpc set_featured_event', '401 / 42501', short(await req('POST', '/rest/v1/rpc/set_featured_event', { body: { p_event_id: pub } })));
rec('H30', 'member POST timeline item', '403 / 42501', short(await req('POST', '/rest/v1/event_timeline_items', { token: member.token, body: { event_id: pub, position: 0, starts_at: new Date().toISOString(), title: 'x' } })));
rec('H31', 'member POST photo row', '403 / 42501', short(await req('POST', '/rest/v1/event_photos', { token: member.token, body: { event_id: pub, path: `${pub}/cover.png`, alt_text: 'a', position: 0 } })));

// Cap through the real Storage API, one at a time: folder holds cover + 20 -> 21st extra refused.
let ok = 0, firstFail = null;
for (let i = 1; i <= 21; i++) {
  const r = await upload(admin.token, `${pub}/s${i}.png`);
  if (r.status === 200) ok++; else if (!firstFail) firstFail = `s${i}: ${short(r)}`;
}
rec('H32', 'admin sequential uploads 21 more into folder with 1 (cap 21)', '20 ok, 21st refused', `${ok} ok; first refusal ${firstFail}`);
rec('H33', 'admin upsert over a file when folder is full', '200', short(await upload(admin.token, `${pub}/s1.png`, { upsert: true })));

// Parallel uploads into a fresh Event folder (README says the cap can be overrun).
const par = await mk('HTTP parallel', 'draft');
const results = await Promise.all(Array.from({ length: 40 }, (_, i) => upload(admin.token, `${par}/p${i}.png`)));
const count = psql(`select count(*) from storage.objects where bucket_id = 'event-media' and name like '${par}/%'`);
rec('H34', 'admin 40 parallel uploads into empty folder (cap 21)', '<= 21 stored', `${results.filter((r) => r.status === 200).length} accepted; ${count} objects stored`);

// Extra storage probes (matched storage-api).
rec('H35', 'member move published cover', '4xx', short(await req('POST', '/storage/v1/object/move', { token: member.token, body: { bucketId: 'event-media', sourceKey: `${pub}/cover.png`, destinationKey: `${pub}/stolen.png` } })));
rec('H36', 'member copy published cover', '4xx (no INSERT right)', short(await req('POST', '/storage/v1/object/copy', { token: member.token, body: { bucketId: 'event-media', sourceKey: `${pub}/cover.png`, destinationKey: `${pub}/copy.png` } })));
rec('H37', 'anon list published folder', 'lists files', short(await req('POST', '/storage/v1/object/list/event-media', { body: { prefix: `${pub}/`, limit: 2 } })));
rec('H38', 'admin deletes Event with files still in folder', '4xx 23503', short(await req('DELETE', `/rest/v1/events?id=eq.${par}`, { token: admin.token })));
const del = await req('DELETE', '/storage/v1/object/event-media', { token: admin.token, body: { prefixes: Array.from({ length: 40 }, (_, i) => `${par}/p${i}.png`) } });
rec('H39', 'admin removes folder files via API', '200 list', `${del.status} removed ${Array.isArray(del.json) ? del.json.length : JSON.stringify(del.json).slice(0, 80)}`);
rec('H40', 'admin deletes Event after emptying folder', '204', short(await req('DELETE', `/rest/v1/events?id=eq.${par}`, { token: admin.token })));
console.log('\nJSON_LOG_END');
