import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { randomBytes, createHash } from 'node:crypto';
import { openDb, addUser } from '../src/db.js';
import { createApp } from '../src/app.js';

// Tiny apps, signed with throwaway keys. This is the fingerprint of the first.
const CERT = '5C:5A:62:12:15:9C:9C:86:55:A4:1D:EE:FD:D6:DB:DB:2F:D3:12:90:B4:47:90:3E:15:D4:DB:59:AB:4E:3E:C2';
const apk = (n) => gunzipSync(readFileSync(new URL(`./apk/${n}.apk.gz`, import.meta.url)));
const db = await openDb(process.env.MONGO_URL ?? 'mongodb://127.0.0.1:27017', `humdono_test_${randomBytes(4).toString('hex')}`);
for (const r of ['owner', 'editor']) await addUser(db, `${r}@t`, 'correct horse 1', r);
const srv = await createApp(db, { trustProxy: true, secureCookie: false, androidCert: `AA:BB, ${CERT}` });
await new Promise((r) => srv.listen(0, r)); const base = `http://127.0.0.1:${srv.address().port}`;
test.after(async () => { srv.closeAllConnections(); srv.close(); await db.mongo.dropDatabase(); await db.close(); });
const api = async (method, path, cookie, body) => { const r = await fetch(`${base}/admin/api${path}`, { method, headers: { 'x-humdono': '1', cookie: cookie ?? '' }, body: Buffer.isBuffer(body) ? body : body && JSON.stringify(body) }); return { s: r.status, j: await r.json(), h: r.headers }; };
const login = async (r) => (await api('POST', '/login', '', { email: `${r}@t`, password: 'correct horse 1' })).h.get('set-cookie').split(';')[0];
const owner = await login('owner'), editor = await login('editor'), PIECE = 1 << 20;
async function upload(b) {
  const { j } = await api('POST', '/apk', owner, { size: b.length });
  for (let n = 0; n * PIECE < b.length; n++) assert.equal((await api('PUT', `/apk/${j.id}/${n}`, owner, b.subarray(n * PIECE, (n + 1) * PIECE))).s, 200);
  return api('POST', `/apk/${j.id}/finish`, owner);
}
const get = (path, headers = {}, method = 'GET') => fetch(base + path, { headers, method, redirect: 'manual' });
const text = async (path) => (await get(path)).text();

test('only the owner can touch the app file', async () => {
  for (const c of [editor, '']) for (const [m, p] of [['GET', '/apk'], ['POST', '/apk'], ['PUT', `/apk/${'a'.repeat(24)}/0`], ['POST', `/apk/${'a'.repeat(24)}/finish`], ['POST', `/apk/${'a'.repeat(24)}/live`], ['DELETE', `/apk/${'a'.repeat(24)}`]]) assert.equal((await api(m, p, c, m === 'GET' ? undefined : { size: 5, on: true })).s, c ? 403 : 401, `${m} ${p}`);
});
test('no foreign, debug, damaged or half file gets in', async () => {
  for (const [n, why] of [['other-key', /different key/], ['other-app', /somebody/], ['debug', /debug build/]]) { const r = await upload(apk(n)); assert.equal(r.s, 422); assert.match(r.j.error, why); }
  const b = apk('v1');
  for (const at of [50, 900000, b.length - 9000, b.length - 60]) { const x = Buffer.from(b); x[at] ^= 1; assert.equal((await upload(x)).s, 422, `byte ${at}`); }
  for (const x of [b.subarray(0, 1500000), Buffer.alloc(5000, 7), Buffer.from('PK\x03\x04')]) assert.equal((await upload(x)).s, 422);
  const { j } = await api('POST', '/apk', owner, { size: b.length });
  assert.equal((await api('PUT', `/apk/${j.id}/0`, owner, b.subarray(0, 100))).s, 400); assert.equal((await api('PUT', `/apk/${j.id}/9`, owner, b.subarray(0, PIECE))).s, 400);
  assert.equal((await api('POST', `/apk/${j.id}/finish`, owner)).s, 400); assert.equal((await api('POST', '/apk', owner, { size: 3e8 })).s, 413);
  await api('POST', '/apk', owner, { size: 9 }); assert.equal(await db.apkparts.countDocuments(), 0, 'nothing is left behind');
});
test('from the admin panel to the phone', async () => {
  assert.match(await text('/'), /opens here soon/); assert.equal((await get('/download/x.apk')).headers.get('location'), '/');
  const b = apk('v1'), up = await upload(b); assert.equal(up.s, 200, up.j.error); assert.deepEqual([up.j.version, up.j.code, up.j.live, up.j.sha256], ['1.0.0', 1, false, createHash('sha256').update(b).digest('hex')]);
  assert.match(await text('/'), /opens here soon/, 'an upload alone changes nothing'); assert.equal((await upload(b)).s, 409);
  assert.equal((await api('POST', `/apk/${up.j.id}/live`, owner, { on: true })).s, 200);
  for (const p of ['/', '/hinglish']) assert.match(await text(p), /href="\/download\/humdono-1\.0\.0\.apk"/);
  const v = await (await get('/api/v1/app')).json(); assert.equal(v.version, '1.0.0'); assert.ok(v.code > 0); assert.deepEqual(Object.keys(v), ['code', 'version'], 'nothing else is told');
  const url = '/download/humdono-1.0.0.apk', r = await get(url); assert.ok(Buffer.from(await r.arrayBuffer()).equals(b));
  assert.deepEqual([r.headers.get('content-type'), r.headers.get('content-length'), r.headers.get('content-disposition')], ['application/vnd.android.package-archive', String(b.length), 'attachment; filename="humdono-1.0.0.apk"']);
  const tag = r.headers.get('etag');
  for (const [range, a, z] of [['bytes=0-9', 0, 10], [`bytes=${PIECE - 3}-${PIECE + 3}`, PIECE - 3, PIECE + 4], [`bytes=${PIECE + 5}-`, PIECE + 5, b.length], ['bytes=-7', b.length - 7, b.length], ['bytes=5-99999999', 5, b.length]]) { const x = await get(url, { range, 'if-range': tag }); assert.equal(x.status, 206); assert.equal(x.headers.get('content-range'), `bytes ${a}-${z - 1}/${b.length}`); assert.ok(Buffer.from(await x.arrayBuffer()).equals(b.subarray(a, z)), range); }
  const whole = await get(url, { range: 'bytes=5-', 'if-range': '"old"' }); assert.equal(whole.status, 200); await whole.arrayBuffer();
  assert.equal((await get(url, { range: `bytes=${b.length}-` })).status, 416); assert.equal((await get(url, { 'if-none-match': tag })).status, 304);
  const h = await get(url, {}, 'HEAD'); assert.deepEqual([h.status, h.headers.get('content-length')], [200, String(b.length)]);

  const two = await upload(apk('v2')); assert.equal(two.s, 200, two.j.error); await api('POST', `/apk/${two.j.id}/live`, owner, { on: true });
  assert.equal((await get(url)).headers.get('location'), '/download/humdono-1.1.0.apk', 'an old link leads to the new version');
  const list = (await api('GET', '/apk', owner)).j.list; assert.deepEqual(list.map((x) => [x.version, x.live]), [['1.1.0', true], ['1.0.0', false]]); assert.ok(list[1].downloads >= 1);
  assert.equal((await api('DELETE', `/apk/${two.j.id}`, owner)).s, 409); assert.equal((await api('DELETE', `/apk/${up.j.id}`, owner)).s, 200);
  assert.equal(await db.apkparts.countDocuments({ apk: up.j.id }), 0);
  assert.equal((await api('POST', `/apk/${two.j.id}/live`, owner, { on: false })).s, 200); assert.match(await text('/'), /opens here soon/);
  assert.ok((await db.audit.find({ action: /app/ }).toArray()).length >= 5);
});
test('public pages delete nothing and a wrong address says so kindly', async () => {
  const p = await text('/delete-data'); assert.match(p, /kuch delete nahi karta/); assert.doesNotMatch(p, /<(form|button|script|input)/);
  assert.equal((await get('/delete-data', {}, 'DELETE')).status, 405); assert.equal((await get('/delete-data', {}, 'POST')).status, 405);
  const x = await get('/login', { accept: 'text/html' }); assert.equal(x.status, 404); assert.match(await x.text(), /There is no page here/);
  for (const n of ['chat.webp', 'baloo.woff2']) { const s = await get(`/site/${n}`); assert.equal(s.status, 200); assert.match(s.headers.get('content-type'), /^(image\/webp|font\/woff2)$/); }
});
