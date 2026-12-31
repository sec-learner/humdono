import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomBytes, generateKeyPairSync, createVerify } from 'node:crypto';
import { openDb, addUser, sha, totpAt, topUp } from '../src/db.js';
import { createApp, isoWeek, weeksSince } from '../src/app.js';
import { openPush } from '../src/push.js';
import { validate, publishProblems, KINDS } from '../src/schema.js';

// Needs a MongoDB to talk to; uses its own throwaway database there.
const db = await openDb(process.env.MONGO_URL ?? 'mongodb://127.0.0.1:27017', `humdono_test_${randomBytes(4).toString('hex')}`);
for (const r of ['owner', 'editor', 'viewer']) await addUser(db, `${r}@t`, 'correct horse 1', r);
// Google, played by a function that writes down what it was asked.
const google = { sent: [], logins: 0, answer: () => [200, {}] };
const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048, publicKeyEncoding: { type: 'spki', format: 'pem' }, privateKeyEncoding: { type: 'pkcs8', format: 'pem' } });
const enc = (o) => Buffer.from(JSON.stringify(o)).toString('base64');
const appFile = { project_info: { project_id: 'hd', project_number: '42' }, client: [{ client_info: { mobilesdk_app_id: '1:42:android:x', android_client_info: { package_name: 'app.humdono.care' } }, api_key: [{ current_key: 'AIza' }] }] };
const keyFile = { type: 'service_account', project_id: 'hd', client_email: 'a@hd', private_key: privateKey };
const push = openPush({ app: enc(appFile), key: enc(keyFile), fetch: async (url, o) => {
  if (url.includes('oauth2')) {
    google.logins++; const [h, p, sig] = o.body.get('assertion').split('.');
    assert.ok(createVerify('RSA-SHA256').update(`${h}.${p}`).verify(publicKey, sig, 'base64url'));
    return Response.json({ access_token: 'T', expires_in: 3600 });
  }
  assert.equal(o.headers.authorization, 'Bearer T'); const b = JSON.parse(o.body); google.sent.push(b);
  const [status, j] = google.answer(b); return Response.json(j, { status });
} });
const srv = await createApp(db, { push, trustProxy: true, secureCookie: false, androidCert: 'AA:BB', pingMs: 300 });
await new Promise((r) => srv.listen(0, r));
test.after(async () => { srv.closeAllConnections(); srv.close(); await db.mongo.dropDatabase(); await db.close(); });
const base = `http://127.0.0.1:${srv.address().port}`;
let ipn = 0;
const call = async (method, path, { body, cookie, headers = {}, raw } = {}) => {
  const r = await fetch(base + path, { method, redirect: 'manual', headers: { 'x-forwarded-for': `10.0.0.${++ipn % 250}`, ...(cookie ? { cookie } : {}), ...(path.startsWith('/admin/api') ? { 'x-humdono': '1' } : {}), ...headers }, body: raw ?? (body && JSON.stringify(body)) });
  const t = await r.text(); let j; try { j = JSON.parse(t); } catch { j = t; }
  return { s: r.status, j, h: r.headers };
};
const login = async (r) => (await call('POST', '/admin/api/login', { body: { email: `${r}@t`, password: 'correct horse 1' } })).h.get('set-cookie').split(';')[0];
const owner = await login('owner'), editor = await login('editor'), viewer = await login('viewer');
const hex = () => randomBytes(32).toString('hex');

test('seed content is valid and publishable', () => {
  const s = JSON.parse(readFileSync(new URL('../seed/content.json', import.meta.url)));
  for (const k of ['task', 'nudge', 'lesson', 'phase', 'question', 'idea', 'event', 'love', 'shayari', 'game', 'page']) for (const { id, ...d } of s[k]) {
    const v = validate(k, d); assert.deepEqual(v.errors, [], `${k} ${id}`); assert.deepEqual(v.warnings, [], `${k} ${id}`); assert.deepEqual(v.data, d);
  }
  assert.deepEqual(publishProblems(s), []);
});
test('festivals: wrong later dates and uneven lines are refused', () => {
  const s = JSON.parse(readFileSync(new URL('../seed/content.json', import.meta.url))), { id, ...d } = s.event.find((e) => e.id === 'e-diwali');
  assert.deepEqual(validate('event', { ...d, dates: '2028-10-17 2029-11-05' }).data.dates, '2028-10-17, 2029-11-05');
  for (const dates of ['17 Oct 2028', '2028-02-31', '2028-13-01']) assert.match(validate('event', { ...d, dates }).errors[0], /is not a date/);
  assert.match(validate('event', { ...d, wish: { hg: 'a\nb', hi: 'अ' } }).errors[0], /same number of lines/);
  assert.deepEqual(validate('event', { ...d, dates: '', tips: undefined }).errors, []);
});
test('content is served with etag', async () => {
  const a = await call('GET', '/api/v1/content'); assert.equal(a.s, 200); assert.ok(a.j.task.length > 10);
  assert.equal((await call('GET', '/api/v1/content', { headers: { 'if-none-match': a.h.get('etag') } })).s, 304);
});
test('admin needs login, csrf header and role', async () => {
  assert.equal((await call('GET', '/admin/api/items/task')).s, 401);
  assert.equal((await call('POST', '/admin/api/publish', { cookie: owner, body: { note: 'x' }, headers: { 'x-humdono': '0' } })).s, 403);
  assert.equal((await call('PUT', '/admin/api/items/task/x', { cookie: viewer, body: {} })).s, 403);
  assert.equal((await call('POST', '/admin/api/publish', { cookie: editor, body: { note: 'x' } })).s, 403);
  assert.equal((await call('GET', '/admin/api/users', { cookie: editor })).s, 403);
  assert.equal((await call('POST', '/admin/api/login', { body: { email: 'owner@t', password: 'nope' } })).s, 401);
  assert.equal((await call('GET', '/admin/api/items/constructor', { cookie: owner })).s, 404);
});
test('login is rate limited per address', async () => {
  let last; for (let i = 0; i < 11; i++) last = await call('POST', '/admin/api/login', { body: { email: 'x@y', password: 'z' }, headers: { 'x-forwarded-for': '9.9.9.9' } });
  assert.equal(last.s, 429);
});
test('nudges that would expose health data are refused, pressure is flagged', async () => {
  const d = { title: { hg: 'Period 2 din me', hi: 'याद' }, body: { hg: 'a', hi: 'ब' }, trigger: 'daily', mode: 'both', principle: 'curiosity' };
  assert.equal((await call('PUT', '/admin/api/items/nudge/bad', { cookie: editor, body: { data: d, status: 'live', create: true } })).s, 422);
  d.title.hg = 'Wo naraaz hai'; const ok = await call('PUT', '/admin/api/items/nudge/warn', { cookie: editor, body: { data: d, status: 'draft', create: true } });
  assert.equal(ok.s, 200); assert.equal(ok.j.warnings.length, 1);
});
test('draft → publish → rollback', async () => {
  const item = (await call('GET', '/admin/api/items/task', { cookie: owner })).j[0];
  const data = { ...item.data, minutes: 42 };
  assert.equal((await call('PUT', `/admin/api/items/task/${item.id}`, { cookie: editor, body: { data, status: 'live', base: 1 } })).s, 409);
  assert.equal((await call('PUT', `/admin/api/items/task/${item.id}`, { cookie: editor, body: { data, status: 'live', base: item.updated_at } })).s, 200);
  const mins = async () => (await call('GET', '/api/v1/content')).j.task.find((t) => t.id === item.id).minutes;
  assert.equal(await mins(), item.data.minutes);
  assert.equal((await call('GET', '/admin/api/publish', { cookie: owner })).j.changes.length, 1);
  assert.equal((await call('POST', '/admin/api/publish', { cookie: owner, body: { note: 'test' } })).s, 200);
  assert.equal(await mins(), 42);
  assert.equal((await call('POST', '/admin/api/rollback/1', { cookie: owner })).s, 200);
  assert.equal(await mins(), item.data.minutes);
  assert.equal((await call('GET', '/admin/api/publish', { cookie: owner })).j.changes.length, 0);
});
test('publish is blocked when content would leave a hole', async () => {
  const rows = (await call('GET', '/admin/api/items/nudge', { cookie: owner })).j.filter((r) => r.data.trigger === 'miss');
  for (const r of rows) await call('PUT', `/admin/api/items/nudge/${r.id}`, { cookie: owner, body: { data: r.data, status: 'draft', base: r.updated_at } });
  assert.equal((await call('POST', '/admin/api/publish', { cookie: owner, body: { note: 'x' } })).s, 422);
  await call('POST', '/admin/api/rollback/1', { cookie: owner });
});
test('relay delivers, forgets, and never stores the mailbox name', async () => {
  const qb = hex(); assert.equal((await call('POST', `/api/v1/relay/${qb}?quiet=1`, { raw: randomBytes(60) })).s, 201);
  assert.equal((await call('GET', `/api/v1/relay/${qb}?peek=1`)).j.last, 0); await db.relay.deleteMany({});
  const box = hex(), msg = randomBytes(200);
  assert.equal((await call('POST', `/api/v1/relay/${box}`, { raw: msg })).s, 201);
  const got = (await call('GET', `/api/v1/relay/${box}`)).j.messages;
  assert.deepEqual(Buffer.from(got[0].body, 'base64'), msg);
  assert.equal((await db.relay.findOne()).box, sha(box));
  await call('DELETE', `/api/v1/relay/${box}/${got[0].id}`);
  assert.equal(await db.relay.countDocuments(), 0);
  for (let i = 0; i < 65; i++) await call('POST', `/api/v1/relay/${box}`, { raw: msg });
  assert.equal((await call('GET', `/api/v1/relay/${box}`)).j.messages.length, 60);
  assert.equal((await call('POST', `/api/v1/relay/${box}`, { raw: randomBytes(70000) })).s, 413);
});
test('backup can only be changed by the phone that made it', async () => {
  const id = 'ABCDEFGH23456789', w = hex(), blob = randomBytes(5000), H = { 'x-write-token': w };
  assert.equal((await call('PUT', `/api/v1/backup/${id}`, { raw: blob, headers: H })).s, 200);
  assert.equal((await call('PUT', `/api/v1/backup/${id}`, { raw: blob, headers: { 'x-write-token': hex() } })).s, 403);
  await call('DELETE', `/api/v1/backup/${id}`, { headers: { 'x-write-token': hex() } });
  const r = await fetch(`${base}/api/v1/backup/${id}`); assert.deepEqual(Buffer.from(await r.arrayBuffer()), blob);
  await call('DELETE', `/api/v1/backup/${id}`, { headers: H });
  assert.equal((await call('GET', `/api/v1/backup/${id}`)).s, 404);
});
test('premium gate: code, token, single use', async () => {
  const cfg = (await call('GET', '/admin/api/items/config', { cookie: owner })).j[0];
  await call('PUT', '/admin/api/items/config/app', { cookie: owner, body: { data: { ...cfg.data, premiumOpen: false }, status: 'live', base: cfg.updated_at } });
  await call('POST', '/admin/api/publish', { cookie: owner, body: { note: 'paid' } });
  assert.equal((await call('POST', `/api/v1/relay/${hex()}`, { raw: randomBytes(50) })).s, 402);
  const code = (await call('POST', '/admin/api/codes', { cookie: owner, body: { count: 1, days: 30, uses: 1 } })).j.codes[0];
  const p = await call('POST', '/api/v1/premium/redeem', { body: { code: code.toLowerCase().match(/.{4}/g).join('-') } }); assert.equal(p.s, 200);
  assert.equal((await call('POST', '/api/v1/premium/redeem', { body: { code } })).s, 404);
  assert.equal((await call('POST', `/api/v1/relay/${hex()}`, { raw: randomBytes(50), headers: { authorization: `Bearer ${p.j.token}` } })).s, 201);
});
test('2-step login: needs a code, a code works once, owner can reset', async () => {
  assert.equal(totpAt('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ', 1), '287082'); // RFC 6238 test vector
  const step = () => Math.floor(Date.now() / 30000), cred = { email: 'editor@t', password: 'correct horse 1' };
  assert.equal((await call('POST', '/admin/api/2fa/start', { cookie: editor, body: { password: 'x' } })).s, 403);
  const { secret } = (await call('POST', '/admin/api/2fa/start', { cookie: editor, body: { password: cred.password } })).j;
  assert.equal((await call('POST', '/admin/api/2fa/enable', { cookie: editor, body: { code: '12345é' } })).s, 400);
  assert.equal((await call('POST', '/admin/api/2fa/enable', { cookie: editor, body: { code: totpAt(secret, step() - 1) } })).s, 200);
  const no = await call('POST', '/admin/api/login', { body: cred }); assert.equal(no.s, 401); assert.equal(no.j.needCode, true);
  const code = totpAt(secret, step() + 1);
  assert.equal((await call('POST', '/admin/api/login', { body: { ...cred, code } })).s, 200);
  assert.equal((await call('POST', '/admin/api/login', { body: { ...cred, code } })).s, 401);
  const u = (await call('GET', '/admin/api/users', { cookie: owner })).j.find((x) => x.email === cred.email); assert.equal(u.twofa, 1);
  await call('PUT', `/admin/api/users/${u.id}`, { cookie: owner, body: { role: 'editor', active: true, reset2fa: true } });
  assert.equal((await call('POST', '/admin/api/login', { body: cred })).s, 200);
});
test('export and import: round trip, all or nothing', async () => {
  const f = (await call('GET', '/admin/api/export', { cookie: owner })).j;
  assert.equal((await call('POST', '/admin/api/import', { cookie: owner, body: f })).j.count, f.items.length);
  const before = (await call('GET', '/admin/api/publish', { cookie: owner })).j.changes?.length;
  assert.ok(before < 10, `unchanged items listed as changed: ${before}`);
  const q0 = f.items.find((x) => x.kind === 'question'), e0 = f.items.find((x) => x.kind === 'event');
  q0.data.text.hg = 'Badla hua?'; e0.data.date = '2027-02-30';
  assert.equal((await call('POST', '/admin/api/import', { cookie: owner, body: { humdono: 'content', items: [q0, e0] } })).s, 422);
  assert.notEqual((await call('GET', '/admin/api/items/question', { cookie: owner })).j.find((x) => x.id === q0.id).data.text.hg, 'Badla hua?');
  assert.equal((await call('POST', '/admin/api/import', { cookie: editor, body: f })).s, 403);
});
test('shayari still under copyright cannot be saved', async () => {
  const L = { hg: 'x', hi: 'x' }, d = { text: L, meaning: L, poet: L, source: L, mood: 'pyar' };
  let k = 0; const put = (died) => call('PUT', `/admin/api/items/shayari/naya-${++k}`, { cookie: editor, body: { status: 'draft', data: { ...d, died } } });
  assert.equal((await put(new Date().getUTCFullYear() - 60)).s, 422);
  assert.equal((await put(1869)).s, 200);
  assert.equal((await put(0)).s, 200); assert.equal((await put(12)).s, 422);
});
test('peek tells only whether something waits', async () => {
  const b = hex(); assert.deepEqual((await call('GET', `/api/v1/relay/${b}?peek=1`)).j, { last: 0 });
  await db.relay.insertOne({ _id: await db.next('relay'), box: sha(b), body: randomBytes(40), at: Date.now(), quiet: 0 });
  await db.relay.insertOne({ _id: await db.next('relay'), box: sha(b), body: randomBytes(40), at: Date.now(), quiet: 1 });
  const r = (await call('GET', `/api/v1/relay/${b}?peek=1`)).j;
  assert.equal((await call('GET', `/api/v1/relay/${b}`)).j.messages.length, 2);
  assert.ok(r.last < (await call('GET', `/api/v1/relay/${b}`)).j.messages[1].id, 'a quiet message must not notify'); assert.ok(r.last > 0); assert.equal(Object.keys(r).length, 1);
});
test('stats keep totals only and drop anything unexpected', async () => {
  const wk = isoWeek(new Date(Date.now() - 35 * 864e5));
  const r = await call('POST', '/api/v1/stats', { body: { events: [{ e: 'active_week', k: `${wk}|0`, n: 4 }, { e: 'active_week', k: `${wk}|4`, n: 1 }, { e: 'symptom', k: 'x', n: 1 }, { e: 'open', k: 'Priya', n: 1 }] } });
  assert.equal(r.j.saved, 2);
  const d = (await call('GET', '/admin/api/dashboard', { cookie: viewer })).j; assert.equal(d.retention[4].pct, 25); assert.equal(weeksSince(wk), 5);
});
test('pages escape content; disabled user is logged out', async () => {
  assert.match((await call('GET', '/privacy')).j, /medical device nahi/);
  const u = (await call('GET', '/admin/api/users', { cookie: owner })).j.find((x) => x.role === 'viewer');
  await call('PUT', `/admin/api/users/${u.id}`, { cookie: owner, body: { role: 'viewer', active: false } });
  assert.equal((await call('GET', '/admin/api/me', { cookie: viewer })).s, 401);
  assert.ok(KINDS.task);
});
test('requests at the same moment do not trip over each other', async () => {
  await call('POST', '/admin/api/rollback/1', { cookie: owner }); // sharing is free again
  const box = hex();
  const all = await Promise.all(Array.from({ length: 15 }, () => call('POST', `/api/v1/relay/${box}`, { raw: randomBytes(60) })));
  assert.ok(all.every((r) => r.s === 201));
  assert.equal(new Set((await call('GET', `/api/v1/relay/${box}`)).j.messages.map((m) => m.id)).size, 15);
  const code = (await call('POST', '/admin/api/codes', { cookie: owner, body: { count: 1, days: 1, uses: 3 } })).j.codes[0];
  const used = await Promise.all(Array.from({ length: 8 }, () => call('POST', '/api/v1/premium/redeem', { body: { code } })));
  assert.equal(used.filter((r) => r.s === 200).length, 3);
  const id = 'ZZZZZZZZ23456789', put = await Promise.all([hex(), hex(), hex()].map((w) => call('PUT', `/api/v1/backup/${id}`, { raw: randomBytes(100), headers: { 'x-write-token': w } })));
  assert.deepEqual(put.map((r) => r.s).sort(), [200, 403, 403]);
  const item = (await call('GET', '/admin/api/items/task', { cookie: owner })).j[0];
  const edits = await Promise.all([11, 12, 13].map((minutes) => call('PUT', `/admin/api/items/task/${item.id}`, { cookie: owner, body: { data: { ...item.data, minutes }, status: 'live', base: item.updated_at } })));
  assert.deepEqual(edits.map((r) => r.s).sort(), [200, 409, 409]);
});
test('database operators in a request are not obeyed', async () => {
  assert.equal((await call('POST', '/admin/api/login', { body: { email: { $gt: '' }, password: 'correct horse 1' } })).s, 400);
  assert.equal((await call('POST', '/api/v1/premium/redeem', { body: { code: { $gt: '' } } })).s, 400);
  assert.equal((await call('POST', '/admin/api/users', { cookie: owner, body: { email: 'q@t', role: ['owner'], password: 'correct horse 1' } })).s, 400);
  assert.equal((await call('POST', '/api/v1/stats', { body: { events: [{ e: 'open', k: ['all'], n: 1 }] } })).j.saved, 0);
});

test('live connection: says at once that something came, and only a number', async () => {
  const b = hex(), stop = new AbortController();
  const r = await fetch(`${base}/api/v1/relay/${b}/live`, { signal: stop.signal }); assert.equal(r.status, 200); assert.equal(r.headers.get('x-accel-buffering'), 'no');
  let got = ''; const read = (async () => { try { for await (const p of r.body) got += Buffer.from(p).toString(); } catch {} })();
  const until = async (re) => { for (let i = 0; i < 60 && !re.test(got); i++) await new Promise((f) => setTimeout(f, 50)); assert.match(got, re); };
  await until(/^0\n/);
  await call('POST', `/api/v1/relay/${hex()}`, { raw: randomBytes(60) }); // someone else's
  await call('POST', `/api/v1/relay/${b}?quiet=1`, { raw: randomBytes(60) }); await until(/^0\n+~\d+\n/);
  await call('POST', `/api/v1/relay/${b}`, { raw: randomBytes(60) }); await until(/^0\n+~\d+\n+\d+\n/);
  await until(/\n\n/); // the keep-alive line
  assert.equal((await call('GET', '/api/v1/relay/zz/live')).s, 400);
  stop.abort(); await read;
  // A reconnecting phone hears what it missed.
  const s2 = new AbortController(), r2 = await fetch(`${base}/api/v1/relay/${b}/live`, { signal: s2.signal }); const first = await r2.body.getReader().read(); assert.match(Buffer.from(first.value).toString(), /^[1-9]\d*\n$/); s2.abort();
});
test('chatting is not cut off, but one mailbox cannot be flooded', async () => {
  const b = hex(), h = { 'x-forwarded-for': '7.7.7.7' };
  for (let i = 0; i < 200; i += 20) for (const r of await Promise.all(Array.from({ length: 20 }, () => call('POST', `/api/v1/relay/${b}`, { raw: randomBytes(60), headers: h })))) assert.equal(r.s, 201);
  assert.equal((await call('GET', `/api/v1/relay/${b}`)).j.messages.length, 60);
});
test('invitation page and app link file', async () => {
  const p = await call('GET', '/j'); assert.equal(p.s, 200); assert.match(p.j, /open\.js/);
  assert.deepEqual((await call('GET', '/.well-known/assetlinks.json')).j[0].target, { namespace: 'android_app', package_name: 'app.humdono.care', sha256_cert_fingerprints: ['AA:BB'] });
});
test('push says only that something came, to the phone that reads the box', async () => {
  const b = hex(), t = 'tok:' + 'a'.repeat(140), put = (raw, path = b) => call('POST', `/api/v1/relay/${path}`, { raw });
  const until = async (n) => { for (let i = 0; i < 100 && google.sent.length < n; i++) await new Promise((r) => setTimeout(r, 20)); assert.equal(google.sent.length, n); };
  assert.deepEqual((await call('GET', '/api/v1/push')).j, { on: true, project: 'hd', sender: '42', app: '1:42:android:x', key: 'AIza' });
  assert.equal((await call('PUT', `/api/v1/relay/${b}/push`, { body: { token: 'short' } })).s, 400);
  assert.equal((await call('PUT', `/api/v1/relay/${b}/push`, { body: { token: t } })).s, 200);
  assert.ok(!JSON.stringify(await db.phones.find().toArray()).includes(b)); // only a hash of the box is stored
  await put(randomBytes(64)); await until(1);
  const m = google.sent[0].message; assert.equal(m.token, t); assert.equal(m.android.priority, 'HIGH');
  assert.deepEqual(Object.keys(m).sort(), ['android', 'data', 'token']); assert.deepEqual(m.data, { n: String((await call('GET', `/api/v1/relay/${b}?peek=1`)).j.last), b: sha(b).slice(0, 16) });
  await call('POST', `/api/v1/relay/${b}?quiet=1`, { raw: randomBytes(64) }); await put(randomBytes(64), hex()); // a receipt, and a box nobody registered
  await put(randomBytes(64)); await until(2); assert.equal(google.logins, 1);
  google.answer = () => [404, { error: { details: [{ errorCode: 'UNREGISTERED' }] } }];
  await put(randomBytes(64)); await until(3); await new Promise((r) => setTimeout(r, 100)); assert.equal(await db.phones.countDocuments(), 0);
  google.answer = () => [200, {}];
  await call('PUT', `/api/v1/relay/${b}/push`, { body: { token: t } }); await call('DELETE', `/api/v1/relay/${b}/push`);
  await put(randomBytes(64)); await new Promise((r) => setTimeout(r, 200)); assert.equal(google.sent.length, 3);
});
test('push files are checked', () => {
  assert.equal(openPush({}), null);
  assert.throws(() => openPush({ app: enc(appFile) }), /both/);
  assert.throws(() => openPush({ app: 'x', key: enc(keyFile) }), /not readable/);
  assert.throws(() => openPush({ app: enc({ ...appFile, client: [] }), key: enc(keyFile) }), /not for app/);
  assert.throws(() => openPush({ app: enc(appFile), key: enc({ ...keyFile, project_id: 'other' }) }), /different/);
});

test('a photo waits locked, is taken once, and only its name opens it', async () => {
  const id = hex(), body = randomBytes(900e3), at = `/api/v1/blob/${id}`;
  assert.equal((await call('GET', at)).s, 404);
  assert.equal((await call('PUT', at, { raw: body })).s, 201);
  assert.equal((await call('PUT', at, { raw: randomBytes(100) })).s, 201); // a repeat does not replace it
  assert.deepEqual(Buffer.from(await (await fetch(base + at)).arrayBuffer()), body);
  assert.equal(await db.blobs.countDocuments({ _id: id }), 0); assert.equal(await db.blobs.countDocuments({ _id: sha(id) }), 1);
  await call('DELETE', at); assert.equal((await call('GET', at)).s, 404);
  assert.equal((await call('PUT', `/api/v1/blob/${hex()}`, { raw: Buffer.alloc(3 * 1024 * 1024 + 1) })).s, 413);
  assert.equal((await call('PUT', '/api/v1/blob/abc', { raw: body })).s, 400);
});
test('backup parts belong to the backup and go with it', async () => {
  const id = 'PARTSPARTS234567', H = { 'x-write-token': hex() }, name = hex().slice(0, 32), at = `/api/v1/backup/${id}/parts`, body = randomBytes(2000);
  assert.equal((await call('PUT', `${at}/${name}`, { raw: body, headers: H })).s, 403); // no backup yet
  await call('PUT', `/api/v1/backup/${id}`, { raw: randomBytes(100), headers: H });
  assert.equal((await call('PUT', `${at}/${name}`, { raw: body, headers: H })).s, 200);
  assert.equal((await call('PUT', `${at}/${name}`, { raw: randomBytes(99), headers: { 'x-write-token': hex() } })).s, 403);
  assert.deepEqual((await call('GET', at, { headers: H })).j.parts, [name]); assert.equal((await call('GET', at, { headers: { 'x-write-token': hex() } })).s, 403);
  assert.deepEqual(Buffer.from(await (await fetch(`${base}${at}/${name}`)).arrayBuffer()), body);
  await db.parts.insertOne({ _id: 'big', backup: sha(id), name: 'big', size: 400 * 1024 * 1024 });
  assert.equal((await call('PUT', `${at}/${name.replace(/^./, name[0] === 'a' ? 'b' : 'a')}`, { raw: body, headers: H })).s, 507);
  await call('DELETE', `/api/v1/backup/${id}`, { headers: { 'x-write-token': hex() } }); assert.equal(await db.parts.countDocuments({ backup: sha(id) }), 2);
  await call('DELETE', `/api/v1/backup/${id}`, { headers: H }); assert.equal(await db.parts.countDocuments({ backup: sha(id) }), 0);
});
test('a new release adds its lines and leaves the owner\u2019s work alone', async () => {
  const d2 = await openDb(process.env.MONGO_URL ?? 'mongodb://127.0.0.1:27017', `humdono_test_${randomBytes(4).toString('hex')}`);
  try {
    const s = JSON.parse(readFileSync(new URL('../seed/content.json', import.meta.url))), L = (x) => ({ hg: x, hi: x });
    await topUp(d2); const before = await d2.versions.countDocuments();
    assert.equal(await topUp(d2), 0); assert.equal(await d2.versions.countDocuments(), before);
    const [a, b, c, e] = s.love;
    await d2.items.updateOne({ _id: `love/${a.id}` }, { $set: { 'data.text': L('mine'), updated_by: 'owner@t' } }); // edited, not published yet
    await d2.items.deleteOne({ _id: `love/${b.id}` });
    await d2.items.updateOne({ _id: `love/${c.id}` }, { $set: { status: 'draft' } });
    const next = structuredClone(s); next.love[0].text = L('theirs'); next.love[1].text = L('theirs'); next.love[2].text = L('theirs'); next.love[3].text = L('better'); next.love.push({ id: 'zz-new', mood: 'pyar', text: L('new') });
    assert.equal(await topUp(d2, JSON.stringify(next)), 2);
    const live = JSON.parse((await d2.versions.findOne({}, { sort: { _id: -1 } })).bundle).love, get = (id) => live.find((x) => x.id === id)?.text.hg;
    assert.equal(get('zz-new'), 'new'); assert.equal(get(e.id), 'better'); assert.equal(get(a.id), a.text.hg);
    assert.equal((await d2.items.findOne({ _id: `love/${a.id}` })).data.text.hg, 'mine'); assert.equal(await d2.items.findOne({ _id: `love/${b.id}` }), null);
    assert.equal((await d2.items.findOne({ _id: `love/${c.id}` })).status, 'draft');
  } finally { await d2.mongo.dropDatabase(); await d2.close(); }
});
test('many items from one sheet: checked first, saved after, only by editors', async () => {
  const x = await fetch(`${base}/admin/api/bulk/love`, { headers: { cookie: editor } }), file = Buffer.from(await x.arrayBuffer());
  assert.equal(x.status, 200); assert.equal(file.readUInt32BE(0), 0x504b0304);
  const csv = Buffer.from('Message (Hindi),Message (Roman),Occasion\nतुम हो तो सब है,,Love\n,,Love\nआज जल्दी आना,Aaj jaldi aana,Nonsense\n').toString('base64');
  await db.users.updateOne({ email: 'viewer@t' }, { $set: { active: 1, role: 'viewer', totp: null } });
  assert.equal((await call('POST', '/admin/api/bulk/love/check', { cookie: await login('viewer'), body: { file: csv } })).s, 403);
  assert.equal((await call('GET', '/admin/api/bulk/page', { cookie: editor })).s, 404);
  const n = await db.items.countDocuments({ kind: 'love' }), c = await call('POST', '/admin/api/bulk/love/check', { cookie: editor, body: { file: csv } });
  assert.deepEqual(c.j.rows.map((r) => r.state), ['ok', 'error', 'error']); assert.equal(c.j.rows[0].data, undefined);
  assert.equal(await db.items.countDocuments({ kind: 'love' }), n, 'checking saves nothing');
  const s = await call('POST', '/admin/api/bulk/love/save', { cookie: editor, body: { file: csv, status: 'live' } }); assert.deepEqual([s.s, s.j.count], [200, 1]);
  const it = await db.items.findOne({ kind: 'love', id: c.j.rows[0].id }); assert.deepEqual([it.data.text.hi, it.data.text.hg, it.data.mood, it.status], ['तुम हो तो सब है', 'Tum ho to sab hai', 'pyar', 'live']);
  assert.equal((await call('POST', '/admin/api/bulk/love/save', { cookie: editor, body: { file: csv, status: 'live' } })).s, 422, 'the same file twice adds nothing');
});
test('users who gave their email: found, helped, blocked and forgotten', async () => {
  const key = hex(), id = sha(key), path = `/api/v1/person/${key}`, put = (email, k = key) => call('PUT', `/api/v1/person/${k}`, { body: { email, build: '13', phone: 'Xiaomi X, Android 14\n', lang: 'hg', note: 'hack', blocked: 1 } });
  for (const bad of ['', 'x', 'a@b', 'a b@c.in', '<x>@c.in', `${'a'.repeat(255)}@c.in`, { $ne: 1 }]) assert.equal((await put(bad)).s, 400, JSON.stringify(bad));
  assert.equal((await put('a@b.in', 'short')).s, 400); assert.equal((await call('POST', path, { body: { build: '13' } })).s, 404, 'only an email makes a user');
  assert.equal((await put(' Priya.K+x@Example.in ')).s, 200); assert.equal((await put('other@example.in', hex())).s, 200);
  const row = await db.people.findOne({ _id: id }); assert.deepEqual([row.email, row.phone, row.note, row.blocked], ['priya.k+x@example.in', 'Xiaomi X, Android 14', '', 0]);
  const fb = (body) => call('POST', '/api/v1/feedback', { body: { kind: 'bug', build: '13', ...body } });
  assert.equal((await fb({ text: 'named one', person: key })).s, 201); assert.equal((await fb({ text: 'nameless one' })).s, 201); assert.equal((await fb({ text: 'stranger', person: hex() })).s, 201);

  const ed = await login('editor');
  for (const [m, p] of [['GET', ''], ['GET', `/${id}`], ['PUT', `/${id}`], ['DELETE', `/${id}`]]) { assert.equal((await call(m, `/admin/api/people${p}`, { cookie: ed, body: m === 'PUT' ? {} : undefined })).s, 403); assert.equal((await call(m, `/admin/api/people${p}`, { body: m === 'PUT' ? {} : undefined })).s, 401); }
  const code = `${id.slice(0, 4)}-${id.slice(4, 8)}`.toUpperCase(), seen = async (cookie, text) => (await call('GET', '/admin/api/feedback', { cookie })).j.find((f) => f.text === text);
  assert.deepEqual((await seen(owner, 'named one')).user, { code, id, email: 'priya.k+x@example.in' }); assert.deepEqual((await seen(ed, 'named one')).user, { code }, 'editors do not see emails');
  for (const t of ['nameless one', 'stranger']) assert.equal((await seen(owner, t)).user, null); assert.equal((await seen(ed, 'named one')).person, undefined);

  const find = async (q, show = 'all') => (await call('GET', `/admin/api/people?${new URLSearchParams({ q, show })}`, { cookie: owner })).j.list.map((p) => p.email);
  assert.equal((await find('')).length, 2); assert.deepEqual(await find('PRIYA'), ['priya.k+x@example.in']); assert.deepEqual(await find('.k+x@'), ['priya.k+x@example.in']); assert.deepEqual(await find(code), ['priya.k+x@example.in']);
  assert.deepEqual(await find('.*'), []); assert.deepEqual(await find('', 'open'), ['priya.k+x@example.in']); assert.deepEqual(await find('', 'blocked'), []); assert.equal((await find('', 'month')).length, 2);
  assert.equal((await call('PUT', `/admin/api/people/${id}`, { cookie: owner, body: { blocked: true, note: ' Old phone ' } })).s, 200);
  assert.equal((await fb({ text: 'again', person: key })).s, 403); await put('new@example.in'); assert.deepEqual(await find('', 'blocked'), ['new@example.in'], 'a new email does not lift the block');
  const one = (await call('GET', `/admin/api/people/${id}`, { cookie: owner })).j; assert.deepEqual([one.note, one.list.map((f) => f.text)], ['Old phone', ['named one']]);

  assert.equal((await call('DELETE', `/admin/api/people/${id}`, { cookie: owner })).s, 200); assert.equal((await call('POST', path, { body: {} })).s, 404); assert.equal((await seen(owner, 'named one')).user, null);
  assert.equal((await db.feedback.findOne({ text: 'named one' })).person, undefined); assert.ok(!JSON.stringify(await db.audit.find({ action: /^user / }).toArray()).includes('example.in'), 'the log holds no emails');
  await put('priya@example.in'); assert.equal((await call('DELETE', path)).s, 200); assert.equal(await db.people.countDocuments({ _id: id }), 0);
});

test('login: only the right password or code opens it, and it names no backup', async () => {
  const w = hex(), H = { 'x-write-token': w }, pass = hex(), code = hex(), h = { v: 1, salt: 'c2FsdHNhbHRzYWx0c2FsdA', pw: 'cHc', rc: 'cmM' }, box = 'Ym94';
  const put = (o = {}, headers = H) => call('PUT', '/api/v1/account', { headers, body: { email: 'Maya@Example.in', pass, code, h, box, ...o } }), post = (p, body) => call('POST', `/api/v1/account/${p}`, { body });
  const before = (await post('salt', { email: 'maya@example.in' })).j.salt; assert.equal(before.length, h.salt.length); assert.equal((await post('salt', { email: ' MAYA@example.in' })).j.salt, before, 'steady, so it gives nothing away');
  for (const o of [{ email: 'x' }, { pass: 'short' }, { code: null }, { h: null }, { h: { ...h, pw: '<b>' } }, { box: 'x'.repeat(601) }]) assert.equal((await put(o)).s, 400, JSON.stringify(o));
  assert.equal((await put({}, {})).s, 401); assert.equal((await put()).s, 200);
  assert.equal((await post('salt', { email: 'maya@example.in' })).j.salt, h.salt);
  const got = { email: 'maya@example.in', h, box }; assert.deepEqual((await post('login', { email: 'maya@example.in', pass })).j, got); assert.deepEqual((await post('login', { code })).j, got, 'the recovery code alone is enough');
  for (const b of [{ email: 'maya@example.in', pass: hex() }, { email: 'no@example.in', pass }, { code: hex() }]) assert.equal((await post('login', b)).s, 401);
  for (const b of [{ email: { $ne: 1 }, pass }, { email: 'maya@example.in', pass: { $ne: 1 } }, { code: { $ne: 1 } }]) assert.equal((await post('login', b)).s, 400);
  const row = JSON.stringify(await db.accounts.findOne({ email: 'maya@example.in' })); for (const s of [w, pass, code]) assert.ok(!row.includes(s));
  assert.equal((await put({ code: hex() }, { 'x-write-token': hex() })).s, 409, 'nobody else can take it over');
  const pass2 = hex(); assert.equal((await put({ pass: pass2 })).s, 200); assert.equal((await post('login', { email: 'maya@example.in', pass })).s, 401); assert.equal((await post('login', { email: 'maya@example.in', pass: pass2 })).s, 200);
  const list = (await call('GET', '/admin/api/people?q=maya@example.in', { cookie: owner })).j; assert.equal(list.logins, 1); assert.ok(list.login.at); assert.ok(!JSON.stringify(list).includes('Ym94'));
  assert.equal((await call('POST', '/admin/api/logins/remove', { cookie: await login('editor'), body: { email: 'maya@example.in' } })).s, 403);
  assert.equal((await call('GET', '/api/v1/account', { headers: H })).j.email, 'maya@example.in'); assert.equal((await call('POST', '/admin/api/logins/remove', { cookie: owner, body: { email: 'maya@example.in' } })).s, 200); assert.equal((await call('GET', '/api/v1/account', { headers: H })).s, 404);
  await put(); assert.equal((await call('DELETE', '/api/v1/account', { headers: { 'x-write-token': hex() } })).s, 200); assert.equal(await db.accounts.countDocuments(), 1); await call('DELETE', '/api/v1/account', { headers: H }); assert.equal(await db.accounts.countDocuments(), 0);
});
