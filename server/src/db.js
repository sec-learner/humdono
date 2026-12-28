import { MongoClient } from 'mongodb';
import { readFileSync } from 'node:fs';
import { randomBytes, scryptSync, timingSafeEqual, createHash, createHmac } from 'node:crypto';

export const sha = (s) => createHash('sha256').update(s).digest('hex');
export const now = () => Date.now();

export function hashPassword(pw) {
  const salt = randomBytes(16);
  return `${salt.toString('base64')}:${scryptSync(pw, salt, 32, { N: 32768, r: 8, p: 1, maxmem: 1 << 26 }).toString('base64')}`;
}
export function checkPassword(pw, stored) {
  const [s, h] = stored.split(':');
  return timingSafeEqual(Buffer.from(h, 'base64'), scryptSync(pw, Buffer.from(s, 'base64'), 32, { N: 32768, r: 8, p: 1, maxmem: 1 << 26 }));
}

const COLLECTIONS = ['users', 'sessions', 'items', 'versions', 'audit', 'codes', 'premium', 'relay', 'phones', 'blobs', 'backups', 'parts', 'stats', 'feedback', 'counters', 'apks', 'apkparts', 'people', 'accounts'];

export async function openDb(url, name) {
  const client = await new MongoClient(url, { promoteBuffers: true, serverSelectionTimeoutMS: 8000, writeConcern: { w: 1, journal: true } }).connect();
  const m = client.db(name), db = { mongo: m, close: () => client.close() };
  for (const c of COLLECTIONS) db[c] = m.collection(c);
  // Whole numbers that only go up. Phones remember the last relay id they saw.
  db.next = async (key) => (await db.counters.findOneAndUpdate({ _id: key }, { $inc: { n: 1 } }, { upsert: true, returnDocument: 'after' })).n;
  // One server process runs at a time, so this queue is enough to keep a
  // read-then-write from being cut in two by another request.
  const tails = {};
  db.lock = (key, fn) => { const r = (tails[key] ?? Promise.resolve()).then(fn); tails[key] = r.catch(() => {}); return r; };
  await Promise.all([
    db.accounts.createIndex({ email: 1 }, { unique: true }), db.accounts.createIndex({ code: 1 }, { unique: true }),
    db.users.createIndex({ email: 1 }, { unique: true }), db.sessions.createIndex({ expires_at: 1 }), db.items.createIndex({ kind: 1, id: 1 }, { unique: true }),
    db.relay.createIndex({ box: 1, _id: 1 }), db.relay.createIndex({ at: 1 }), db.phones.createIndex({ at: 1 }), db.blobs.createIndex({ at: 1 }), db.parts.createIndex({ backup: 1, size: 1 }), db.stats.createIndex({ event: 1, day: 1 }), db.people.createIndex({ email: 1 }), db.people.createIndex({ seen: 1 }), db.feedback.createIndex({ person: 1 }), db.apkparts.createIndex({ apk: 1, n: 1 }, { unique: true }), db.premium.createIndex({ expires_at: 1 }),
  ]);
  if (!await db.versions.findOne({}, { projection: { _id: 1 } })) await seed(db); else await topUp(db);
  return db;
}

export const KIND_LIST = ['task', 'nudge', 'lesson', 'phase', 'question', 'idea', 'event', 'love', 'wish', 'shayari', 'game', 'page'];

export async function buildBundle(db) {
  const b = Object.fromEntries(KIND_LIST.map((k) => [k, []]));
  for (const r of await db.items.find({ status: 'live', kind: { $in: KIND_LIST } }).sort({ kind: 1, id: 1 }).toArray()) b[r.kind].push({ id: r.id, ...r.data });
  const { announcementOn, announcement, ...rest } = (await db.items.findOne({ _id: 'config/app' })).data;
  b.config = { ...rest, announcement: { on: announcementOn, text: announcement } };
  return b;
}

export const putItem = (kind, id, status, data, who, at = now()) =>
  ({ replaceOne: { filter: { _id: `${kind}/${id}` }, replacement: { kind, id, status, data, updated_at: at, updated_by: who }, upsert: true } });

// Makes the draft table match a published bundle, so that a rollback is not
// silently undone by the next publish.
export async function restoreItems(db, b, who) {
  const { announcement, ...rest } = b.config;
  await db.items.bulkWrite([
    { updateMany: { filter: { status: 'live', kind: { $ne: 'config' } }, update: { $set: { status: 'draft' } } } },
    ...KIND_LIST.flatMap((k) => (b[k] ?? []).map(({ id, ...data }) => putItem(k, id, 'live', data, who))),
    putItem('config', 'app', 'live', { ...rest, announcementOn: announcement.on, announcement: announcement.text }, who),
  ]);
}

// The version is written last: a start that was cut off is simply done again.
async function seed(db) {
  const { version, ...b } = JSON.parse(readFileSync(new URL('../seed/content.json', import.meta.url), 'utf8'));
  await restoreItems(db, b, 'seed');
  await db.versions.insertOne({ _id: await db.next('versions'), bundle: JSON.stringify(await buildBundle(db)), note: 'Starting content', by: 'seed', at: now() });
}

/** A new release brings new lines. They join what is live; nothing a person
 * wrote, changed, hid or deleted in the admin panel is touched. */
export async function topUp(db, text = readFileSync(new URL('../seed/content.json', import.meta.url), 'utf8')) {
  const hash = sha(text), done = await db.counters.findOne({ _id: 'seed' });
  if (done?.hash === hash) return 0;
  const fresh = JSON.parse(text), at = now(), writes = [], last = await db.versions.findOne({}, { sort: { _id: -1 } }), live = JSON.parse(last.bundle);
  const have = new Map((await db.items.find({}).toArray()).map((x) => [x._id, x]));
  const shown = new Set();
  for await (const v of db.versions.find({}, { projection: { bundle: 1 } })) { const b = JSON.parse(v.bundle); for (const k of KIND_LIST) for (const x of b[k] ?? []) shown.add(`${k}/${x.id}`); }
  for (const kind of KIND_LIST) for (const x of fresh[kind] ?? []) {
    const { id, ...data } = x, key = `${kind}/${id}`, old = have.get(key), list = live[kind] ??= [], i = list.findIndex((y) => y.id === id);
    if (!old && !shown.has(key)) { writes.push(putItem(kind, id, 'live', data, 'seed', at)); if (i < 0) list.push(x); }
    // Our own wording, never edited by anyone, may be replaced by better wording.
    else if (old?.updated_by === 'seed' && old.status === 'live' && i >= 0 && JSON.stringify(old.data) !== JSON.stringify(data)) { writes.push(putItem(kind, id, 'live', data, 'seed', at)); list[i] = x; }
  }
  if (writes.length) {
    await db.items.bulkWrite(writes);
    for (const k of KIND_LIST) live[k]?.sort((a, b) => (a.id < b.id ? -1 : 1));
    await db.versions.insertOne({ _id: await db.next('versions'), bundle: JSON.stringify(live), note: `New built-in content (${writes.length})`, by: 'seed', at });
  }
  await db.counters.updateOne({ _id: 'seed' }, { $set: { hash } }, { upsert: true });
  return writes.length;
}

export const addUser = async (db, email, pw, role) =>
  db.users.insertOne({ _id: await db.next('users'), email, pass: hashPassword(pw), role, active: 1, created_at: now(), totp: null, totp_step: 0 });

// RFC 6238 codes, the kind Google Authenticator makes.
const B32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
export const newTotp = () => Array.from(randomBytes(32), (b) => B32[b & 31]).join('');
export function totpAt(secret, step) {
  let bits = ''; for (const c of secret) bits += B32.indexOf(c).toString(2).padStart(5, '0');
  const key = Buffer.from(bits.match(/.{8}/g).map((b) => parseInt(b, 2)));
  const msg = Buffer.alloc(8); msg.writeBigUInt64BE(BigInt(step));
  const h = createHmac('sha1', key).update(msg).digest(), o = h[19] & 15;
  return String((h.readUInt32BE(o) & 0x7fffffff) % 1e6).padStart(6, '0');
}
/** Returns the matching time step, or 0. A step already used cannot be used again. */
export function totpCheck(secret, code, lastStep = 0) {
  const s = Math.floor(now() / 30000), c = String(code ?? '').replace(/\s/g, '');
  for (const k of [s, s - 1, s + 1]) if (k > lastStep && c.length === 6 && timingSafeEqual(Buffer.from(totpAt(secret, k)), Buffer.from(c.padEnd(6).slice(0, 6).replace(/[^0-9]/g, 'x')))) return k;
  return 0;
}
