import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { randomBytes, randomInt } from 'node:crypto';
import { KINDS, validate, publishProblems } from './schema.js';
import { sha, now, addUser, hashPassword, checkPassword, buildBundle, putItem, restoreItems, newTotp, totpCheck, KIND_LIST } from './db.js';

const DAY = 864e5, HOUR = 36e5;
const RELAY_TTL = 7 * DAY, RELAY_MAX = 20, RELAY_SIZE = 64 * 1024, BACKUP_SIZE = 4 * 1024 * 1024;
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
    need(++v.n <= max, 429, 'Bahut zyada koshish ho gayi. Thodi der baad phir karo.');
  };
}

export async function createApp(db, { trustProxy = false, secureCookie = true } = {}) {
  const limit = limiter();
  const file = (n) => readFileSync(new URL(`../admin/${n}`, import.meta.url));
  const statics = {
    '/admin/admin.js': ['text/javascript', file('admin.js')], '/admin/admin.css': ['text/css', file('admin.css')],
    '/site.css': ['text/css', file('site.css')], '/open.js': ['text/javascript', file('open.js')],
  };
  const adminHtml = file('index.html');
  const audit = async (who, action, detail = '') => db.audit.insertOne({ _id: await db.next('audit'), at: now(), who, action, detail });
  const rows = (list, key = 'id') => list.map(({ _id, ...r }) => ({ [key]: _id, ...r }));
  let pub; // the published bundle; this process is the only one that changes it
  const setPub = (id, bundle) => { const b = JSON.parse(bundle); pub = { id, b, json: JSON.stringify({ version: id, ...b }) }; };
  const newest = await db.versions.findOne({}, { sort: { _id: -1 } }); setPub(newest._id, newest.bundle);
  const published = () => pub;
  const sweep = () => Promise.all([
    db.relay.deleteMany({ at: { $lt: now() - RELAY_TTL } }), db.sessions.deleteMany({ expires_at: { $lt: now() } }), db.premium.deleteMany({ expires_at: { $lt: now() - 30 * DAY } }),
  ]).catch((e) => console.error('sweep', e.message));
  await sweep(); const timer = setInterval(sweep, HOUR); timer.unref();

  const premiumExpiry = async (c) => {
    const t = /^Bearer ([\w-]{20,100})$/.exec(c.req.headers.authorization ?? '')?.[1];
    const e = t && (await db.premium.findOne({ _id: sha(t) }))?.expires_at;
    return e > now() ? e : 0;
  };
  const requirePremium = async (c) => need(published().b.config.premiumOpen || await premiumExpiry(c), 402, 'Ye premium me milta hai.');

  async function raw(req, max) {
    need(!(Number(req.headers['content-length']) > max), 413, 'File bahut badi hai');
    const parts = []; let n = 0;
    for await (const p of req) { n += p.length; need(n <= max, 413, 'File bahut badi hai'); parts.push(p); }
    return Buffer.concat(parts);
  }
  async function json(c, max = 200e3) {
    try { const v = JSON.parse((c.raw ?? await raw(c.req, max)).toString('utf8')); if (v && typeof v === 'object') return v; } catch (e) { if (e instanceof Http) throw e; }
    throw new Http(400, 'Request samajh nahi aayi');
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

  const box = (c) => { need(/^[a-f0-9]{64}$/.test(c.p.box), 400, 'Galat mailbox'); return sha(c.p.box); };
  on('POST', '/api/v1/relay/:box', async (c) => {
    limit(`relay:${c.ip}`, 120, HOUR); await requirePremium(c);
    // Quiet: only a "got it" from the phone, nothing a person should be told about.
    const quiet = new URL(c.req.url, 'http://x').searchParams.has('quiet') ? 1 : 0;
    const b = box(c), body = await raw(c.req, RELAY_SIZE); need(body.length > 28, 400, 'Khaali message');
    // Number and message go in together: a phone deletes "everything up to N",
    // so a lower number must never turn up after a higher one.
    await db.lock('relay', async () => db.relay.insertOne({ _id: await db.next('relay'), box: b, body, at: now(), quiet }));
    const extra = await db.relay.find({ box: b }, { projection: { _id: 1 } }).sort({ _id: -1 }).skip(RELAY_MAX).limit(1).next();
    if (extra) await db.relay.deleteMany({ box: b, _id: { $lte: extra._id } });
    c.res.statusCode = 201; return { ok: true };
  });
  on('GET', '/api/v1/relay/:box', async (c) => {
    limit(`relayget:${c.ip}`, 600, HOUR);
    // A phone in the background only asks whether something is waiting.
    if (new URL(c.req.url, 'http://x').searchParams.has('peek')) return { last: (await db.relay.findOne({ box: box(c), quiet: 0, at: { $gt: now() - RELAY_TTL } }, { sort: { _id: -1 }, projection: { _id: 1 } }))?._id ?? 0 };
    return { messages: (await db.relay.find({ box: box(c), at: { $gt: now() - RELAY_TTL } }).sort({ _id: 1 }).toArray()).map((r) => ({ id: r._id, body: r.body.toString('base64') })) };
  });
  // The phone confirms what it has opened and the server forgets it.
  on('DELETE', '/api/v1/relay/:box/:upto', async (c) => {
    need(/^\d{1,15}$/.test(c.p.upto), 400, 'Galat id');
    await db.relay.deleteMany({ box: box(c), _id: { $lte: Number(c.p.upto) } }); return { ok: true };
  });

  const bid = (c) => { need(/^[A-Z2-9]{16}$/.test(c.p.id), 400, 'Backup ID galat hai'); return sha(c.p.id); };
  const wtok = (c) => { const t = c.req.headers['x-write-token']; need(typeof t === 'string' && /^[a-f0-9]{64}$/.test(t), 401, 'Is phone se ye backup nahi badal sakte'); return sha(t); };
  on('PUT', '/api/v1/backup/:id', async (c) => {
    limit(`backup:${c.ip}`, 30, HOUR); await requirePremium(c);
    const id = bid(c), w = wtok(c), old = await db.backups.findOne({ _id: id }, { projection: { write_hash: 1 } });
    need(!old || old.write_hash === w, 403, 'Is phone se ye backup nahi badal sakte');
    const body = await raw(c.req, BACKUP_SIZE); need(body.length > 50, 400, 'Backup khaali hai');
    // The filter repeats the owner check: for someone else's backup it finds
    // nothing, tries to insert, and the taken _id stops it.
    await db.backups.updateOne({ _id: id, write_hash: w }, { $set: { body, updated_at: now() } }, { upsert: true })
      .catch((e) => { throw e.code === 11000 ? new Http(403, 'Is phone se ye backup nahi badal sakte') : e; });
    return { ok: true, at: now() };
  });
  on('GET', '/api/v1/backup/:id', async (c) => {
    limit(`restore:${c.ip}`, 20, HOUR);
    const r = await db.backups.findOne({ _id: bid(c) }); need(r, 404, 'Is ID ka backup nahi mila');
    c.res.setHeader('content-type', 'application/octet-stream'); c.res.setHeader('cache-control', 'no-store'); c.res.end(r.body);
  });
  on('DELETE', '/api/v1/backup/:id', async (c) => { await db.backups.deleteOne({ _id: bid(c), write_hash: wtok(c) }); return { ok: true }; });

  on('POST', '/api/v1/premium/redeem', async (c) => {
    limit(`redeem:${c.ip}`, 10, HOUR);
    const code = str((await json(c)).code, 40, 'Code likho').toUpperCase().replace(/[^A-Z0-9]/g, '');
    const token = randomBytes(32).toString('base64url');
    const r = await db.codes.findOneAndUpdate({ _id: code, uses_left: { $gt: 0 } }, { $inc: { uses_left: -1 } }); need(r, 404, 'Ye code nahi chala. Dobara dekh lo.');
    const e = now() + r.days * DAY; await db.premium.insertOne({ _id: sha(token), expires_at: e });
    return { token, expiresAt: e };
  });
  on('GET', '/api/v1/premium', async (c) => ({ expiresAt: await premiumExpiry(c) }));

  // Only running totals are stored: no ids, no IP, no per-person rows.
  on('POST', '/api/v1/stats', async (c) => {
    limit(`stats:${c.ip}`, 60, HOUR);
    const { events } = await json(c, 20e3); need(Array.isArray(events) && events.length <= 100, 400, 'Galat events');
    const ok = events.filter((e) => e && typeof e.e === 'string' && typeof e.k === 'string' && Object.hasOwn(EVENTS, e.e) && EVENTS[e.e].test(e.k) && Number.isInteger(e.n) && e.n > 0 && e.n <= 100);
    const day = today();
    if (ok.length) await db.stats.bulkWrite(ok.map((e) => ({ updateOne: { filter: { _id: `${day}/${e.e}/${e.k}` }, update: { $set: { day, event: e.e, key: e.k }, $inc: { n: e.n } }, upsert: true } })));
    return { ok: true, saved: ok.length };
  });
  on('POST', '/api/v1/feedback', async (c) => {
    limit(`fb:${c.ip}`, 10, HOUR); const b = await json(c, 10e3);
    const text = str(b.text, 2000, 'Kuch likho (2000 akshar tak)');
    await db.feedback.insertOne({ _id: await db.next('feedback'), at: now(), kind: ['bug', 'idea', 'other'].includes(b.kind) ? b.kind : 'other', text, build: String(b.build ?? '').slice(0, 40), done: 0 });
    c.res.statusCode = 201; return { ok: true };
  });

  // ---------- public pages ----------
  const page = (c, title, body, script = '') => {
    c.res.setHeader('content-type', 'text/html; charset=utf-8');
    c.res.end(`<!doctype html><html lang="hi"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(title)}</title><link rel="stylesheet" href="/site.css"><main>${body}</main>${script}</html>`);
  };
  for (const id of ['privacy', 'terms', 'delete-data']) on('GET', `/${id}`, (c) => {
    const p = published().b.page.find((x) => x.id === id);
    const part = (l) => `<section lang="${l === 'hi' ? 'hi' : 'hi-Latn'}"><h1>${esc(p.title[l])}</h1>${p.body[l].split(/\n\n+/).map((s) => `<p>${esc(s).replace(/\n/g, '<br>')}</p>`).join('')}</section>`;
    page(c, p.title.hg, part('hg') + '<hr>' + part('hi'));
  });
  on('GET', '/', (c) => page(c, 'Humdono', `<h1>Humdono</h1><p>One small thing every day, for each other.</p><nav><a href="/privacy">Privacy</a> <a href="/terms">Terms</a> <a href="/delete-data">Delete data</a></nav>`));
  // The locked update sits after "#", which browsers never send to a server.
  on('GET', '/u', (c) => page(c, 'Humdono update', `<h1>An update from your partner</h1><p>It is locked. Only the Humdono app on your phone can open it.</p><p>Ye locked hai. Sirf aapke phone ka Humdono app ise khol sakta hai.</p><p><a class="btn" id="go" href="#">Open in the app</a></p>`, '<script src="/open.js"></script>'));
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
    const b = await json(c), email = str(b.email, 200, 'Email likho').toLowerCase(), pw = str(b.password, 200, 'Password likho');
    limit(`login:${c.ip}`, 10, 15 * 60e3); limit(`login:${email}`, 20, 15 * 60e3);
    const u = await db.users.findOne({ email, active: 1 });
    const ok = checkPassword(pw, u?.pass ?? dummy);
    need(u && ok, 401, 'Email ya password galat hai');
    if (u.totp) {
      need(b.code, 401, '2-step code daalo', { needCode: true });
      const step = totpCheck(u.totp, b.code, u.totp_step); need(step, 401, 'Code galat hai ya purana ho gaya', { needCode: true });
      // Two logins with the same code at the same moment: only one gets in.
      const r = await db.users.updateOne({ _id: u._id, totp_step: u.totp_step }, { $set: { totp_step: step } }); need(r.modifiedCount, 401, 'Code galat hai ya purana ho gaya', { needCode: true });
    }
    const s = randomBytes(32).toString('base64url');
    await db.sessions.insertOne({ _id: sha(s), user_id: u._id, expires_at: now() + 12 * HOUR });
    c.res.setHeader('set-cookie', cookie(s, 43200)); await audit(email, 'login');
    return { email, role: u.role };
  });
  on('POST', `${A}/logout`, async (c) => { await db.sessions.deleteOne({ _id: sha(sid(c.req)) }); c.res.setHeader('set-cookie', cookie('', 0)); return { ok: true }; }, 'viewer');
  on('GET', `${A}/me`, (c) => ({ email: c.user.email, role: c.user.role, kinds: KINDS }), 'viewer');
  on('POST', `${A}/password`, async (c) => {
    const b = await json(c), u = await me(c);
    limit(`pw:${c.user.id}`, 10, HOUR);
    need(checkPassword(str(b.old, 200, 'Purana password likho'), u.pass), 403, 'Purana password galat hai');
    need(str(b.new, 200, 'Naya password likho').length >= 12, 400, 'Naya password kam se kam 12 akshar ka ho');
    await db.users.updateOne({ _id: c.user.id }, { $set: { pass: hashPassword(b.new.trim()) } });
    await db.sessions.deleteMany({ user_id: c.user.id, _id: { $ne: sha(sid(c.req)) } });
    await audit(c.user.email, 'password badla'); return { ok: true };
  }, 'viewer');

  // The secret is only saved once a code from it has been typed back.
  const pending = new Map();
  on('GET', `${A}/2fa`, async (c) => ({ on: !!(await me(c)).totp }), 'viewer');
  on('POST', `${A}/2fa/start`, async (c) => {
    limit(`pw:${c.user.id}`, 10, HOUR);
    const u = await me(c); need(!u.totp, 400, '2-step login pehle se on hai');
    need(checkPassword(str((await json(c)).password, 200, 'Password likho'), u.pass), 403, 'Password galat hai');
    const secret = newTotp(); pending.set(c.user.id, secret);
    return { secret, link: `otpauth://totp/Humdono:${encodeURIComponent(c.user.email)}?secret=${secret}&issuer=Humdono` };
  }, 'viewer');
  on('POST', `${A}/2fa/enable`, async (c) => {
    limit(`2fa:${c.user.id}`, 10, HOUR);
    const s = pending.get(c.user.id); need(s, 400, 'Pehle setup shuru karo');
    const step = totpCheck(s, (await json(c)).code); need(step, 400, 'Code galat hai. Phone ka time sahi hai?');
    await db.users.updateOne({ _id: c.user.id }, { $set: { totp: s, totp_step: step } }); pending.delete(c.user.id);
    await audit(c.user.email, '2-step login on'); return { ok: true };
  }, 'viewer');
  on('POST', `${A}/2fa/disable`, async (c) => {
    limit(`pw:${c.user.id}`, 10, HOUR);
    need(checkPassword(str((await json(c)).password, 200, 'Password likho'), (await me(c)).pass), 403, 'Password galat hai');
    await db.users.updateOne({ _id: c.user.id }, { $set: { totp: null, totp_step: 0 } }); await audit(c.user.email, '2-step login off'); return { ok: true };
  }, 'viewer');

  const kindOf = (c) => { need(Object.hasOwn(KINDS, c.p.kind), 404, 'Ye content type nahi hai'); return c.p.kind; };
  on('GET', `${A}/items/:kind`, (c) => db.items.find({ kind: kindOf(c) }, { projection: { _id: 0, kind: 0 } }).sort({ id: 1 }).toArray(), 'viewer');
  on('PUT', `${A}/items/:kind/:id`, async (c) => {
    const kind = kindOf(c), { id } = c.p, b = await json(c);
    need(/^[a-z0-9][a-z0-9-]{0,39}$/.test(id), 400, 'ID me sirf a-z, 0-9 aur - chalega');
    const old = await db.items.findOne({ _id: `${kind}/${id}` });
    need(!KINDS[kind].fixed || old, 400, 'Is hisse me naya item nahi jud sakta');
    need(!(b.create && old), 409, 'Is ID ka item pehle se hai');
    need(b.create || !old || b.base === old.updated_at, 409, 'Isi beech kisi aur ne ise badal diya. Page refresh karke dobara karo.');
    need(['live', 'draft'].includes(b.status), 400, 'Status chuno');
    const v = validate(kind, b.data); need(!v.errors.length, 422, v.errors.join('\n'));
    const at = now();
    await db.items.bulkWrite([putItem(kind, id, KINDS[kind].fixed ? 'live' : b.status, v.data, c.user.email, at)]);
    await audit(c.user.email, old ? 'badla' : 'joda', `${KINDS[kind].label}: ${id}`);
    return { ok: true, warnings: v.warnings, updated_at: at };
  }, 'editor');
  on('DELETE', `${A}/items/:kind/:id`, async (c) => {
    const kind = kindOf(c); need(!KINDS[kind].fixed, 400, 'Ye item hat nahi sakta');
    need((await db.items.deleteOne({ _id: `${kind}/${c.p.id}` })).deletedCount, 404, 'Item nahi mila');
    await audit(c.user.email, 'hataya', `${KINDS[kind].label}: ${c.p.id}`); return { ok: true };
  }, 'editor');

  on('GET', `${A}/export`, async () => ({ humdono: 'content', items: await db.items.find({}, { projection: { _id: 0, kind: 1, id: 1, status: 1, data: 1 } }).sort({ kind: 1, id: 1 }).toArray() }), 'editor');
  // All or nothing: one bad item stops the whole file. Publishing stays a separate step.
  on('POST', `${A}/import`, async (c) => {
    const b = await json(c, 3e6); need(b.humdono === 'content' && Array.isArray(b.items) && b.items.length <= 5000, 400, 'Ye Humdono content ki file nahi hai');
    const good = [], bad = [], have = new Set((await db.items.find({}, { projection: { _id: 1 } }).toArray()).map((x) => x._id));
    for (const x of b.items) {
      const kind = String(x?.kind), id = String(x?.id), v = Object.hasOwn(KINDS, kind) ? validate(kind, x.data) : { errors: ['type galat hai'] };
      if (!/^[a-z0-9][a-z0-9-]{0,39}$/.test(id)) v.errors.push('ID galat hai');
      else if (KINDS[kind]?.fixed && !have.has(`${kind}/${id}`)) v.errors.push('is hisse me naya item nahi jud sakta');
      if (v.errors.length) bad.push(`${kind} ${id}: ${v.errors[0]}`); else good.push(putItem(kind, id, KINDS[kind].fixed || x.status === 'live' ? 'live' : 'draft', v.data, c.user.email));
    }
    need(!bad.length, 422, bad.slice(0, 10).join('\n'));
    if (good.length) await db.items.bulkWrite(good);
    await audit(c.user.email, 'import', `${good.length} item`); return { count: good.length };
  }, 'owner', 3e6);

  // Key order must not count as a change.
  const same = (x) => JSON.stringify(x, (_, v) => v && typeof v === 'object' && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort(([m], [n]) => (m < n ? -1 : 1))) : v);
  const diff = async () => {
    const a = published().b, b = await buildBundle(db), out = [];
    for (const k of KIND_LIST) {
      const A1 = new Map((a[k] ?? []).map((x) => [x.id, same(x)])), B1 = new Map(b[k].map((x) => [x.id, same(x)]));
      for (const [id, v] of B1) if (!A1.has(id)) out.push({ kind: k, id, change: 'naya' }); else if (A1.get(id) !== v) out.push({ kind: k, id, change: 'badla' });
      for (const id of A1.keys()) if (!B1.has(id)) out.push({ kind: k, id, change: 'hatega' });
    }
    if (same(a.config) !== same(b.config)) out.push({ kind: 'config', id: 'app', change: 'badla' });
    return { changes: out, problems: publishProblems(b), bundle: b };
  };
  on('GET', `${A}/publish`, async () => { const { bundle, ...d } = await diff(); return { ...d, versions: rows(await db.versions.find({}, { projection: { bundle: 0 } }).sort({ _id: -1 }).limit(30).toArray()) }; }, 'viewer');
  const addVersion = async (b, note, by) => { const id = await db.next('versions'), bundle = JSON.stringify(b); await db.versions.insertOne({ _id: id, bundle, note, by, at: now() }); setPub(id, bundle); return id; };
  on('POST', `${A}/publish`, async (c) => {
    const note = str((await json(c)).note, 200, 'Likho ki kya badla'), d = await diff();
    need(d.changes.length, 400, 'Koi badlaav nahi hai'); need(!d.problems.length, 422, d.problems.join('\n'));
    const id = await addVersion(d.bundle, note, c.user.email); await audit(c.user.email, 'publish', `v${id}: ${note}`); return { version: id };
  }, 'owner');
  on('POST', `${A}/rollback/:id`, async (c) => {
    const v = await db.versions.findOne({ _id: Number(c.p.id) }); need(v, 404, 'Version nahi mila');
    const b = JSON.parse(v.bundle); await restoreItems(db, b, c.user.email); const id = await addVersion(b, `v${v._id} par wapas`, c.user.email);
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
    const count = int(b.count, 1, 200, 'Codes 1 se 200'), days = int(b.days, 1, 3660, 'Din 1 se 3660'), uses = int(b.uses, 1, 10000, 'Upyog 1 se 10000');
    const abc = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789', made = [];
    for (let i = 0; i < count; i++) made.push(Array.from({ length: 12 }, () => abc[randomInt(abc.length)]).join(''));
    await db.codes.insertMany(made.map((code) => ({ _id: code, days, uses_left: uses, note: String(b.note ?? '').slice(0, 100), created_at: now() })));
    await audit(c.user.email, 'premium code banaye', `${count} × ${days} din`); return { codes: made };
  }, 'owner');
  on('DELETE', `${A}/codes/:code`, async (c) => { await db.codes.deleteOne({ _id: c.p.code }); await audit(c.user.email, 'premium code hataya', c.p.code.slice(0, 4) + '…'); return { ok: true }; }, 'owner');

  on('GET', `${A}/feedback`, async () => rows(await db.feedback.find().sort({ done: 1, _id: -1 }).limit(300).toArray()), 'viewer');
  on('POST', `${A}/feedback/:id`, async (c) => { await db.feedback.updateOne({ _id: Number(c.p.id) }, { $set: { done: (await json(c)).done ? 1 : 0 } }); return { ok: true }; }, 'editor');
  on('DELETE', `${A}/feedback/:id`, async (c) => { await db.feedback.deleteOne({ _id: Number(c.p.id) }); await audit(c.user.email, 'feedback hataya', `#${c.p.id}`); return { ok: true }; }, 'editor');

  on('GET', `${A}/users`, async () => (await db.users.find().sort({ _id: 1 }).toArray()).map((u) => ({ id: u._id, email: u.email, role: u.role, active: u.active, created_at: u.created_at, twofa: u.totp ? 1 : 0 })), 'owner');
  on('POST', `${A}/users`, async (c) => {
    const b = await json(c), email = str(b.email, 200, 'Email likho').toLowerCase();
    need(/^[^@\s]+@[^@\s]+$/.test(email), 400, 'Email sahi nahi hai'); need(typeof b.role === 'string' && Object.hasOwn(RANK, b.role), 400, 'Role chuno');
    need(typeof b.password === 'string' && b.password.trim().length >= 12, 400, 'Password kam se kam 12 akshar ka ho');
    need(!await db.users.findOne({ email }), 409, 'Ye email pehle se hai');
    await addUser(db, email, b.password.trim(), b.role);
    await audit(c.user.email, 'team me joda', `${email} (${b.role})`); return { ok: true };
  }, 'owner');
  on('PUT', `${A}/users/:id`, async (c) => {
    const b = await json(c), id = Number(c.p.id), u = await db.users.findOne({ _id: id }); need(u, 404, 'User nahi mila');
    need(id !== c.user.id, 400, 'Apna role khud nahi badal sakte'); need(typeof b.role === 'string' && Object.hasOwn(RANK, b.role), 400, 'Role chuno');
    await db.users.updateOne({ _id: id }, { $set: { role: b.role, active: b.active ? 1 : 0, ...(b.reset2fa === true && { totp: null, totp_step: 0 }) } });
    if (b.reset2fa === true) await audit(c.user.email, '2-step login hataya', u.email);
    if (!b.active) await db.sessions.deleteMany({ user_id: id });
    await audit(c.user.email, 'team badli', `${u.email}: ${b.role}${b.active ? '' : ', band'}`); return { ok: true };
  }, 'owner');
  on('GET', `${A}/audit`, async () => rows(await db.audit.find().sort({ _id: -1 }).limit(300).toArray()), 'owner');

  // ---------- plumbing ----------
  const server = createServer(async (req, res) => {
    const c = { req, res, ip: (trustProxy && req.headers['x-forwarded-for']?.split(',').at(-1).trim()) || req.socket.remoteAddress };
    res.setHeader('x-content-type-options', 'nosniff'); res.setHeader('referrer-policy', 'no-referrer'); res.setHeader('x-frame-options', 'DENY');
    res.setHeader('content-security-policy', "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'; frame-ancestors 'none'");
    if (secureCookie) res.setHeader('strict-transport-security', 'max-age=31536000');
    try {
      const path = new URL(req.url, 'http://x').pathname;
      const isApi = path.startsWith('/api/v1/');
      if (isApi) { // public, cookie-free API
        res.setHeader('access-control-allow-origin', '*');
        if (req.method === 'OPTIONS') { res.setHeader('access-control-allow-methods', 'GET,POST,PUT,DELETE'); res.setHeader('access-control-allow-headers', 'authorization,content-type,x-write-token,if-none-match'); return res.writeHead(204).end(); }
      }
      if (req.method === 'GET' && Object.hasOwn(statics, path)) { res.setHeader('content-type', `${statics[path][0]}; charset=utf-8`); res.setHeader('cache-control', 'no-cache'); return res.end(statics[path][1]); }
      const hits = routes.map((r) => [r, r.re.exec(path)]).filter((x) => x[1]);
      const hit = hits.find(([r]) => r.method === req.method);
      need(hit, hits.length ? 405 : 404, 'Ye page nahi mila');
      const [r, m] = hit; c.p = m.groups ?? {};
      if (path.startsWith(A)) {
        res.setHeader('cache-control', 'no-store');
        need(req.method === 'GET' || req.headers['x-humdono'] === '1', 403, 'Request roki gayi');
      }
      if (r.role) { c.user = await userOf(req); need(c.user, 401, 'Pehle login karo'); need(RANK[c.user.role] >= RANK[r.role], 403, 'Aapke role me iski ijazat nahi hai'); }
      // Admin changes run one at a time. The body is read first, so that a slow
      // connection cannot hold the others up.
      const change = r.role && req.method !== 'GET';
      if (change) c.raw = await raw(req, r.max);
      const out = await (change ? db.lock('admin', () => r.fn(c)) : r.fn(c));
      if (out !== undefined && !res.writableEnded) { res.setHeader('content-type', 'application/json'); res.end(JSON.stringify(out)); }
    } catch (e) {
      if (!(e instanceof Http)) console.error(e);
      if (res.headersSent) return res.end();
      res.statusCode = e instanceof Http ? e.status : 500; res.setHeader('content-type', 'application/json');
      if (res.statusCode === 413) res.setHeader('connection', 'close');
      res.end(JSON.stringify({ ...(e instanceof Http && e.extra), error: e instanceof Http ? e.message : 'Server me dikkat hai. Thodi der baad koshish karo.' }));
    }
  });
  server.requestTimeout = 60e3;
  server.on('close', () => clearInterval(timer));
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
