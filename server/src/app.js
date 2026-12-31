import { createServer } from 'node:http';
import { readFileSync, readdirSync } from 'node:fs';
import { createHmac, randomBytes, randomInt } from 'node:crypto';
import { KINDS, validate, publishProblems } from './schema.js';
import { inspect, ApkError } from './apk.js';
import { landing } from './site.js';
import { BULK_KINDS, template, readRows, learn } from './bulk.js';
import { sha, now, addUser, hashPassword, checkPassword, buildBundle, putItem, restoreItems, newTotp, totpCheck, KIND_LIST } from './db.js';

const DAY = 864e5, HOUR = 36e5;
const RELAY_TTL = 7 * DAY, RELAY_MAX = 60, RELAY_SIZE = 64 * 1024, BACKUP_SIZE = 4 * 1024 * 1024;
// A chat photo waits here, locked, until the other phone has taken it.
const BLOB_SIZE = 3 * 1024 * 1024, BLOB_TTL = 30 * DAY, PARTS_TOTAL = 400 * 1024 * 1024;
// The app file is kept in small pieces, so neither memory nor Nginx's upload
// limit has to grow for it.
const APK_PIECE = 1024 * 1024, APK_MAX = 250e6, APK_KEEP = 3, APK_STREAMS = 100;
// Someone who has not opened the app for a year is forgotten.
const PERSON_TTL = 365 * DAY;
const RANK = { viewer: 0, editor: 1, owner: 2 };
const EVENTS = { open: /^all$/, active_week: /^\d{4}-W\d{2}\|\d{1,3}$/, nudge_sent: /^[a-z0-9-]{1,40}$/, nudge_open: /^[a-z0-9-]{1,40}$/, task_done: /^[a-z0-9-]{1,40}$/ };

class Http extends Error { constructor(status, message, extra) { super(message); this.status = status; this.extra = extra; } }
const need = (ok, status, msg, extra) => { if (!ok) throw new Http(status, msg, extra); };
const today = () => new Date().toISOString().slice(0, 10);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

function limiter() {
  const m = new Map();
  setInterval(() => { const t = now(); for (const [k, v] of m) if (v.until < t) m.delete(k); }, 60e3).unref();
  return (key, max, windowMs) => {
    const t = now(); let v = m.get(key);
    if (!v || v.until < t) m.set(key, (v = { n: 0, until: t + windowMs }));
    need(++v.n <= max, 429, 'Too many tries. Please wait a while and try again.');
  };
}

export async function createApp(db, { trustProxy = false, secureCookie = true, androidCert = '', push = null, pingMs = 40e3 } = {}) {
  const limit = limiter();
  const file = (n) => readFileSync(new URL(`../admin/${n}`, import.meta.url));
  const statics = {
    '/admin/admin.js': ['text/javascript', file('admin.js')], '/admin/admin.css': ['text/css', file('admin.css')],
    '/site.css': ['text/css', file('site.css')], '/open.js': ['text/javascript', file('open.js')],
  };
  const TYPES = { webp: 'image/webp', woff2: 'font/woff2' };
  for (const n of readdirSync(new URL('../admin/site/', import.meta.url))) statics[`/site/${n}`] = [TYPES[n.split('.').pop()], file(`site/${n}`), 'public, max-age=86400'];
  const adminHtml = file('index.html');
  const audit = async (who, action, detail = '') => db.audit.insertOne({ _id: await db.next('audit'), at: now(), who, action, detail });
  const rows = (list, key = 'id') => list.map(({ _id, ...r }) => ({ [key]: _id, ...r }));
  let pub; // the published bundle; this process is the only one that changes it
  const setPub = (id, bundle) => { const b = JSON.parse(bundle); pub = { id, b, json: JSON.stringify({ version: id, ...b }) }; };
  const newest = await db.versions.findOne({}, { sort: { _id: -1 } }); setPub(newest._id, newest.bundle);
  const published = () => pub;
  const dropApks = async (q) => { const ids = (await db.apks.find(q, { projection: { _id: 1 } }).toArray()).map((x) => x._id); if (ids.length) { await db.apks.deleteMany({ _id: { $in: ids } }); await db.apkparts.deleteMany({ apk: { $in: ids } }); } return ids.length; };
  // What someone wrote stays, but no longer says who wrote it.
  const forget = async (q) => { const ids = (await db.people.find(q, { projection: { _id: 1 } }).toArray()).map((x) => x._id); if (ids.length) { await db.feedback.updateMany({ person: { $in: ids } }, { $unset: { person: '' } }); await db.people.deleteMany({ _id: { $in: ids } }); } return ids.length; };
  const sweep = () => Promise.all([
    db.relay.deleteMany({ at: { $lt: now() - RELAY_TTL } }), db.blobs.deleteMany({ at: { $lt: now() - BLOB_TTL } }), db.sessions.deleteMany({ expires_at: { $lt: now() } }), db.phones.deleteMany({ at: { $lt: now() - 90 * DAY } }), db.premium.deleteMany({ expires_at: { $lt: now() - 30 * DAY } }),
    forget({ seen: { $lt: now() - PERSON_TTL } }),
    dropApks({ ready: 0, at: { $lt: now() - 6 * HOUR } }),
  ]).catch((e) => console.error('sweep', e.message));
  await sweep(); const timer = setInterval(sweep, HOUR); timer.unref();

  const premiumExpiry = async (c) => {
    const t = /^Bearer ([\w-]{20,100})$/.exec(c.req.headers.authorization ?? '')?.[1];
    const e = t && (await db.premium.findOne({ _id: sha(t) }))?.expires_at;
    return e > now() ? e : 0;
  };
  const requirePremium = async (c) => need(published().b.config.premiumOpen || await premiumExpiry(c), 402, 'This is part of premium.');

  async function raw(req, max) {
    need(!(Number(req.headers['content-length']) > max), 413, 'That file is too big');
    const parts = []; let n = 0;
    for await (const p of req) { n += p.length; need(n <= max, 413, 'That file is too big'); parts.push(p); }
    return Buffer.concat(parts);
  }
  async function json(c, max = 200e3) {
    try { const v = JSON.parse((c.raw ?? await raw(c.req, max)).toString('utf8')); if (v && typeof v === 'object') return v; } catch (e) { if (e instanceof Http) throw e; }
    throw new Http(400, 'The request could not be read');
  }
  const str = (v, max, msg) => { need(typeof v === 'string' && v.trim() && v.length <= max, 400, msg); return v.trim(); };

  const routes = [];
  const on = (method, path, fn, role, max = 200e3) => routes.push({ method, re: new RegExp(`^${path.replace(/:(\w+)/g, '(?<$1>[^/]+)')}$`), fn, role, max });

  // ---------- public app API ----------
  on('GET', '/healthz', async () => { await db.mongo.command({ ping: 1 }); return { ok: true }; });
  on('GET', '/api/v1/content', (c) => {
    const p = published(), tag = `"${p.id}"`;
    c.res.setHeader('etag', tag); c.res.setHeader('cache-control', 'no-cache');
    if (c.req.headers['if-none-match']?.replace(/^W\//, '') === tag) { c.res.writeHead(304).end(); return; }
    c.res.setHeader('content-type', 'application/json'); c.res.end(p.json);
  });

  // Phones hold one quiet connection open and hear at once that something came.
  // Only a number is sent; a "~" in front means there is no news for a person.
  // Nginx drops a silent connection after 60 seconds, so a blank line goes first.
  const live = new Map(); let liveCount = 0;
  const tell = (b, line) => { for (const s of live.get(b) ?? []) s.write(line); };
  const pinger = setInterval(() => { for (const b of live.keys()) tell(b, '\n'); }, pingMs); pinger.unref();

  // A mailbox is read by one phone, so it has at most one push address.
  const wake = async (b, id) => {
    const t = push && (await db.phones.findOne({ _id: b }))?.token;
    if (t && await push.send(t, { n: String(id), b: b.slice(0, 16) }) === 'gone') await db.phones.deleteOne({ _id: b, token: t });
  };
  on('GET', '/api/v1/push', () => push ? push.config : { on: false });
  on('PUT', '/api/v1/relay/:box/push', async (c) => {
    limit(`pushreg:${c.ip}`, 6000, HOUR); limit(`pushregbox:${box(c)}`, 60, HOUR); need(push, 404, 'Push is not set up');
    const { token } = await json(c, 8e3); need(typeof token === 'string' && /^[\w:-]{20,4096}$/.test(token), 400, 'Invalid token');
    await db.phones.replaceOne({ _id: box(c) }, { token, at: now() }, { upsert: true }); return { ok: true };
  });
  on('DELETE', '/api/v1/relay/:box/push', async (c) => { await db.phones.deleteOne({ _id: box(c) }); return { ok: true }; });

  const box = (c) => { need(/^[a-f0-9]{64}$/.test(c.p.box), 400, 'Invalid mailbox'); return sha(c.p.box); };
  on('POST', '/api/v1/relay/:box', async (c) => {
    // Mobile networks put thousands of people behind one address, so the tight
    // limit is per mailbox and the one per address is only a backstop.
    limit(`relay:${c.ip}`, 6000, HOUR); limit(`relaybox:${box(c)}`, 1200, HOUR); await requirePremium(c);
    // Quiet: only a "got it" from the phone, nothing a person should be told about.
    const quiet = new URL(c.req.url, 'http://x').searchParams.has('quiet') ? 1 : 0;
    const b = box(c), body = await raw(c.req, RELAY_SIZE); need(body.length > 28, 400, 'Empty message');
    // Number and message go in together: a phone deletes "everything up to N",
    // so a lower number must never turn up after a higher one.
    const id = await db.lock('relay', async () => (await db.relay.insertOne({ _id: await db.next('relay'), box: b, body, at: now(), quiet })).insertedId);
    tell(b, `${quiet ? '~' : ''}${id}\n`);
    if (!quiet) wake(b, id).catch((e) => console.error('push', e.message));
    const extra = await db.relay.find({ box: b }, { projection: { _id: 1 } }).sort({ _id: -1 }).skip(RELAY_MAX).limit(1).next();
    if (extra) await db.relay.deleteMany({ box: b, _id: { $lte: extra._id } });
    c.res.statusCode = 201; return { ok: true };
  });
  const loud = async (b) => (await db.relay.findOne({ box: b, quiet: 0, at: { $gt: now() - RELAY_TTL } }, { sort: { _id: -1 }, projection: { _id: 1 } }))?._id ?? 0;
  on('GET', '/api/v1/relay/:box/live', async (c) => {
    limit(`live:${c.ip}`, 6000, HOUR); const b = box(c); limit(`livebox:${b}`, 600, HOUR);
    need(liveCount < 5000, 503, 'Busy. Please try again.');
    c.res.writeHead(200, { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store', 'x-accel-buffering': 'no' });
    const set = live.get(b) ?? new Set(); live.set(b, set); set.add(c.res); liveCount++;
    c.res.on('close', () => { set.delete(c.res); liveCount--; if (!set.size && live.get(b) === set) live.delete(b); });
    // A phone that changed networks leaves dead connections behind.
    if (set.size > 4) set.values().next().value.destroy();
    c.res.write(`${await loud(b)}\n`);
  });
  on('GET', '/api/v1/relay/:box', async (c) => {
    limit(`relayget:${c.ip}`, 12000, HOUR); limit(`relaygetbox:${box(c)}`, 2400, HOUR);
    // A phone in the background only asks whether something is waiting.
    if (new URL(c.req.url, 'http://x').searchParams.has('peek')) return { last: await loud(box(c)) };
    return { messages: (await db.relay.find({ box: box(c), at: { $gt: now() - RELAY_TTL } }).sort({ _id: 1 }).toArray()).map((r) => ({ id: r._id, body: r.body.toString('base64') })) };
  });
  // The phone confirms what it has opened and the server forgets it.
  on('DELETE', '/api/v1/relay/:box/:upto', async (c) => {
    need(/^\d{1,15}$/.test(c.p.upto), 400, 'Invalid id');
    await db.relay.deleteMany({ box: box(c), _id: { $lte: Number(c.p.upto) } }); return { ok: true };
  });

  // Only the two phones know the name, so the name is also the permission.
  const blob = (c) => { need(/^[a-f0-9]{64}$/.test(c.p.id), 400, 'Invalid photo'); return sha(c.p.id); };
  on('PUT', '/api/v1/blob/:id', async (c) => {
    limit(`blob:${c.ip}`, 3000, HOUR); await requirePremium(c);
    const body = await raw(c.req, BLOB_SIZE); need(body.length > 28, 400, 'Empty photo');
    // Sent again after a lost answer: the first one stays.
    await db.blobs.updateOne({ _id: blob(c) }, { $setOnInsert: { body, at: now() } }, { upsert: true }).catch((e) => { if (e.code !== 11000) throw e; });
    c.res.statusCode = 201; return { ok: true };
  });
  on('GET', '/api/v1/blob/:id', async (c) => {
    limit(`blobget:${c.ip}`, 12000, HOUR);
    const r = await db.blobs.findOne({ _id: blob(c) }); need(r, 404, 'This photo is no longer here');
    c.res.setHeader('content-type', 'application/octet-stream'); c.res.setHeader('cache-control', 'no-store'); c.res.end(r.body);
  });
  on('DELETE', '/api/v1/blob/:id', async (c) => { await db.blobs.deleteOne({ _id: blob(c) }); return { ok: true }; });

  const bid = (c) => { need(/^[A-Z2-9]{16}$/.test(c.p.id), 400, 'That backup ID is not right'); return sha(c.p.id); };
  const wtok = (c) => { const t = c.req.headers['x-write-token']; need(typeof t === 'string' && /^[a-f0-9]{64}$/.test(t), 401, 'This phone cannot change that backup'); return sha(t); };
  on('PUT', '/api/v1/backup/:id', async (c) => {
    limit(`backup:${c.ip}`, 2000, HOUR); limit(`backupid:${bid(c)}`, 30, HOUR); await requirePremium(c);
    const id = bid(c), w = wtok(c), old = await db.backups.findOne({ _id: id }, { projection: { write_hash: 1 } });
    need(!old || old.write_hash === w, 403, 'This phone cannot change that backup');
    const body = await raw(c.req, BACKUP_SIZE); need(body.length > 50, 400, 'The backup is empty');
    // The filter repeats the owner check: for someone else's backup it finds
    // nothing, tries to insert, and the taken _id stops it.
    await db.backups.updateOne({ _id: id, write_hash: w }, { $set: { body, updated_at: now() } }, { upsert: true })
      .catch((e) => { throw e.code === 11000 ? new Http(403, 'This phone cannot change that backup') : e; });
    return { ok: true, at: now() };
  });
  on('GET', '/api/v1/backup/:id', async (c) => {
    limit(`restore:${c.ip}`, 20, HOUR);
    const r = await db.backups.findOne({ _id: bid(c) }); need(r, 404, 'No backup found for this ID');
    c.res.setHeader('content-type', 'application/octet-stream'); c.res.setHeader('cache-control', 'no-store'); c.res.end(r.body);
  });
  on('DELETE', '/api/v1/backup/:id', async (c) => {
    const id = bid(c), r = await db.backups.deleteOne({ _id: id, write_hash: wtok(c) });
    if (r.deletedCount) await db.parts.deleteMany({ backup: id });
    return { ok: true };
  });

  // Photos and older messages of a backup go up once each, not every day.
  const owned = async (c) => { const id = bid(c); need(await db.backups.findOne({ _id: id, write_hash: wtok(c) }, { projection: { _id: 1 } }), 403, 'This phone cannot change that backup'); return id; };
  const part = (c) => { need(/^[a-f0-9]{32}$/.test(c.p.part), 400, 'Invalid part'); return c.p.part; };
  on('GET', '/api/v1/backup/:id/parts', async (c) => {
    limit(`parts:${c.ip}`, 2000, HOUR); const id = await owned(c);
    return { parts: (await db.parts.find({ backup: id }, { projection: { name: 1 } }).toArray()).map((x) => x.name), limit: PARTS_TOTAL };
  });
  on('PUT', '/api/v1/backup/:id/parts/:part', async (c) => {
    limit(`partput:${c.ip}`, 12000, HOUR); await requirePremium(c);
    const id = await owned(c), name = part(c), body = await raw(c.req, BLOB_SIZE); need(body.length > 28, 400, 'Empty part');
    // One at a time per backup, or two uploads could both slip under the limit.
    await db.lock(`parts:${id}`, async () => {
      const [t] = await db.parts.aggregate([{ $match: { backup: id, name: { $ne: name } } }, { $group: { _id: null, n: { $sum: '$size' } } }]).toArray();
      need((t?.n ?? 0) + body.length <= PARTS_TOTAL, 507, 'The backup is full');
      await db.parts.replaceOne({ _id: `${id}/${name}` }, { backup: id, name, size: body.length, body, at: now() }, { upsert: true });
    });
    return { ok: true };
  });
  on('GET', '/api/v1/backup/:id/parts/:part', async (c) => {
    limit(`partget:${c.ip}`, 12000, HOUR);
    const r = await db.parts.findOne({ _id: `${bid(c)}/${part(c)}` }); need(r, 404, 'Not in this backup');
    c.res.setHeader('content-type', 'application/octet-stream'); c.res.setHeader('cache-control', 'no-store'); c.res.end(r.body);
  });
  on('DELETE', '/api/v1/backup/:id/parts/:part', async (c) => { const id = await owned(c); await db.parts.deleteOne({ _id: `${id}/${part(c)}` }); return { ok: true }; });

  // Login. The password and the recovery code stay on the phone: what arrives
  // is made from them and opens nothing. `h` holds the backup key, locked by
  // each of the two, and `box` holds the backup's ID, locked by that key. So
  // this table does not say which backup belongs to an email.
  const mailOf = (v) => { const e = typeof v === 'string' ? v.trim().toLowerCase() : ''; need(e.length <= 254 && /^[^\s@<>"',;:()\\]+@[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(e), 400, 'That email does not look right'); return e; };
  const proof = (v) => { need(typeof v === 'string' && /^[a-f0-9]{64}$/.test(v), 400, 'Invalid request'); return sha(v); };
  const sealed = (v, max) => { need(typeof v === 'string' && v.length <= max && /^[\w-]+$/.test(v), 400, 'Invalid request'); return v; };
  const WRONG = 'Wrong email, password or recovery code.', QUARTER = 15 * 60e3;
  await db.counters.updateOne({ _id: 'salt' }, { $setOnInsert: { key: randomBytes(32).toString('hex') } }, { upsert: true });
  const saltKey = (await db.counters.findOne({ _id: 'salt' })).key;
  on('POST', '/api/v1/account/salt', async (c) => {
    limit(`salt:${c.ip}`, 60, QUARTER); const email = mailOf((await json(c, 4e3)).email), a = await db.accounts.findOne({ email });
    // An unknown email gets a steady made-up answer, so this tells nobody who has a login.
    return { salt: a?.h.salt ?? createHmac('sha256', saltKey).update(email).digest().subarray(0, 16).toString('base64url') };
  });
  on('POST', '/api/v1/account/login', async (c) => {
    limit(`enter:${c.ip}`, 30, QUARTER); const b = await json(c, 4e3); let a;
    if (b.code) a = await db.accounts.findOne({ code: proof(b.code) });
    else { const email = mailOf(b.email), pass = proof(b.pass); limit(`enter:${email}`, 15, QUARTER); a = await db.accounts.findOne({ email, pass }); }
    need(a, 401, WRONG); return { email: a.email, h: a.h, box: a.box };
  });
  on('PUT', '/api/v1/account', async (c) => {
    limit(`account:${c.ip}`, 20, HOUR); const id = wtok(c), b = await json(c, 4e3), old = await db.accounts.findOne({ _id: id }); if (!old) await requirePremium(c);
    need(b.h && typeof b.h === 'object' && b.h.v === 1, 400, 'Invalid request');
    const doc = { email: mailOf(b.email), pass: proof(b.pass), code: proof(b.code), h: { v: 1, salt: sealed(b.h.salt, 40), pw: sealed(b.h.pw, 200), rc: sealed(b.h.rc, 200) }, box: sealed(b.box, 600), seen: now() };
    await db.accounts.updateOne({ _id: id }, { $set: doc, $setOnInsert: { at: now() } }, { upsert: true }).catch((e) => { throw e.code === 11000 ? new Http(409, 'This email already has a login. Log in with it, or use another email.') : e; });
    return { ok: true };
  });
  // With each backup. "404" tells the app that this login is gone.
  on('GET', '/api/v1/account', async (c) => { limit(`accountget:${c.ip}`, 3000, HOUR); const a = await db.accounts.findOneAndUpdate({ _id: wtok(c) }, { $set: { seen: now() } }); need(a, 404, 'This login is no longer here'); return { email: a.email }; });
  on('DELETE', '/api/v1/account', async (c) => { limit(`account:${c.ip}`, 20, HOUR); await db.accounts.deleteOne({ _id: wtok(c) }); return { ok: true }; });

  on('POST', '/api/v1/premium/redeem', async (c) => {
    limit(`redeem:${c.ip}`, 10, HOUR);
    const code = str((await json(c)).code, 40, 'Enter the code').toUpperCase().replace(/[^A-Z0-9]/g, '');
    const token = randomBytes(32).toString('base64url');
    const r = await db.codes.findOneAndUpdate({ _id: code, uses_left: { $gt: 0 } }, { $inc: { uses_left: -1 } }); need(r, 404, 'That code did not work. Please check it.');
    const e = now() + r.days * DAY; await db.premium.insertOne({ _id: sha(token), expires_at: e });
    return { token, expiresAt: e };
  });
  on('GET', '/api/v1/premium', async (c) => ({ expiresAt: await premiumExpiry(c) }));

  // Only running totals are stored: no ids, no IP, no per-person rows.
  on('POST', '/api/v1/stats', async (c) => {
    limit(`stats:${c.ip}`, 60, HOUR);
    const { events } = await json(c, 20e3); need(Array.isArray(events) && events.length <= 100, 400, 'Invalid events');
    const ok = events.filter((e) => e && typeof e.e === 'string' && typeof e.k === 'string' && Object.hasOwn(EVENTS, e.e) && EVENTS[e.e].test(e.k) && Number.isInteger(e.n) && e.n > 0 && e.n <= 100);
    const day = today();
    if (ok.length) await db.stats.bulkWrite(ok.map((e) => ({ updateOne: { filter: { _id: `${day}/${e.e}/${e.k}` }, update: { $set: { day, event: e.e, key: e.k }, $inc: { n: e.n } }, upsert: true } })));
    return { ok: true, saved: ok.length };
  });
  // ---------- people who gave us their email, only so that we can help ----------
  // Never tied to mailboxes, photos or backups: those stay nameless.
  const personId = (k) => { need(typeof k === 'string' && /^[a-f0-9]{64}$/.test(k), 400, 'Invalid user'); return sha(k); };
  const about = (b) => ({ build: String(b.build ?? '').slice(0, 40), phone: String(b.phone ?? '').replace(/[^\x20-\x7e]/g, '').slice(0, 80), lang: b.lang === 'hg' ? 'hg' : 'en' });
  on('PUT', '/api/v1/person/:key', async (c) => {
    limit(`person:${c.ip}`, 60, HOUR); const id = personId(c.p.key); limit(`personid:${id}`, 20, HOUR);
    const b = await json(c, 4e3), email = str(b.email, 254, 'Enter your email').toLowerCase(); need(/^[^\s@<>"',;:()\\]+@[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(email), 400, 'That email does not look right');
    await db.people.updateOne({ _id: id }, { $set: { email, ...about(b), seen: now() }, $setOnInsert: { at: now(), blocked: 0, note: '' } }, { upsert: true }); return { ok: true };
  });
  // Once a day. "404" tells the app that we no longer know this person.
  on('POST', '/api/v1/person/:key', async (c) => {
    limit(`personseen:${c.ip}`, 3000, HOUR); const r = await db.people.updateOne({ _id: personId(c.p.key) }, { $set: { ...about(await json(c, 4e3)), seen: now() } });
    need(r.matchedCount, 404, 'Unknown user'); return { ok: true };
  });
  on('DELETE', '/api/v1/person/:key', async (c) => { limit(`person:${c.ip}`, 60, HOUR); await forget({ _id: personId(c.p.key) }); return { ok: true }; });
  on('POST', '/api/v1/feedback', async (c) => {
    limit(`fb:${c.ip}`, 10, HOUR); const b = await json(c, 10e3);
    const text = str(b.text, 2000, 'Write something (up to 2000 characters)');
    const who = b.person ? await db.people.findOne({ _id: personId(b.person) }) : null; need(!who?.blocked, 403, 'We are not taking more feedback from this email.');
    await db.feedback.insertOne({ _id: await db.next('feedback'), ...(who && { person: who._id }), phone: about(b).phone, at: now(), kind: ['bug', 'idea', 'other'].includes(b.kind) ? b.kind : 'other', text, build: String(b.build ?? '').slice(0, 40), done: 0 });
    c.res.statusCode = 201; return { ok: true };
  });

  // ---------- public pages ----------
  const html = (c, { title, lang = 'en', head = '', cls = '', body }) => {
    c.res.setHeader('content-type', 'text/html; charset=utf-8'); c.res.setHeader('cache-control', 'no-cache');
    c.res.end(`<!doctype html><html lang="${lang}"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(title)}</title><link rel="stylesheet" href="/site.css">${head}<body${cls && ` class="${cls}"`}>${body}</html>`);
  };
  const page = (c, title, body, script = '') => html(c, { title, body: `<main class="text"><a class="brand" href="/">Humdono</a>${body}</main>${script}` });
  for (const id of ['privacy', 'terms', 'delete-data']) on('GET', `/${id}`, (c) => {
    const p = published().b.page.find((x) => x.id === id);
    const part = (l) => `<section lang="${l === 'hi' ? 'hi' : 'hi-Latn'}"><h1>${esc(p.title[l])}</h1>${p.body[l].split(/\n\n+/).map((s) => { const [, top, rest] = /^([^\n.।]{2,60})\n([^]+)$/.exec(s) ?? [, '', s]; return `${top && `<h2>${esc(top)}</h2>`}<p>${esc(rest).replace(/\n/g, '<br>')}</p>`; }).join('')}</section>`;
    page(c, p.title.hg, part('hg') + '<hr>' + part('hi') + '<p><a href="/">Humdono home page</a></p>');
  });
  const apkLive = async () => { const id = (await db.counters.findOne({ _id: 'apk' }))?.live; return id ? db.apks.findOne({ _id: id, ready: 1 }) : null; };
  const apkName = (a) => `humdono-${a.version}.apk`;
  for (const [path, hinglish] of [['/', false], ['/hinglish', true]]) on('GET', path, async (c) => { const a = await apkLive(); html(c, landing(hinglish, a && { ...a, href: `/download/${apkName(a)}` })); });

  let streams = 0;
  // The app asks once a day whether the website has a newer one.
  on('GET', '/api/v1/app', async (c) => { limit(`app:${c.ip}`, 6000, HOUR); const a = await apkLive(); return a ? { code: a.code, version: a.version } : {}; });
  on('GET', '/download/:file', async (c) => {
    limit(`apk:${c.ip}`, 300, HOUR);
    const a = await apkLive(); if (!a) { c.res.writeHead(302, { location: '/' }).end(); return; }
    // An old link leads to the newest version.
    if (c.p.file !== apkName(a)) { c.res.writeHead(302, { location: `/download/${apkName(a)}`, 'cache-control': 'no-store' }).end(); return; }
    const { res, req } = c, tag = `"${a.sha256}"`; let from = 0, to = a.size - 1;
    for (const [k, v] of Object.entries({ 'content-type': 'application/vnd.android.package-archive', 'content-disposition': `attachment; filename="${apkName(a)}"`, 'cache-control': 'no-cache', 'accept-ranges': 'bytes', etag: tag })) res.setHeader(k, v);
    if (req.headers['if-none-match']?.replace(/^W\//, '') === tag) { res.writeHead(304).end(); return; }
    // A phone that lost its connection asks only for the rest.
    const r = /^bytes=(\d{0,12})-(\d{0,12})$/.exec(req.headers.range ?? '');
    if (r && (r[1] || r[2]) && (!req.headers['if-range'] || req.headers['if-range'] === tag)) {
      if (r[1]) { from = Number(r[1]); if (r[2]) to = Math.min(to, Number(r[2])); } else from = Math.max(0, a.size - Number(r[2]));
      if (from > to) { res.writeHead(416, { 'content-range': `bytes */${a.size}` }).end(); return; }
      res.statusCode = 206; res.setHeader('content-range', `bytes ${from}-${to}/${a.size}`);
    }
    if (req.method !== 'HEAD' && streams >= APK_STREAMS) { for (const k of res.getHeaderNames()) if (/^(content-|etag|accept)/.test(k) && k !== 'content-security-policy') res.removeHeader(k); throw new Http(503, 'Many people are downloading right now. Please try again in a few minutes.'); }
    res.setHeader('content-length', to - from + 1);
    if (req.method === 'HEAD') { res.end(); return; }
    streams++; res.setTimeout(90e3, () => res.destroy());
    try {
      if (!from) await db.apks.updateOne({ _id: a._id }, { $inc: { downloads: 1 } });
      for (let n = Math.floor(from / APK_PIECE); n * APK_PIECE <= to && !res.destroyed; n++) {
        const p = await db.apkparts.findOne({ apk: a._id, n }); if (!p) return void res.destroy();
        if (!res.write(p.body.subarray(Math.max(0, from - n * APK_PIECE), to + 1 - n * APK_PIECE))) await new Promise((ok) => { const go = () => { res.off('drain', go); res.off('close', go); ok(); }; res.on('drain', go); res.on('close', go); if (res.destroyed) go(); });
      }
      res.end();
    } finally { streams--; }
  });
  // The locked update sits after "#", which browsers never send to a server.
  on('GET', '/u', (c) => page(c, 'Humdono update', `<h1>An update from your partner</h1><p>It is locked. Only the Humdono app on your phone can open it.</p><p><a class="btn" id="go" href="#">Open in the app</a></p>`, '<script src="/open.js"></script>'));
  // An invitation. The secret sits after "#", so it stays on the two phones.
  on('GET', '/j', (c) => page(c, 'Humdono invitation', `<h1>Your partner is inviting you</h1><p>Open this in the Humdono app and you two are connected.</p><p><a class="btn" id="go" href="#">Open in Humdono</a></p><p>Nothing happened? <a href="/#download" target="_blank" rel="noopener">Install Humdono first</a>, then come back and tap this button again.</p>`, '<script src="/open.js"></script>'));
  // Lets Android open our links straight in the app, without a browser in between.
  if (androidCert) on('GET', '/.well-known/assetlinks.json', () => [{ relation: ['delegate_permission/common.handle_all_urls'], target: { namespace: 'android_app', package_name: 'app.humdono.care', sha256_cert_fingerprints: androidCert.split(',').map((x) => x.trim()) } }]);
  on('GET', '/admin', (c) => { c.res.setHeader('content-type', 'text/html; charset=utf-8'); c.res.end(adminHtml); });

  // ---------- admin ----------
  const A = '/admin/api';
  const cookie = (v, age) => `hd_admin=${v}; Path=/admin; HttpOnly; SameSite=Strict; Max-Age=${age}${secureCookie ? '; Secure' : ''}`;
  const sid = (req) => /(?:^|;\s*)hd_admin=([\w-]{43})/.exec(req.headers.cookie ?? '')?.[1];
  const userOf = async (req) => {
    const s = sid(req), row = s && await db.sessions.findOne({ _id: sha(s), expires_at: { $gt: now() } });
    const u = row && await db.users.findOne({ _id: row.user_id, active: 1 });
    return u && { id: u._id, email: u.email, role: u.role };
  };
  const me = (c) => db.users.findOne({ _id: c.user.id });
  const dummy = hashPassword(randomBytes(12).toString('hex'));

  on('POST', `${A}/login`, async (c) => {
    const b = await json(c), email = str(b.email, 200, 'Enter an email').toLowerCase(), pw = str(b.password, 200, 'Enter a password');
    limit(`login:${c.ip}`, 10, 15 * 60e3); limit(`login:${email}`, 20, 15 * 60e3);
    const u = await db.users.findOne({ email, active: 1 });
    const ok = checkPassword(pw, u?.pass ?? dummy);
    need(u && ok, 401, 'Wrong email or password');
    if (u.totp) {
      need(b.code, 401, 'Enter your 2-step code', { needCode: true });
      const step = totpCheck(u.totp, b.code, u.totp_step); need(step, 401, 'The code is wrong or has expired', { needCode: true });
      // Two logins with the same code at the same moment: only one gets in.
      const r = await db.users.updateOne({ _id: u._id, totp_step: u.totp_step }, { $set: { totp_step: step } }); need(r.modifiedCount, 401, 'The code is wrong or has expired', { needCode: true });
    }
    const s = randomBytes(32).toString('base64url');
    await db.sessions.insertOne({ _id: sha(s), user_id: u._id, expires_at: now() + 12 * HOUR });
    c.res.setHeader('set-cookie', cookie(s, 43200)); await audit(email, 'login');
    return { email, role: u.role };
  });
  on('POST', `${A}/logout`, async (c) => { await db.sessions.deleteOne({ _id: sha(sid(c.req)) }); c.res.setHeader('set-cookie', cookie('', 0)); return { ok: true }; }, 'viewer');
  on('GET', `${A}/me`, (c) => ({ email: c.user.email, role: c.user.role, kinds: KINDS, bulk: BULK_KINDS }), 'viewer');
  on('POST', `${A}/password`, async (c) => {
    const b = await json(c), u = await me(c);
    limit(`pw:${c.user.id}`, 10, HOUR);
    need(checkPassword(str(b.old, 200, 'Enter your current password'), u.pass), 403, 'Your current password is wrong');
    need(str(b.new, 200, 'Enter a new password').length >= 12, 400, 'The new password needs at least 12 characters');
    await db.users.updateOne({ _id: c.user.id }, { $set: { pass: hashPassword(b.new.trim()) } });
    await db.sessions.deleteMany({ user_id: c.user.id, _id: { $ne: sha(sid(c.req)) } });
    await audit(c.user.email, 'password changed'); return { ok: true };
  }, 'viewer');

  // The secret is only saved once a code from it has been typed back.
  const pending = new Map();
  on('GET', `${A}/2fa`, async (c) => ({ on: !!(await me(c)).totp }), 'viewer');
  on('POST', `${A}/2fa/start`, async (c) => {
    limit(`pw:${c.user.id}`, 10, HOUR);
    const u = await me(c); need(!u.totp, 400, '2-step login is already on');
    need(checkPassword(str((await json(c)).password, 200, 'Enter a password'), u.pass), 403, 'Wrong password');
    const secret = newTotp(); pending.set(c.user.id, secret);
    return { secret, link: `otpauth://totp/Humdono:${encodeURIComponent(c.user.email)}?secret=${secret}&issuer=Humdono` };
  }, 'viewer');
  on('POST', `${A}/2fa/enable`, async (c) => {
    limit(`2fa:${c.user.id}`, 10, HOUR);
    const s = pending.get(c.user.id); need(s, 400, 'Start the setup first');
    const step = totpCheck(s, (await json(c)).code); need(step, 400, 'Wrong code. Is the time on your phone correct?');
    await db.users.updateOne({ _id: c.user.id }, { $set: { totp: s, totp_step: step } }); pending.delete(c.user.id);
    await audit(c.user.email, '2-step login on'); return { ok: true };
  }, 'viewer');
  on('POST', `${A}/2fa/disable`, async (c) => {
    limit(`pw:${c.user.id}`, 10, HOUR);
    need(checkPassword(str((await json(c)).password, 200, 'Enter a password'), (await me(c)).pass), 403, 'Wrong password');
    await db.users.updateOne({ _id: c.user.id }, { $set: { totp: null, totp_step: 0 } }); await audit(c.user.email, '2-step login off'); return { ok: true };
  }, 'viewer');

  const kindOf = (c) => { need(Object.hasOwn(KINDS, c.p.kind), 404, 'No such content type'); return c.p.kind; };
  on('GET', `${A}/items/:kind`, (c) => db.items.find({ kind: kindOf(c) }, { projection: { _id: 0, kind: 0 } }).sort({ id: 1 }).toArray(), 'viewer');
  on('PUT', `${A}/items/:kind/:id`, async (c) => {
    const kind = kindOf(c), { id } = c.p, b = await json(c);
    need(/^[a-z0-9][a-z0-9-]{0,39}$/.test(id), 400, 'IDs can only use a-z, 0-9 and -');
    const old = await db.items.findOne({ _id: `${kind}/${id}` });
    need(!KINDS[kind].fixed || old, 400, 'New items cannot be added here');
    need(!(b.create && old), 409, 'An item with this ID already exists');
    need(b.create || !old || b.base === old.updated_at, 409, 'Someone else changed this in the meantime. Refresh the page and try again.');
    need(['live', 'draft'].includes(b.status), 400, 'Choose a status');
    const v = validate(kind, b.data); need(!v.errors.length, 422, v.errors.join('\n'));
    const at = now();
    await db.items.bulkWrite([putItem(kind, id, KINDS[kind].fixed ? 'live' : b.status, v.data, c.user.email, at)]);
    await audit(c.user.email, old ? 'changed' : 'added', `${KINDS[kind].label}: ${id}`);
    return { ok: true, warnings: v.warnings, updated_at: at };
  }, 'editor');
  on('DELETE', `${A}/items/:kind/:id`, async (c) => {
    const kind = kindOf(c); need(!KINDS[kind].fixed, 400, 'This item cannot be deleted');
    need((await db.items.deleteOne({ _id: `${kind}/${c.p.id}` })).deletedCount, 404, 'Item not found');
    await audit(c.user.email, 'deleted', `${KINDS[kind].label}: ${c.p.id}`); return { ok: true };
  }, 'editor');

  on('GET', `${A}/export`, async () => ({ humdono: 'content', items: await db.items.find({}, { projection: { _id: 0, kind: 1, id: 1, status: 1, data: 1 } }).sort({ kind: 1, id: 1 }).toArray() }), 'editor');
  // All or nothing: one bad item stops the whole file. Publishing stays a separate step.
  on('POST', `${A}/import`, async (c) => {
    const b = await json(c, 3e6); need(b.humdono === 'content' && Array.isArray(b.items) && b.items.length <= 5000, 400, 'This is not a Humdono content file');
    const good = [], bad = [], have = new Set((await db.items.find({}, { projection: { _id: 1 } }).toArray()).map((x) => x._id));
    for (const x of b.items) {
      const kind = String(x?.kind), id = String(x?.id), v = Object.hasOwn(KINDS, kind) ? validate(kind, x.data) : { errors: ['unknown type'] };
      if (!/^[a-z0-9][a-z0-9-]{0,39}$/.test(id)) v.errors.push('invalid ID');
      else if (KINDS[kind]?.fixed && !have.has(`${kind}/${id}`)) v.errors.push('new items cannot be added here');
      if (v.errors.length) bad.push(`${kind} ${id}: ${v.errors[0]}`); else good.push(putItem(kind, id, KINDS[kind].fixed || x.status === 'live' ? 'live' : 'draft', v.data, c.user.email));
    }
    need(!bad.length, 422, bad.slice(0, 10).join('\n'));
    if (good.length) await db.items.bulkWrite(good);
    await audit(c.user.email, 'import', `${good.length} items`); return { count: good.length };
  }, 'owner', 3e6);

  // Many at once from a sheet. Checking and saving read the same file, so what
  // is saved is what was shown, and a wrong row never stops the right ones.
  const bulkKind = (c) => { need(BULK_KINDS.includes(c.p.kind), 404, 'This list has no template'); return c.p.kind; };
  const bulkRows = async (kind, b) => {
    const file = Buffer.from(str(b.file, 4e6, 'Choose a file first'), 'base64'); need(file.length > 0, 400, 'This file is empty');
    const all = await db.items.find({}).toArray(), r = readRows(kind, file, all.filter((x) => x.kind === kind), learn(all.flatMap((x) => Object.values(x.data).filter((v) => typeof v?.hi === 'string')))); need(!r.error, 422, r.error); return r.rows;
  };
  on('GET', `${A}/bulk/:kind`, (c) => {
    const kind = bulkKind(c), b = template(kind);
    c.res.writeHead(200, { 'content-type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'content-disposition': `attachment; filename="humdono-${kind}.xlsx"`, 'content-length': b.length }).end(b);
  }, 'editor');
  on('POST', `${A}/bulk/:kind/check`, async (c) => { const rows = await bulkRows(bulkKind(c), await json(c, 4e6)); return { rows: rows.map(({ data, ...r }) => r) }; }, 'editor', 4e6);
  on('POST', `${A}/bulk/:kind/save`, async (c) => {
    const kind = bulkKind(c), b = await json(c, 4e6); need(['live', 'draft'].includes(b.status), 400, 'Choose a status');
    const ok = (await bulkRows(kind, b)).filter((r) => r.state === 'ok'); need(ok.length, 422, 'There is nothing new to add in this file');
    const at = now();
    await db.items.bulkWrite(ok.map((r) => putItem(kind, r.id, b.status, r.data, c.user.email, at)));
    await audit(c.user.email, 'added from a sheet', `${KINDS[kind].label}: ${ok.length}`); return { count: ok.length };
  }, 'editor', 4e6);

  // Key order must not count as a change.
  const same = (x) => JSON.stringify(x, (_, v) => v && typeof v === 'object' && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort(([m], [n]) => (m < n ? -1 : 1))) : v);
  const diff = async () => {
    const a = published().b, b = await buildBundle(db), out = [];
    for (const k of KIND_LIST) {
      const A1 = new Map((a[k] ?? []).map((x) => [x.id, same(x)])), B1 = new Map(b[k].map((x) => [x.id, same(x)]));
      for (const [id, v] of B1) if (!A1.has(id)) out.push({ kind: k, id, change: 'new' }); else if (A1.get(id) !== v) out.push({ kind: k, id, change: 'changed' });
      for (const id of A1.keys()) if (!B1.has(id)) out.push({ kind: k, id, change: 'removed' });
    }
    if (same(a.config) !== same(b.config)) out.push({ kind: 'config', id: 'app', change: 'changed' });
    return { changes: out, problems: publishProblems(b), bundle: b };
  };
  on('GET', `${A}/publish`, async () => { const { bundle, ...d } = await diff(); return { ...d, versions: rows(await db.versions.find({}, { projection: { bundle: 0 } }).sort({ _id: -1 }).limit(30).toArray()) }; }, 'viewer');
  const addVersion = async (b, note, by) => { const id = await db.next('versions'), bundle = JSON.stringify(b); await db.versions.insertOne({ _id: id, bundle, note, by, at: now() }); setPub(id, bundle); return id; };
  on('POST', `${A}/publish`, async (c) => {
    const note = str((await json(c)).note, 200, 'Say what changed'), d = await diff();
    need(d.changes.length, 400, 'Nothing has changed'); need(!d.problems.length, 422, d.problems.join('\n'));
    const id = await addVersion(d.bundle, note, c.user.email); await audit(c.user.email, 'publish', `v${id}: ${note}`); return { version: id };
  }, 'owner');
  on('POST', `${A}/rollback/:id`, async (c) => {
    const v = await db.versions.findOne({ _id: Number(c.p.id) }); need(v, 404, 'Version not found');
    const b = JSON.parse(v.bundle); await restoreItems(db, b, c.user.email); const id = await addVersion(b, `Back to v${v._id}`, c.user.email);
    await audit(c.user.email, 'rollback', `v${v._id} → v${id}`); return { version: id };
  }, 'owner');

  on('GET', `${A}/dashboard`, async () => {
    const since = new Date(now() - 29 * DAY).toISOString().slice(0, 10), recent = { day: { $gte: since } };
    const group = (match, by) => db.stats.aggregate([{ $match: match }, { $group: { _id: by, n: { $sum: '$n' } } }, { $sort: { n: -1, _id: 1 } }]).toArray();
    const totals = Object.fromEntries((await group(recent, '$event')).map((r) => [r._id, r.n])), sum = (e) => totals[e] ?? 0;
    const perDay = (await group({ event: 'open', ...recent }, '$day')).map((r) => ({ day: r._id, n: r.n })).sort((a, b) => (a.day < b.day ? -1 : 1));
    const cohorts = {}; let installs = 0;
    for (const r of await group({ event: 'active_week' }, '$key')) { const [w, i] = r._id.split('|'); (cohorts[w] ??= {})[i] = r.n; if (i === '0') installs += r.n; }
    // Week 4 counts only installs old enough to have reached it.
    const retention = [0, 1, 2, 3, 4, 5, 6, 7, 8].map((i) => {
      let base = 0, kept = 0;
      for (const [w, c] of Object.entries(cohorts)) if (weeksSince(w) > i) { base += c[0] ?? 0; kept += c[i] ?? 0; }
      return { week: i, base, kept, pct: base ? Math.min(100, Math.round((kept / base) * 100)) : null };
    });
    const n = {};
    for (const { _id: r, n: k } of await group({ event: { $in: ['nudge_sent', 'nudge_open'] }, ...recent }, { event: '$event', key: '$key' })) (n[r.key] ??= { id: r.key, sent: 0, open: 0 })[r.event === 'nudge_sent' ? 'sent' : 'open'] = k;
    const titles = new Map(published().b.nudge.map((x) => [x.id, x.title.hg]));
    const size = await db.backups.aggregate([{ $group: { _id: null, n: { $sum: 1 }, bytes: { $sum: { $binarySize: '$body' } } } }]).next();
    return {
      since, version: published().id, premiumOpen: published().b.config.premiumOpen,
      opens: sum('open'), installs, tasksDone: sum('task_done'), perDay, retention,
      nudges: Object.values(n).map((x) => ({ ...x, title: titles.get(x.id) ?? x.id })).sort((a, b) => b.sent - a.sent),
      tasks: (await group({ event: 'task_done', ...recent }, '$key')).slice(0, 8).map((x) => ({ id: x._id, n: x.n, title: published().b.task.find((t) => t.id === x._id)?.title.hg ?? x._id })),
      premium: await db.premium.countDocuments({ expires_at: { $gt: now() } }), backups: size?.n ?? 0, backupBytes: size?.bytes ?? 0,
      relay: await db.relay.countDocuments(), feedback: await db.feedback.countDocuments({ done: 0 }),
      pending: (await diff()).changes.length,
    };
  }, 'viewer');

  on('GET', `${A}/codes`, async () => rows(await db.codes.find().sort({ created_at: -1 }).limit(500).toArray(), 'code'), 'owner');
  on('POST', `${A}/codes`, async (c) => {
    const b = await json(c), int = (v, lo, hi, m) => { need(Number.isInteger(v) && v >= lo && v <= hi, 400, m); return v; };
    const count = int(b.count, 1, 200, 'Codes: 1 to 200'), days = int(b.days, 1, 3660, 'Days: 1 to 3660'), uses = int(b.uses, 1, 10000, 'Uses: 1 to 10000');
    const abc = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789', made = [];
    for (let i = 0; i < count; i++) made.push(Array.from({ length: 12 }, () => abc[randomInt(abc.length)]).join(''));
    await db.codes.insertMany(made.map((code) => ({ _id: code, days, uses_left: uses, note: String(b.note ?? '').slice(0, 100), created_at: now() })));
    await audit(c.user.email, 'premium codes created', `${count} × ${days} days`); return { codes: made };
  }, 'owner');
  on('DELETE', `${A}/codes/:code`, async (c) => { await db.codes.deleteOne({ _id: c.p.code }); await audit(c.user.email, 'premium code deleted', c.p.code.slice(0, 4) + '…'); return { ok: true }; }, 'owner');

  // Emails are for owners. Others see only the short user code.
  const code = (id) => id.slice(0, 8).toUpperCase().replace(/(.{4})/, '$1-');
  on('GET', `${A}/feedback`, async (c) => {
    const list = await db.feedback.find().sort({ done: 1, _id: -1 }).limit(300).toArray(), who = new Map((await db.people.find({ _id: { $in: [...new Set(list.map((f) => f.person).filter(Boolean))] } }).toArray()).map((p) => [p._id, p]));
    return rows(list).map(({ person, ...f }) => ({ ...f, user: who.has(person) ? { code: code(person), ...(c.user.role === 'owner' && { id: person, email: who.get(person).email }) } : null }));
  }, 'viewer');
  const loginOf = (email) => db.accounts.findOne({ email }, { projection: { _id: 0, at: 1, seen: 1 } });
  const personRow = ({ _id, ...p }, n = 0, open = 0) => ({ id: _id, code: code(_id), ...p, feedback: n, open });
  on('GET', `${A}/people`, async (c) => {
    const u = new URL(c.req.url, 'http://x').searchParams, q = (u.get('q') ?? '').trim().toLowerCase().slice(0, 100), show = u.get('show') ?? 'all', f = {};
    if (q) { const safe = q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), hex = q.replace(/-/g, ''); f.$or = [{ email: { $regex: safe } }, ...(/^[a-f0-9]{1,64}$/.test(hex) ? [{ _id: { $regex: `^${hex}` } }] : [])]; }
    if (show === 'blocked') f.blocked = 1; if (show === 'month') f.seen = { $gte: now() - 30 * DAY }; if (show === 'open') f._id = { $in: await db.feedback.distinct('person', { done: 0, person: { $exists: true } }) };
    const list = await db.people.find(f).sort({ seen: -1 }).limit(200).toArray();
    const n = new Map((await db.feedback.aggregate([{ $match: { person: { $in: list.map((p) => p._id) } } }, { $group: { _id: '$person', n: { $sum: 1 }, open: { $sum: { $cond: [{ $eq: ['$done', 0] }, 1, 0] } } } }]).toArray()).map((x) => [x._id, x]));
    return { list: list.map((p) => personRow(p, n.get(p._id)?.n, n.get(p._id)?.open)), found: await db.people.countDocuments(f), total: await db.people.countDocuments(), logins: await db.accounts.countDocuments(), login: await loginOf(q) };
  }, 'owner');
  const person = async (c) => { need(/^[a-f0-9]{64}$/.test(c.p.id), 400, 'Invalid user'); const p = await db.people.findOne({ _id: c.p.id }); need(p, 404, 'This user is no longer here'); return p; };
  on('GET', `${A}/people/:id`, async (c) => { const p = await person(c), list = rows(await db.feedback.find({ person: p._id }, { projection: { person: 0 } }).sort({ _id: -1 }).limit(100).toArray()); return { ...personRow(p, list.length), list, login: await loginOf(p.email) }; }, 'owner');
  on('POST', `${A}/logins/remove`, async (c) => { need((await db.accounts.deleteOne({ email: mailOf((await json(c)).email) })).deletedCount, 404, 'This email has no login'); await audit(c.user.email, 'login removed'); return { ok: true }; }, 'owner');
  on('PUT', `${A}/people/:id`, async (c) => {
    const p = await person(c), b = await json(c); need(typeof b.blocked === 'boolean' && typeof b.note === 'string' && b.note.length <= 1000, 400, 'Invalid request');
    await db.people.updateOne({ _id: p._id }, { $set: { blocked: b.blocked ? 1 : 0, note: b.note.trim() } });
    if (!!p.blocked !== b.blocked) await audit(c.user.email, b.blocked ? 'user blocked' : 'user unblocked', code(p._id)); return { ok: true };
  }, 'owner');
  on('DELETE', `${A}/people/:id`, async (c) => { const p = await person(c); await forget({ _id: p._id }); await audit(c.user.email, 'user deleted', code(p._id)); return { ok: true }; }, 'owner');
  on('POST', `${A}/feedback/:id`, async (c) => { await db.feedback.updateOne({ _id: Number(c.p.id) }, { $set: { done: (await json(c)).done ? 1 : 0 } }); return { ok: true }; }, 'editor');
  on('DELETE', `${A}/feedback/:id`, async (c) => { await db.feedback.deleteOne({ _id: Number(c.p.id) }); await audit(c.user.email, 'feedback deleted', `#${c.p.id}`); return { ok: true }; }, 'editor');

  on('GET', `${A}/users`, async () => (await db.users.find().sort({ _id: 1 }).toArray()).map((u) => ({ id: u._id, email: u.email, role: u.role, active: u.active, created_at: u.created_at, twofa: u.totp ? 1 : 0 })), 'owner');
  on('POST', `${A}/users`, async (c) => {
    const b = await json(c), email = str(b.email, 200, 'Enter an email').toLowerCase();
    need(/^[^@\s]+@[^@\s]+$/.test(email), 400, 'That email is not valid'); need(typeof b.role === 'string' && Object.hasOwn(RANK, b.role), 400, 'Choose a role');
    need(typeof b.password === 'string' && b.password.trim().length >= 12, 400, 'The password needs at least 12 characters');
    need(!await db.users.findOne({ email }), 409, 'That email is already on the team');
    await addUser(db, email, b.password.trim(), b.role);
    await audit(c.user.email, 'team member added', `${email} (${b.role})`); return { ok: true };
  }, 'owner');
  on('PUT', `${A}/users/:id`, async (c) => {
    const b = await json(c), id = Number(c.p.id), u = await db.users.findOne({ _id: id }); need(u, 404, 'User not found');
    need(id !== c.user.id, 400, 'You cannot change your own role'); need(typeof b.role === 'string' && Object.hasOwn(RANK, b.role), 400, 'Choose a role');
    await db.users.updateOne({ _id: id }, { $set: { role: b.role, active: b.active ? 1 : 0, ...(b.reset2fa === true && { totp: null, totp_step: 0 }) } });
    if (b.reset2fa === true) await audit(c.user.email, '2-step login removed', u.email);
    if (!b.active) await db.sessions.deleteMany({ user_id: id });
    await audit(c.user.email, 'team member changed', `${u.email}: ${b.role}${b.active ? '' : ', blocked'}`); return { ok: true };
  }, 'owner');
  // ---------- the app file on the website ----------
  const apkId = (c) => { need(/^[a-f0-9]{24}$/.test(c.p.id), 400, 'Invalid file'); return c.p.id; };
  const apkRow = (a, live) => ({ id: a._id, version: a.version, code: a.code, size: a.size, sha256: a.sha256, at: a.at, by: a.by, downloads: a.downloads ?? 0, live: a._id === live });
  on('GET', `${A}/apk`, async () => { const live = (await apkLive())?._id; return { list: (await db.apks.find({ ready: 1 }).sort({ at: -1 }).toArray()).map((a) => apkRow(a, live)), piece: APK_PIECE, max: APK_MAX, keep: APK_KEEP }; }, 'owner');
  on('POST', `${A}/apk`, async (c) => {
    limit(`apkup:${c.user.id}`, 30, HOUR); const { size } = await json(c);
    need(Number.isInteger(size) && size > 0, 400, 'This file is empty'); need(size <= APK_MAX, 413, `This file is too big. The limit is ${APK_MAX / 1e6} MB.`);
    need(androidCert, 409, 'The server does not know the key of the app (ANDROID_CERT), so it cannot check the file.');
    await dropApks({ ready: 0, by: c.user.email }); const id = randomBytes(12).toString('hex');
    await db.apks.insertOne({ _id: id, ready: 0, size, by: c.user.email, at: now() }); return { id };
  }, 'owner');
  on('PUT', `${A}/apk/:id/:n`, async (c) => {
    const a = await db.apks.findOne({ _id: apkId(c), ready: 0, by: c.user.email }), n = Number(c.p.n); need(a, 404, 'This upload has ended. Please start again.');
    need(/^\d{1,4}$/.test(c.p.n) && n * APK_PIECE < a.size && c.raw.length === Math.min(APK_PIECE, a.size - n * APK_PIECE), 400, 'This part of the file does not fit. Please start again.');
    await db.apkparts.replaceOne({ apk: a._id, n }, { apk: a._id, n, body: c.raw }, { upsert: true }); return { ok: true };
  }, 'owner', APK_PIECE);
  on('POST', `${A}/apk/:id/finish`, async (c) => {
    const a = await db.apks.findOne({ _id: apkId(c), ready: 0, by: c.user.email }); need(a, 404, 'This upload has ended. Please start again.');
    need(await db.apkparts.countDocuments({ apk: a._id }) === Math.ceil(a.size / APK_PIECE), 400, 'Parts of the file are missing. Please upload it again.');
    let last = {}; const part = async (n) => { if (last.n !== n) last = { n, body: (await db.apkparts.findOne({ apk: a._id, n })).body }; return last.body; };
    const read = async (at, len) => {
      if (at < 0 || len < 0 || at + len > a.size) throw new ApkError('This file is damaged. Please upload it again.');
      const out = []; for (let p = at; p < at + len;) { const n = Math.floor(p / APK_PIECE), o = p - n * APK_PIECE, b = (await part(n)).subarray(o, o + at + len - p); out.push(b); p += b.length; } return Buffer.concat(out);
    };
    try {
      const x = await inspect(read, a.size, { certs: androidCert.split(',').map((s) => s.trim().toUpperCase()), pkg: 'app.humdono.care' });
      need(!await db.apks.findOne({ ready: 1, code: x.code }), 409, `Version ${x.version} (build ${x.code}) is already in the list. Raise the version in pubspec.yaml, or delete the old one first.`);
      await db.apks.updateOne({ _id: a._id }, { $set: { ready: 1, downloads: 0, at: now(), ...x } });
    } catch (e) {
      await dropApks({ _id: a._id });
      if (e instanceof Http) throw e; if (!(e instanceof ApkError)) console.error('apk', e.message);
      throw new Http(422, e instanceof ApkError ? e.message : 'This file is damaged. Please upload it again.');
    }
    const live = (await apkLive())?._id, row = await db.apks.findOne({ _id: a._id });
    const old = (await db.apks.find({ ready: 1, _id: { $nin: [a._id, live] } }).sort({ at: -1 }).toArray()).slice(Math.max(0, APK_KEEP - (live ? 2 : 1))); if (old.length) await dropApks({ _id: { $in: old.map((x) => x._id) } });
    await audit(c.user.email, 'app file uploaded', `${row.version} (build ${row.code})`); return apkRow(row, live);
  }, 'owner');
  on('POST', `${A}/apk/:id/live`, async (c) => {
    const a = await db.apks.findOne({ _id: apkId(c), ready: 1 }); need(a, 404, 'This version is no longer here'); const { on: show } = await json(c), live = (await apkLive())?._id;
    need(typeof show === 'boolean', 400, 'Invalid request'); need(show || a._id === live, 409, 'This version is not on the website');
    await db.counters.updateOne({ _id: 'apk' }, { $set: { live: show ? a._id : null } }, { upsert: true });
    await audit(c.user.email, show ? 'app put on the website' : 'app taken off the website', `${a.version} (build ${a.code})`); return { ok: true };
  }, 'owner');
  on('DELETE', `${A}/apk/:id`, async (c) => {
    const a = await db.apks.findOne({ _id: apkId(c), ready: 1 }); need(a, 404, 'This version is no longer here'); need((await apkLive())?._id !== a._id, 409, 'This version is on the website. Take it off first.');
    await dropApks({ _id: a._id }); await audit(c.user.email, 'app file deleted', `${a.version} (build ${a.code})`); return { ok: true };
  }, 'owner');
  on('GET', `${A}/audit`, async () => rows(await db.audit.find().sort({ _id: -1 }).limit(300).toArray()), 'owner');

  // ---------- plumbing ----------
  const server = createServer(async (req, res) => {
    const c = { req, res, ip: (trustProxy && req.headers['x-forwarded-for']?.split(',').at(-1).trim()) || req.socket.remoteAddress };
    res.setHeader('x-content-type-options', 'nosniff'); res.setHeader('referrer-policy', 'no-referrer'); res.setHeader('x-frame-options', 'DENY');
    res.setHeader('content-security-policy', "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; font-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'");
    if (secureCookie) res.setHeader('strict-transport-security', 'max-age=31536000');
    try {
      const path = new URL(req.url, 'http://x').pathname;
      const isApi = path.startsWith('/api/v1/');
      if (isApi) { // public, cookie-free API
        res.setHeader('access-control-allow-origin', '*');
        if (req.method === 'OPTIONS') { res.setHeader('access-control-allow-methods', 'GET,POST,PUT,DELETE'); res.setHeader('access-control-allow-headers', 'authorization,content-type,x-write-token,if-none-match'); return res.writeHead(204).end(); }
      }
      const get = req.method === 'GET' || req.method === 'HEAD';
      if (get && Object.hasOwn(statics, path)) { const [type, , keep] = statics[path]; res.setHeader('content-type', type.startsWith('text/') ? `${type}; charset=utf-8` : type); res.setHeader('cache-control', keep ?? 'no-cache'); return res.end(statics[path][1]); }
      const hits = routes.map((r) => [r, r.re.exec(path)]).filter((x) => x[1]);
      const hit = hits.find(([r]) => r.method === req.method || (req.method === 'HEAD' && r.method === 'GET' && !isApi && !r.role));
      need(hit, hits.length ? 405 : 404, 'Page not found');
      const [r, m] = hit; c.p = m.groups ?? {};
      if (path.startsWith(A)) {
        res.setHeader('cache-control', 'no-store');
        need(req.method === 'GET' || req.headers['x-humdono'] === '1', 403, 'Request blocked');
      }
      if (r.role) { c.user = await userOf(req); need(c.user, 401, 'Please log in first'); need(RANK[c.user.role] >= RANK[r.role], 403, 'Your role does not allow this'); }
      // Admin changes run one at a time. The body is read first, so that a slow
      // connection cannot hold the others up.
      const change = r.role && req.method !== 'GET';
      if (change) c.raw = await raw(req, r.max);
      const out = await (change ? db.lock('admin', () => r.fn(c)) : r.fn(c));
      if (out !== undefined && !res.writableEnded) { res.setHeader('content-type', 'application/json'); res.end(JSON.stringify(out)); }
    } catch (e) {
      if (!(e instanceof Http)) console.error(e);
      if (res.headersSent) return res.end();
      res.statusCode = e instanceof Http ? e.status : 500;
      const at = req.url.split('?')[0];
      if (req.headers.accept?.includes('text/html') && !/^\/(admin\/api|api)\//.test(at)) return page(c, 'Humdono', `<h1>${res.statusCode === 404 ? 'There is no page here' : 'That did not work'}</h1><p>${res.statusCode === 404 ? 'The address may have a typing mistake.' : esc(e instanceof Http ? e.message : 'Please try again in a while.')}</p><p><a href="/">Go to the home page</a></p>`);
      res.setHeader('content-type', 'application/json');
      if (res.statusCode === 413) res.setHeader('connection', 'close');
      res.end(JSON.stringify({ ...(e instanceof Http && e.extra), error: e instanceof Http ? e.message : 'The server had a problem. Please try again in a while.' }));
    }
  });
  server.requestTimeout = 60e3;
  server.on('close', () => { clearInterval(timer); clearInterval(pinger); });
  server.endLive = () => { for (const set of live.values()) for (const s of set) s.end(); };
  return server;
}

export function isoWeek(d) {
  const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7));
  return `${t.getUTCFullYear()}-W${String(Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / DAY + 1) / 7)).padStart(2, '0')}`;
}
// Whole weeks since the Monday that started ISO week "2026-W07".
export function weeksSince(w, at = now()) {
  const [y, n] = w.split('-W').map(Number), jan4 = new Date(Date.UTC(y, 0, 4));
  const mon = jan4 - ((jan4.getUTCDay() || 7) - 1) * DAY + (n - 1) * 7 * DAY;
  return Math.floor((at - mon) / (7 * DAY));
}
