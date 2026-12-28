// All DOM is built with h(), which only ever sets text, so content typed by
// users or editors can never become markup.
const $ = (s) => document.querySelector(s);
const SVG = 'http://www.w3.org/2000/svg';
function h(tag, props = {}, ...kids) {
  const svg = ['svg', 'line', 'path', 'circle', 'rect', 'text', 'g'].includes(tag);
  const e = svg ? document.createElementNS(SVG, tag) : document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (k === 'value' || k === 'checked') e[k] = v;
    else e.setAttribute(k, v === true ? '' : v);
  }
  e.append(...kids.flat(9).filter((x) => x != null && x !== false));
  return e;
}
async function api(method, path, body) {
  const r = await fetch('/admin/api' + path, { method, headers: { 'x-humdono': '1', 'content-type': 'application/json' }, body: body && JSON.stringify(body) });
  const j = await r.json().catch(() => ({}));
  if (r.status === 401 && path !== '/login') { me = null; login(); throw new Error('Your session has ended. Please log in again.'); }
  if (!r.ok) throw Object.assign(new Error(j.error || 'Something went wrong'), j);
  return j;
}
let me, tt;
const toast = (m) => { $('#toast').textContent = m; $('#toast').classList.add('on'); clearTimeout(tt); tt = setTimeout(() => $('#toast').classList.remove('on'), 4500); };
const run = (fn) => async (ev) => {
  ev?.preventDefault?.(); const b = ev?.submitter ?? ev?.currentTarget;
  if (b?.tagName === 'BUTTON') b.disabled = true;
  try { await fn(ev); } catch (e) { toast(e.message); } finally { if (b?.tagName === 'BUTTON') b.disabled = false; }
};
const when = (t) => new Date(t).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' });
const can = (r) => ({ viewer: 0, editor: 1, owner: 2 }[me.role] >= { viewer: 0, editor: 1, owner: 2 }[r]);
const logo = () => h('div', { class: 'logo' }, h('svg', { viewBox: '0 0 44 28', 'aria-hidden': 'true' }, h('circle', { cx: 15, cy: 14, r: 13, fill: '#c8415b' }), h('circle', { cx: 29, cy: 14, r: 13, fill: '#0e7c7b' }), h('path', { d: 'M22 3.05a13 13 0 0 1 0 21.9a13 13 0 0 1 0-21.9', fill: '#e9a820' })), h('span', {}, 'Humdono'));
const field = (label, el) => h('label', {}, label, el);
const sel = (opts, value, props = {}) => { const s = h('select', props, Object.entries(opts).map(([k, v]) => h('option', { value: k }, v))); s.value = value; return s; };
const head = (t, sub, ...acts) => h('div', { class: 'head' }, h('div', {}, h('h1', {}, t), sub && h('p', { class: 'mut' }, sub)), h('div', { class: 'row' }, acts));

function login() {
  const email = h('input', { type: 'email', autocomplete: 'username', required: true }), pw = h('input', { type: 'password', autocomplete: 'current-password', required: true });
  const code = h('input', { inputmode: 'numeric', autocomplete: 'one-time-code', maxlength: 7 }), codeBox = h('div', { hidden: true }, field('2-step code', code));
  $('#app').replaceChildren(h('div', { class: 'login' }, logo(), h('form', { class: 'card stack', onsubmit: run(async () => { try { await api('POST', '/login', { email: email.value, password: pw.value, code: code.value }); } catch (e) { if (e.needCode) { codeBox.hidden = false; code.value = ''; code.focus(); } throw e; } await start(); }) },
    h('h1', {}, 'Admin login'), field('Email', email), field('Password', pw), codeBox, h('button', { class: 'pri' }, 'Log in'))));
  email.focus();
}

const PAGES = {
  dashboard: ['Dashboard', dashboard], task: ['Care tasks', () => items('task')], nudge: ['Notifications and popups', () => items('nudge')],
  lesson: ['Lessons', () => items('lesson')], question: ['Daily questions', () => items('question')], idea: ['Date and gift ideas', () => items('idea')], event: ['Festivals', () => items('event')], love: ['Love messages', () => items('love')], wish: ['Food and requests', () => items('wish')], shayari: ['Shayari', () => items('shayari')], game: ['This or that', () => items('game')], phase: ['Cycle wording', () => items('phase')], page: ['Privacy and terms', () => items('page')],
  config: ['App settings', () => items('config')], publish: ['Publish', publish], feedback: ['Feedback', () => feedback()], people: ['Users', () => people(), 'owner'],
  apk: ['App download', apkPage, 'owner'], codes: ['Premium codes', codes, 'owner'], users: ['Team', users, 'owner'], audit: ['Activity log', auditPage, 'owner'], account: ['My account', account],
};
let main, dirty = false;
async function route() {
  if (!me) return;
  if (dirty && !confirm('Discard your unsaved changes?')) return;
  dirty = false;
  const id = Object.hasOwn(PAGES, location.hash.slice(1)) ? location.hash.slice(1) : 'dashboard';
  document.querySelectorAll('nav a').forEach((a) => a.hash === '#' + id ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
  main.replaceChildren(h('p', { class: 'mut' }, 'Loading…'));
  try { const kids = await PAGES[id][1](); if (me) main.replaceChildren(...[kids].flat().filter(Boolean)); } catch (e) { if (me) main.replaceChildren(h('p', { class: 'err' }, e.message), h('button', { onclick: route }, 'Try again')); }
  badges();
}
async function badges() {
  const p = await api('GET', '/publish').catch(() => null); const a = $('nav a[href="#publish"]'); if (!p || !a) return;
  a.querySelector('.badge')?.remove(); if (p.changes.length) a.append(h('span', { class: 'badge', title: 'Waiting to be published' }, String(p.changes.length)));
}
async function start() {
  me = await api('GET', '/me');
  main = h('main');
  $('#app').replaceChildren(h('div', { class: 'shell' }, h('nav', { 'aria-label': 'Admin' }, logo(), Object.entries(PAGES).filter(([, p]) => can(p[2] ?? 'viewer')).map(([k, p]) => h('a', { href: '#' + k }, p[0]))), main));
  dirty = false; await route();
}
addEventListener('hashchange', route);
addEventListener('beforeunload', (e) => { if (dirty) e.preventDefault(); });

// ---------- dashboard ----------
const table = (heads, rows) => h('div', { class: 'scroll' }, h('table', {}, h('thead', {}, h('tr', {}, heads.map((x, i) => h('th', { class: i && 'num' }, x)))), h('tbody', {}, rows.map((r) => h('tr', {}, r.map((x, i) => h('td', { class: i && 'num' }, String(x))))))));
function chart(points, { kind, max, unit = '', goal, every = 1 }) {
  const W = 480, H = 190, L = 34, B = 24, T = 14, w = W - L - 8, hh = H - B - T, step = w / points.length;
  const x = (i) => L + step * (i + .5), y = (v) => T + hh - (v / max) * hh;
  const tip = h('div', { class: 'tip', hidden: true }), svg = h('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': 'Chart. The table below has the same numbers' });
  for (const v of [0, max / 2, max]) svg.append(h('line', { class: 'grid', x1: L, x2: W - 8, y1: y(v), y2: y(v) }), h('text', { x: L - 6, y: y(v) + 4, 'text-anchor': 'end' }, String(v)));
  if (goal) svg.append(h('line', { class: 'goal', x1: L, x2: W - 8, y1: y(goal), y2: y(goal) }), h('text', { x: L + 4, y: y(goal) - 5 }, `Target ${goal}${unit}`));
  const has = points.map((p, i) => ({ ...p, i })).filter((p) => p.v != null);
  if (kind === 'line') { svg.append(h('path', { class: 'series', d: has.map((p, j) => `${j ? 'L' : 'M'}${x(p.i)} ${y(p.v)}`).join('') })); has.forEach((p) => svg.append(h('circle', { class: 'pt', cx: x(p.i), cy: y(p.v), r: 5 }))); }
  else has.forEach((p) => { const bw = Math.min(24, step - 2), hgt = hh * p.v / max, r = Math.min(4, hgt); if (hgt) svg.append(h('path', { class: 'bar', d: `M${x(p.i) - bw / 2} ${y(0)}v${-(hgt - r)}q0 ${-r} ${r} ${-r}h${bw - 2 * r}q${r} 0 ${r} ${r}v${hgt - r}z` })); });
  points.forEach((p, i) => {
    if (i % every === 0) svg.append(h('text', { x: x(i), y: H - 6, 'text-anchor': 'middle' }, p.short));
    const show = () => { tip.textContent = `${p.label}: ${p.v == null ? 'no data yet' : p.v + unit}${p.note ? ` (${p.note})` : ''}`; tip.hidden = false; tip.style.left = `${Math.min(80, Math.max(20, x(i) / W * 100))}%`; tip.style.top = `${y(p.v ?? 0) / H * 100}%`; };
    svg.append(h('rect', { x: x(i) - step / 2, y: 0, width: step, height: H, fill: 'transparent', onpointerenter: show, onpointerdown: show, onpointerleave: () => (tip.hidden = true) }));
  });
  return h('div', { class: 'chart' }, svg, tip);
}
const niceMax = (m) => { const p = 10 ** Math.floor(Math.log10(Math.max(m, 1))); return Math.max(2, [1, 2, 4, 6, 10].map((k) => k * p).find((k) => k >= m)); };
async function dashboard() {
  const d = await api('GET', '/dashboard'), days = [];
  for (let i = 29; i >= 0; i--) { const t = new Date(Date.now() - i * 864e5), k = t.toISOString().slice(0, 10); days.push({ short: String(t.getUTCDate()), label: t.toLocaleDateString('en-IN', { day: 'numeric', month: 'short', timeZone: 'UTC' }), v: d.perDay.find((x) => x.day === k)?.n ?? 0 }); }
  const w4 = d.retention[4], stat = (n, l) => h('div', {}, h('b', {}, String(n)), h('span', { class: 'mut small' }, l));
  return [
    head('Dashboard', 'Counts only people who agreed to anonymous counting. No one person’s data ever appears here.'),
    d.pending > 0 && h('div', { class: 'card row' }, h('span', {}, `${d.pending} ${d.pending === 1 ? 'change is' : 'changes are'} waiting to be published.`), h('a', { href: '#publish' }, 'Review and publish')),
    h('div', { class: 'stats' }, stat(w4.pct == null ? '–' : w4.pct + '%', 'still active in week 4 (target 25%)'), stat(d.installs, 'installs'), stat(d.opens, 'app opens, 30 days'), stat(d.tasksDone, 'care tasks done, 30 days'), stat(d.premium, 'premium couples'), stat(d.feedback, 'new feedback')),
    h('div', { class: 'two' },
      h('section', { class: 'card' }, h('h2', {}, 'Who stayed'), h('p', { class: 'mut small' }, '% of installs that opened the app in each later week'),
        chart(d.retention.map((r) => ({ short: 'W' + r.week, label: `Week ${r.week}`, v: r.pct, note: r.base ? `${r.kept}/${r.base}` : '' })), { kind: 'line', max: 100, unit: '%', goal: 25 }),
        h('details', {}, h('summary', {}, 'Show table'), table(['Week', 'Installs', 'Active', '%'], d.retention.map((r) => [r.week, r.base, r.kept, r.pct ?? '–'])))),
      h('section', { class: 'card' }, h('h2', {}, 'App opens per day'), h('p', { class: 'mut small' }, 'Last 30 days'),
        chart(days, { kind: 'bar', max: niceMax(Math.max(...days.map((x) => x.v))), every: 5 }),
        h('details', {}, h('summary', {}, 'Show table'), table(['Day', 'Opens'], days.map((x) => [x.label, x.v]))))),
    h('div', { class: 'two' },
      h('section', { class: 'card' }, h('h2', {}, 'How notifications perform'), h('p', { class: 'mut small' }, 'Rewrite the ones few people open, or set them to draft'), d.nudges.length ? table(['Message', 'Sent', 'Opened', '%'], d.nudges.map((n) => [n.title, n.sent, n.open, n.sent ? Math.min(100, Math.round(n.open / n.sent * 100)) : '–'])) : h('p', {}, 'No data yet.')),
      h('section', { class: 'card' }, h('h2', {}, 'Most completed tasks'), h('p', { class: 'mut small' }, 'Last 30 days'), d.tasks.length ? table(['Task', 'Times'], d.tasks.map((t) => [t.title, t.n])) : h('p', {}, 'No data yet.'))),
    h('p', { class: 'mut small' }, `On the server: ${d.backups} locked backups (${(d.backupBytes / 1048576).toFixed(1)} MB), ${d.relay} messages on their way. Live content v${d.version}. Premium is ${d.premiumOpen ? 'free for everyone right now' : 'paid'}.`),
  ];
}

// ---------- content ----------
const fill = (s) => s.replaceAll('{partner}', 'Priya').replaceAll('{name}', 'Rahul').replaceAll('{count}', '7').replaceAll('{week}', '4');
async function items(kind) {
  const def = me.kinds[kind], rows = await api('GET', '/items/' + kind);
  if (kind === 'config') return editor(kind, rows[0]);
  const nameOf = (r) => (r.data.title ?? r.data.name ?? r.data.text).hg;
  const box = h('ul', { class: 'list' }), count = h('span', { class: 'mut small' });
  const search = h('input', { type: 'search', placeholder: 'Search', 'aria-label': 'Search' });
  // One filter for every choice an item has, each starting at “All”.
  const filters = [...def.fields.filter((f) => f.type === 'select' && !['photo', 'principle'].includes(f.name)).map((f) => [f.name, sel({ '': `${f.label}: all`, ...f.options }, '', { 'aria-label': f.label })]),
    ...(def.fixed ? [] : [['status', sel({ '': 'Live and draft: all', live: 'Live', draft: 'Draft' }, '', { 'aria-label': 'Status' })]])];
  const draw = () => {
    const s = search.value.trim().toLowerCase();
    const list = rows.filter((r) => JSON.stringify(r.data).toLowerCase().includes(s) && filters.every(([k, e]) => !e.value || (k === 'status' ? r.status : r.data[k]) === e.value));
    count.textContent = `${list.length} ${list.length === 1 ? 'item' : 'items'}`;
    box.replaceChildren(...(list.length ? list.map((r) => h('li', {}, h('button', { class: 'item' + (r.status === 'draft' ? ' off' : ''), onclick: () => open(r) },
      h('b', { class: 'lines' }, r.data.mode && h('span', { class: 'dot ' + r.data.mode }), nameOf(r), r.status === 'draft' && ' (draft)'),
      h('span', { class: 'mut small' }, kind === 'nudge' ? `${def.fields[2].options[r.data.trigger]} · ${def.fields[4].options[r.data.principle]}` : kind === 'task' ? `${r.data.minutes} min · ${r.data.when.map((w) => def.fields[4].options[w]).join(', ')}` : (r.data.date ? r.data.date + (r.data.yearly ? ', every year · ' : ' · ') : '') + (r.data.why ?? r.data.poet ?? (r.data.a && { hg: `${r.data.a.hg} / ${r.data.b.hg}` }) ?? (r.data.emoji && { hg: r.data.emoji }) ?? r.data.him ?? r.data.body ?? { hg: '' }).hg.slice(0, 110))))) : [h('li', { class: 'item' }, 'Nothing found.')]));
  };
  search.oninput = draw; for (const [, e] of filters) e.onchange = draw; draw();
  const open = (r) => { main.replaceChildren(...editor(kind, r)); scrollTo(0, 0); };
  return [head(def.label, def.hint, !def.fixed && can('editor') && [me.bulk.includes(kind) && h('button', { onclick: () => { main.replaceChildren(...bulk(kind)); scrollTo(0, 0); } }, 'Add many at once'), h('button', { class: 'pri', onclick: () => open(null) }, 'Add new')]),
    h('div', { class: 'row' }, h('div', {}, search), filters.map(([, e]) => h('div', {}, e)), count), h('p', {}, '\u00a0'), box];
}
// ---------- many at once ----------
const save = (blob, name) => { const u = URL.createObjectURL(blob); h('a', { href: u, download: name }).click(); setTimeout(() => URL.revokeObjectURL(u), 5000); };
function bulk(kind) {
  const def = me.kinds[kind], out = h('div', { class: 'stack' }), plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`;
  const pick = h('input', { type: 'file', accept: '.xlsx,.csv', 'aria-label': 'Filled-in file', hidden: true });
  pick.onchange = run(async () => {
    const f = pick.files[0]; pick.value = ''; if (!f) return;
    if (f.size > 2.5e6) throw new Error('This file is too big. Split it in two.');
    out.replaceChildren(h('p', { class: 'mut' }, 'Checking…'));
    let file, rows;
    try {
      file = await new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(r.result.slice(r.result.indexOf(',') + 1)); r.onerror = () => no(new Error('The file could not be read')); r.readAsDataURL(f); });
      rows = (await api('POST', `/bulk/${kind}/check`, { file })).rows;
    } catch (e) { out.replaceChildren(h('p', { class: 'card err', role: 'alert' }, e.message)); return; }
    show(f.name, file, rows);
  });
  const NAME = { ok: 'Ready', error: 'Has a mistake', exists: 'Already there', example: 'Example row' };
  const show = (name, file, rows) => {
    const by = (s) => rows.filter((r) => r.state === s), good = by('ok').length, bad = by('error').length;
    const status = sel({ live: 'Live (goes out with the next publish)', draft: 'Draft (stays out of the app)' }, 'live'), filter = sel({ '': `All (${rows.length})`, ...Object.fromEntries(Object.entries(NAME).filter(([s]) => by(s).length).map(([s, l]) => [s, `${l} (${by(s).length})`])) }, '', { 'aria-label': 'Show' });
    const list = h('ul', { class: 'list' });
    const draw = () => list.replaceChildren(...rows.filter((r) => !filter.value || r.state === filter.value).map((r) => h('li', { class: 'item' }, h('div', { class: 'row' }, h('span', { class: 'tag ' + r.state }, NAME[r.state]), h('span', { class: 'mut small' }, `Row ${r.line}`)),
      h('b', { class: 'lines', lang: 'hi' }, r.text || '(empty)'), r.state !== 'example' && r.roman !== r.text && h('span', { class: 'lines mut' }, r.roman), r.errors.length > 0 && h('span', { class: 'err' }, r.errors.join('\n')), r.notes.length > 0 && h('span', { class: 'mut small' }, r.notes.join(' · ')))));
    filter.onchange = draw; draw();
    out.replaceChildren(h('div', { class: 'card stack' }, h('h2', {}, name), h('p', {}, good ? `${plural(good, 'row')} ready to add.${bad ? ` ${plural(bad, 'row')} with a mistake will be left out: correct them in the file and upload it again.` : ''}` : rows.length ? 'Nothing in this file can be added yet. The reason stands on each row below.' : 'This file has no filled-in rows.'),
      good > 0 && h('div', { class: 'two' }, field('Add them as', status), h('div', {})),
      good > 0 && h('div', {}, h('button', { class: 'pri', onclick: run(async () => { const r = await api('POST', `/bulk/${kind}/save`, { file, status: status.value }); toast(`${plural(r.count, 'item')} added.${status.value === 'live' ? ' Publish to send them to the app.' : ''}`); route(); }) }, `Add ${plural(good, 'item')}`))),
      rows.length > 0 && h('div', { class: 'row' }, h('div', {}, filter)), rows.length > 0 && list);
  };
  return [head(`${def.label}: add many at once`, 'Fill in a sheet, upload it, check every row, then add them all with one click.', h('button', { onclick: route }, 'Back')),
    h('div', { class: 'card stack' }, h('h2', {}, '1. Download the template'), h('p', { class: 'mut' }, 'It opens in Excel and Google Sheets. It has example rows and a Help page.'), h('div', {}, h('button', { onclick: run(async () => {
      const r = await fetch(`/admin/api/bulk/${kind}`, { headers: { 'x-humdono': '1' } }); if (!r.ok) throw new Error('The template could not be downloaded'); save(await r.blob(), `humdono-${kind}.xlsx`);
    }) }, 'Download template'))),
    h('div', { class: 'card stack' }, h('h2', {}, '2. Upload the filled-in file'), h('p', { class: 'mut' }, 'Nothing is saved yet. You see first which rows are right and what is wrong with the others.'), pick, h('div', {}, h('button', { class: 'pri', onclick: () => pick.click() }, 'Upload file'))), out];
}

function editor(kind, r) {
  const def = me.kinds[kind], get = {}, cur = r?.data ?? {}, ro = !can('editor');
  const err = h('p', { class: 'err', role: 'alert' });
  const preview = h('div', { class: 'lock', 'aria-label': 'How it will look on the phone' });
  const body = def.fields.map((f) => {
    const v = cur[f.name];
    if (f.type === 'text2' || f.type === 'long2') {
      const mk = (l) => h('textarea', { class: f.type === 'long2' && 'long', maxlength: f.max, lang: l === 'hi' ? 'hi' : 'hi-Latn', value: v?.[l] ?? '', disabled: ro });
      const a = mk('hg'), b = mk('hi'); get[f.name] = () => ({ hg: a.value, hi: b.value });
      return h('div', { class: 'two' }, field(`${f.label} (Hindi in Roman letters)`, a), field(`${f.label} (Hindi in Devanagari)`, b));
    }
    if (f.type === 'multi') {
      const c = Object.entries(f.options).map(([k, l]) => [k, l, h('input', { type: 'checkbox', checked: !!v?.includes(k), disabled: ro })]);
      get[f.name] = () => c.filter((x) => x[2].checked).map((x) => x[0]);
      return h('fieldset', {}, h('legend', {}, f.label), h('div', { class: 'checks' }, c.map(([, l, i]) => h('label', { class: 'check' }, i, l))));
    }
    if (f.type === 'bool') { const i = h('input', { type: 'checkbox', checked: !!v, disabled: ro }); get[f.name] = () => i.checked; return h('label', { class: 'check' }, i, f.label); }
    if (f.type === 'date') { const i = h('input', { type: 'date', value: v ?? '', required: true, disabled: ro }); get[f.name] = () => i.value; return field(f.label, i); }
    if (f.type === 'text') { const i = h('input', { type: 'text', maxlength: f.max, value: v ?? '', disabled: ro }); get[f.name] = () => i.value; return field(f.label, i); }
    if (f.type === 'number') { const i = h('input', { type: 'number', min: f.min, max: f.max, value: v ?? f.min, disabled: ro }); get[f.name] = () => (i.value === '' ? null : Number(i.value)); return field(f.label, i); }
    const s = sel(f.options, v ?? Object.keys(f.options)[0], { disabled: ro }); get[f.name] = () => s.value; return field(f.label, s);
  });
  const id = h('input', { value: r?.id ?? '', disabled: !!r, placeholder: 'for example h-chai-2', pattern: '[a-z0-9][a-z0-9\\-]{0,39}', maxlength: 40, required: true });
  const status = sel({ live: 'Live (goes out with the next publish)', draft: 'Draft (stays out of the app)' }, r?.status ?? 'draft', { disabled: ro });
  const back = () => { dirty = false; route(); };
  const collect = () => Object.fromEntries(Object.entries(get).map(([k, g]) => [k, g()]));
  const draw = () => { if (kind !== 'nudge') return; const d = collect(); preview.replaceChildren(h('div', {}, h('small', {}, 'Humdono · now'), h('b', {}, fill(d.title.hg) || 'Title'), fill(d.body.hg) || 'Message')); };
  const form = h('form', { class: 'stack', oninput: () => { dirty = true; draw(); }, onsubmit: run(async () => {
    err.textContent = '';
    try {
      const x = await api('PUT', `/items/${kind}/${encodeURIComponent(r?.id ?? id.value.trim())}`, { data: collect(), status: status.value, create: !r, base: r?.updated_at });
      dirty = false; toast(['Saved. Publish to send it to the app.', ...x.warnings].join('\n')); route();
    } catch (e) { err.textContent = e.message; throw e; }
  }) }, h('div', { class: 'card stack' }, !r && field('ID (cannot be changed later)', id), body, !def.fixed && field('Status', status)),
    kind === 'nudge' && preview, err,
    h('div', { class: 'row' }, !ro && h('button', { class: 'pri' }, 'Save'), kind !== 'config' && h('button', { type: 'button', onclick: back }, 'Back'),
      r && !def.fixed && !ro && h('button', { type: 'button', class: 'bad', onclick: run(async () => { if (!confirm('Delete this? Older versions will still have it.')) return; await api('DELETE', `/items/${kind}/${r.id}`); toast('Deleted.'); back(); }) }, 'Delete')));
  draw();
  return [head(r ? (cur.title ?? cur.name ?? cur.text)?.hg ?? def.label : `New: ${def.label}`, def.hint), form];
}

// ---------- publish ----------
async function publish() {
  const d = await api('GET', '/publish'), note = h('input', { placeholder: 'for example: 5 new Diwali tasks', maxlength: 200, required: true });
  return [head('Publish', 'Sends your saved content to the app. Phones pick it up the next time the app opens online.'),
    d.problems.length > 0 && h('div', { class: 'card err' }, d.problems.join('\n')),
    h('div', { class: 'card stack' }, d.changes.length ? [table(['Item', 'Change'], d.changes.map((c) => [`${me.kinds[c.kind].label}: ${c.id}`, c.change])),
      can('owner') ? h('form', { class: 'stack', onsubmit: run(async () => { const r = await api('POST', '/publish', { note: note.value }); toast(`v${r.version} is live.`); route(); }) }, field('What changed', note), h('div', {}, h('button', { class: 'pri', disabled: d.problems.length > 0 }, 'Publish to app'))) : h('p', { class: 'mut' }, 'Only an owner can publish.')] : h('p', {}, 'Everything is live. Nothing is waiting.')),
    can('editor') && h('div', { class: 'card stack' }, h('h2', {}, 'Content file'), h('p', { class: 'mut' }, 'Keep a copy, or edit a lot of content at once and upload it again.'), h('div', { class: 'row' },
      h('button', { onclick: run(async () => { const u = URL.createObjectURL(new Blob([JSON.stringify(await api('GET', '/export'), null, 1)], { type: 'application/json' })); h('a', { href: u, download: 'humdono-content.json' }).click(); setTimeout(() => URL.revokeObjectURL(u), 5000); }) }, 'Download'),
      can('owner') && (() => { const i = h('input', { type: 'file', accept: '.json', 'aria-label': 'Content file', hidden: true, onchange: run(async () => { const f = i.files[0]; if (!f || !confirm('Items in the file will replace the ones here. Nothing goes live until you publish.')) return; let j; try { j = JSON.parse(await f.text()); } catch { throw new Error('That file is not JSON'); } const r = await api('POST', '/import', j); toast(`${r.count} items added. Now publish them.`); route(); }) }); return [i, h('button', { onclick: () => i.click() }, 'Upload a file')]; })())),
    h('h2', {}, 'Version history'), h('ul', { class: 'list' }, d.versions.map((v, i) => h('li', { class: 'item' }, h('b', {}, `v${v.id} · ${v.note}`), h('span', { class: 'mut small' }, `${when(v.at)} · ${v.by}`),
      i === 0 ? h('span', { class: 'small' }, 'Live now') : can('owner') && h('div', {}, h('button', { onclick: run(async () => { if (!confirm(`Make v${v.id} live now? Changes you have not published will be lost.`)) return; await api('POST', '/rollback/' + v.id); toast('The older version is live.'); route(); }) }, 'Restore this version')))))];
}

// ---------- others ----------
const KIND = { bug: 'Problem', idea: 'Idea', other: 'Other' };
const feedbackItem = (f, redo, who) => h('li', { class: 'item' + (f.done ? ' off' : '') }, h('span', { class: 'mut small' }, [KIND[f.kind], when(f.at), `build ${f.build || '?'}`, f.phone].filter(Boolean).join(' · ')), h('p', { class: 'lines' }, f.text), who,
  can('editor') && h('div', { class: 'row' }, h('button', { onclick: run(async () => { await api('POST', '/feedback/' + f.id, { done: !f.done }); redo(); }) }, f.done ? 'Reopen' : 'Done'), h('button', { class: 'bad', onclick: run(async () => { if (!confirm('Delete this feedback for good?')) return; await api('DELETE', '/feedback/' + f.id); redo(); }) }, 'Delete')));
const openPerson = (id) => run(async () => { main.replaceChildren(...(await personPage(id)).filter(Boolean)); scrollTo(0, 0); });
const mail = (email) => h('a', { href: `mailto:${encodeURIComponent(email).replace('%40', '@')}?subject=Humdono` }, 'Write an email');
let fbShow = { kind: 'all', state: 'all' };
async function feedback() {
  const rows = await api('GET', '/feedback'), list = h('ul', { class: 'list' }), count = h('span', { class: 'mut small' });
  const kind = sel({ all: 'Type: all', ...KIND }, fbShow.kind, { 'aria-label': 'Type' }), state = sel({ all: 'New and done: all', new: 'New', done: 'Done' }, fbShow.state, { 'aria-label': 'State' });
  const draw = () => {
    fbShow = { kind: kind.value, state: state.value }; const l = rows.filter((f) => (kind.value === 'all' || f.kind === kind.value) && (state.value === 'all' || !!f.done === (state.value === 'done')));
    count.textContent = `${l.length} ${l.length === 1 ? 'message' : 'messages'}`; list.hidden = !l.length;
    list.replaceChildren(...l.map((f) => feedbackItem(f, route, !f.user ? h('span', { class: 'mut small' }, 'No email given') : f.user.id ? h('div', { class: 'row' }, h('b', {}, f.user.email), h('button', { onclick: openPerson(f.user.id) }, `User ${f.user.code}`), mail(f.user.email)) : h('span', { class: 'mut small' }, `User ${f.user.code}`))));
  };
  kind.onchange = state.onchange = draw; draw();
  return [head('Feedback', 'Sent from inside the app. People choose whether to add their email.'), rows.length ? [h('div', { class: 'row filters' }, h('div', {}, kind), h('div', {}, state), count), list] : h('div', { class: 'card' }, 'No feedback yet.')].flat();
}

// ---------- users ----------
let seek = { q: '', show: 'all' };
async function people() {
  const q = h('input', { type: 'search', placeholder: 'Email or user code', 'aria-label': 'Search', value: seek.q }), show = sel({ all: 'Users: all', open: 'With open feedback', month: 'Active in the last 30 days', blocked: 'Blocked' }, seek.show, { 'aria-label': 'Show' });
  const list = h('ul', { class: 'list' }), count = h('span', { class: 'mut small' }), none = h('div', { class: 'card', hidden: true }), lone = h('div', { class: 'card stack', hidden: true });
  let turn = 0, wait;
  const load = async () => {
    const mine = ++turn; seek = { q: q.value, show: show.value };
    const d = await api('GET', `/people?${new URLSearchParams(seek)}`); if (mine !== turn) return;
    count.textContent = d.found > d.list.length ? `${d.list.length} of ${d.found}. Search to narrow it down.` : `${d.found} ${d.found === 1 ? 'user' : 'users'}, ${d.logins} ${d.logins === 1 ? 'login' : 'logins'}`;
    list.hidden = !(none.hidden = d.list.length > 0); lone.hidden = !d.login || d.list.some((p) => p.email === q.value.trim().toLowerCase()); lone.replaceChildren(h('p', {}, 'This email has a login, but the person has not shared it for help.'), h('div', {}, dropLogin(q.value.trim().toLowerCase(), load)));
    none.textContent = d.total ? 'Nobody fits this search.' : 'Nobody has added an email yet. The field is in the app from version 1.9.0.';
    list.replaceChildren(...d.list.map((p) => h('li', {}, h('button', { class: 'item', onclick: openPerson(p.id) }, h('div', { class: 'row' }, h('b', { class: 'hash' }, p.email), p.blocked ? h('span', { class: 'tag error' }, 'Blocked') : null, p.open > 0 && h('span', { class: 'badge' }, `${p.open} open`)),
      h('span', { class: 'mut small' }, [`User ${p.code}`, `build ${p.build || '?'}`, p.phone, `last seen ${when(p.seen)}`].filter(Boolean).join(' · ')), p.note && h('span', { class: 'small' }, p.note)))));
  };
  q.oninput = () => { clearTimeout(wait); wait = setTimeout(run(load), 250); }; show.onchange = run(load); await load();
  return [head('Users', 'People who gave their email so that you can help them. Chats, photos and period data are not visible here or anywhere else in this panel.'), h('div', { class: 'row filters' }, h('div', {}, q), h('div', {}, show), count), lone, list, none];
}
const dropLogin = (email, then) => h('button', { class: 'bad', onclick: run(async () => {
  if (!confirm('Remove this login? Only do this if somebody else took this email, or the person asked for it. They can no longer log in on a new phone until they make a new login in their old app. Without the old phone, the backup is lost to them.')) return;
  await api('POST', '/logins/remove', { email }); toast('Login removed.'); await then();
}) }, 'Remove login');
async function personPage(id) {
  const p = await api('GET', '/people/' + id), note = h('textarea', { maxlength: 1000, value: p.note, placeholder: 'Only your team sees this', oninput: () => (dirty = true) }), redo = openPerson(id);
  const save = (blocked) => run(async () => { await api('PUT', '/people/' + id, { blocked, note: note.value }); dirty = false; toast(blocked !== !!p.blocked ? (blocked ? 'Blocked.' : 'Unblocked.') : 'Saved.'); redo(); });
  const line = (a, b) => h('tr', {}, h('td', { class: 'mut' }, a), h('td', { class: 'hash' }, b));
  return [head(p.email, `User ${p.code}. The same code stands in their app under Settings, My email.`, h('button', { onclick: route }, 'Back')),
    h('div', { class: 'card stack' }, p.blocked ? h('p', { class: 'err' }, 'Blocked: this user cannot send feedback under this email.') : null,
      h('table', {}, h('tbody', {}, line('Email', `${p.email} (typed by the user, not confirmed)`), line('App', `build ${p.build || '?'}, ${p.lang === 'hg' ? 'Hinglish' : 'English'}`), line('Phone', p.phone || 'not known'), line('Added', when(p.at)), line('Last seen', when(p.seen)), line('Login', p.login ? `made ${when(p.login.at)}, last backup ${when(p.login.seen)}` : 'none'))),
      h('div', { class: 'row' }, mail(p.email), h('button', { onclick: run(async () => { await navigator.clipboard.writeText(p.email); toast('Email copied.'); }) }, 'Copy email'), p.login && dropLogin(p.email, redo))),
    h('div', { class: 'card stack' }, field('Note', note), h('div', { class: 'row' }, h('button', { class: 'pri', onclick: save(!!p.blocked) }, 'Save note'),
      h('button', { onclick: (e) => { if (p.blocked || confirm('Block this user? They can still use the app and chat, but cannot send feedback under this email.')) save(!p.blocked)(e); } }, p.blocked ? 'Unblock' : 'Block'),
      h('button', { class: 'bad', onclick: run(async () => { if (!confirm('Delete this user? The email, note and phone details are removed. Their app keeps working, and what they wrote stays without a name.')) return; await api('DELETE', '/people/' + id); dirty = false; toast('Deleted.'); route(); }) }, 'Delete user'))),
    h('h2', {}, 'Feedback from this user'), p.list.length ? h('ul', { class: 'list' }, p.list.map((f) => feedbackItem(f, redo))) : h('p', { class: 'mut' }, 'None yet.')];
}
async function codes() {
  const rows = await api('GET', '/codes'), n = (v, max) => h('input', { type: 'number', min: 1, max, value: v, required: true });
  const count = n(1, 200), days = n(365, 3660), uses = n(1, 10000), note = h('input', { maxlength: 100, placeholder: 'for example: testers' });
  return [head('Premium codes', 'For testers and gifts. One code covers both partners. Play Store payments are not connected yet.'),
    h('form', { class: 'card stack', onsubmit: run(async () => { const r = await api('POST', '/codes', { count: +count.value, days: +days.value, uses: +uses.value, note: note.value }); toast(`${r.codes.length} ${r.codes.length === 1 ? 'code' : 'codes'} created.`); route(); }) }, h('div', { class: 'two' }, field('How many codes', count), field('Days of premium', days), field('Couples per code', uses), field('Note', note)), h('div', {}, h('button', { class: 'pri' }, 'Create codes'))),
    rows.length > 0 && h('div', { class: 'card scroll' }, h('table', {}, h('thead', {}, h('tr', {}, ['Code', 'Days', 'Uses left', 'Note', ''].map((x) => h('th', {}, x)))), h('tbody', {}, rows.map((c) => h('tr', {}, h('td', {}, h('code', {}, c.code.match(/.{4}/g).join('-'))), h('td', {}, String(c.days)), h('td', {}, String(c.uses_left)), h('td', {}, c.note), h('td', {}, h('button', { class: 'bad', onclick: run(async () => { if (!confirm('Delete this code? People who already used it keep their premium.')) return; await api('DELETE', '/codes/' + c.code); route(); }) }, 'Delete')))))))];
}
const ROLES = { viewer: 'Viewer: can only look', editor: 'Editor: can write content', owner: 'Owner: can do everything' };
async function users() {
  const rows = await api('GET', '/users'), email = h('input', { type: 'email', required: true }), pw = h('input', { type: 'password', minlength: 12, required: true, autocomplete: 'new-password' }), role = sel(ROLES, 'editor');
  return [head('Team', 'Who can open this admin panel.'), h('ul', { class: 'list' }, rows.map((u) => { const s = sel(ROLES, u.role, { 'aria-label': 'Role', disabled: u.email === me.email }); const save = (active) => run(async () => { await api('PUT', '/users/' + u.id, { role: s.value, active }); toast('Updated.'); route(); });
    s.onchange = save(!!u.active); return h('li', { class: 'item' + (u.active ? '' : ' off') }, h('b', {}, u.email, !u.active && ' (blocked)'), h('div', { class: 'row' }, h('div', {}, s), u.email !== me.email && h('button', { onclick: save(!u.active) }, u.active ? 'Block access' : 'Allow access'), u.email !== me.email && !!u.twofa && h('button', { onclick: run(async () => { if (!confirm('Remove their 2-step login? Only do this if they lost their phone.')) return; await api('PUT', '/users/' + u.id, { role: s.value, active: !!u.active, reset2fa: true }); route(); }) }, 'Remove 2-step'))); })), h('p', {}, '\u00a0'),
    h('form', { class: 'card stack', onsubmit: run(async () => { await api('POST', '/users', { email: email.value, password: pw.value, role: role.value }); toast('Added to the team.'); route(); }) }, h('h2', {}, 'New member'), h('div', { class: 'two' }, field('Email', email), field('Password (12+ characters)', pw), field('Role', role)), h('div', {}, h('button', { class: 'pri' }, 'Add')))];
}
// ---------- the app file on the website ----------
let uploading = false;
async function apkPage() {
  const d = await api('GET', '/apk'), live = d.list.find((a) => a.live), mb = (n) => `${(n / 1e6).toFixed(1)} MB`;
  const pick = h('input', { type: 'file', accept: '.apk', hidden: true, 'aria-label': 'APK file' }), state = h('div', { class: 'stack', role: 'status' }), btn = h('button', { class: 'pri', onclick: () => pick.click() }, 'Upload APK');
  pick.onchange = run(async () => {
    const f = pick.files[0]; pick.value = ''; if (!f || uploading) return;
    if (!/\.apk$/i.test(f.name)) throw new Error('Choose the .apk file.');
    if (f.size > d.max) throw new Error(`This file is too big. The limit is ${d.max / 1e6} MB.`);
    const bar = h('progress', { max: f.size, value: 0, 'aria-label': 'Upload' }), text = h('p', {}, 'Starting…'); uploading = dirty = true; btn.disabled = true; state.replaceChildren(bar, text);
    try {
      const { id } = await api('POST', '/apk', { size: f.size });
      for (let n = 0; n * d.piece < f.size; n++) {
        const body = f.slice(n * d.piece, (n + 1) * d.piece);
        for (let tries = 1; ; tries++) {
          let r = null; try { r = await fetch(`/admin/api/apk/${id}/${n}`, { method: 'PUT', headers: { 'x-humdono': '1', 'content-type': 'application/octet-stream' }, body }); } catch { /* the line dropped */ }
          if (r?.ok) break;
          if ((r && r.status < 500) || tries === 5) throw new Error((await r?.json().catch(() => null))?.error || 'The connection was lost. Please upload the file again.');
          text.textContent = 'The connection is weak. Trying again…'; await new Promise((ok) => setTimeout(ok, tries * 1500));
        }
        const done = Math.min(f.size, (n + 1) * d.piece); bar.value = done; text.textContent = `${mb(done)} of ${mb(f.size)}. Keep this page open.`;
      }
      text.textContent = 'Checking the signature and the version…'; const a = await api('POST', `/apk/${id}/finish`);
      uploading = dirty = false; toast(`Version ${a.version} is ready. Press “Put on website” to offer it.`); if (location.hash === '#apk') await route();
    } catch (e) { state.replaceChildren(h('p', { class: 'err', role: 'alert' }, e.message)); } finally { uploading = dirty = false; btn.disabled = false; }
  });
  const set = (a, on) => run(async () => {
    if (on && live && a.code < live.code && !confirm(`Version ${a.version} is older than ${live.version}. People who already have ${live.version} cannot install it. Go on?`)) return;
    if (!on && !confirm('Take the download off the website?')) return;
    await api('POST', `/apk/${a.id}/live`, { on }); toast(on ? `Version ${a.version} is on the website.` : 'The website offers no download now.'); route();
  });
  return [head('App download', 'The app file that people get from your website.', h('button', { onclick: () => open('/', '_blank', 'noopener') }, 'Open website')),
    h('div', { class: 'card stack' }, h('h2', {}, live ? `Version ${live.version} is on the website` : 'No download on the website yet'), h('p', { class: 'mut' }, 'Upload the new APK, then put it on the website. Only a release build signed with the Humdono key is accepted.'), pick, h('div', {}, btn), state),
    d.list.length > 0 && h('ul', { class: 'list' }, d.list.map((a) => h('li', { class: 'item' }, h('div', { class: 'row' }, h('b', {}, `Version ${a.version}`), a.live && h('span', { class: 'tag ok' }, 'On website')),
      h('span', { class: 'mut small' }, `Build ${a.code} · ${mb(a.size)} · ${when(a.at)} · ${a.by} · ${a.downloads} ${a.downloads === 1 ? 'download' : 'downloads'} started`), h('code', { class: 'hash small mut' }, `SHA-256 ${a.sha256}`),
      h('div', { class: 'row' }, a.live ? h('button', { onclick: set(a, false) }, 'Take off website') : [h('button', { class: 'pri', onclick: set(a, true) }, 'Put on website'), h('button', { class: 'bad', onclick: run(async () => { if (!confirm(`Delete version ${a.version}?`)) return; await api('DELETE', `/apk/${a.id}`); toast('Deleted.'); route(); }) }, 'Delete')])))),
    h('p', { class: 'mut small' }, `The server keeps ${d.keep} versions. A new upload removes the oldest one that is not on the website. App files are not part of the daily backup.`)];
}
async function auditPage() {
  const rows = await api('GET', '/audit');
  return [head('Activity log', 'The last 300 actions.'), h('div', { class: 'card scroll' }, h('table', {}, h('tbody', {}, rows.map((r) => h('tr', {}, h('td', { class: 'mut' }, when(r.at)), h('td', {}, r.who), h('td', {}, r.action), h('td', {}, r.detail))))))];
}
async function account() {
  const two = await api('GET', '/2fa'), tp = h('input', { type: 'password', autocomplete: 'current-password', required: true }), box = h('div', { class: 'stack' });
  const twoForm = h('form', { class: 'card stack', onsubmit: run(async () => {
    if (two.on) { await api('POST', '/2fa/disable', { password: tp.value }); toast('2-step login is off.'); return route(); }
    const s = await api('POST', '/2fa/start', { password: tp.value }), code = h('input', { inputmode: 'numeric', maxlength: 7 });
    box.replaceChildren(h('p', {}, 'In Google Authenticator, choose “Enter a setup key” and type this key:'), h('code', {}, s.secret.match(/.{4}/g).join(' ')), h('a', { href: s.link }, 'Authenticator on this same phone? Tap here'), field('The 6-digit code from the app', code),
      h('div', {}, h('button', { type: 'button', class: 'pri', onclick: run(async () => { await api('POST', '/2fa/enable', { code: code.value }); toast('2-step login is on.'); route(); }) }, 'Turn on')));
  }) }, h('h2', {}, '2-step login'), h('p', { class: 'mut' }, two.on ? 'On. Logging in also needs a code from your phone.' : 'Keeps others out even if your password is stolen.'), field('Password', tp), h('div', {}, h('button', {}, two.on ? 'Turn off' : 'Start setup')), box);
  const a = h('input', { type: 'password', autocomplete: 'current-password', required: true }), b = h('input', { type: 'password', autocomplete: 'new-password', minlength: 12, required: true });
  return [head('My account', me.email, h('button', { onclick: run(async () => { await api('POST', '/logout'); me = null; login(); }) }, 'Logout')),
    h('form', { class: 'card stack', onsubmit: run(async (e) => { await api('POST', '/password', { old: a.value, new: b.value }); toast('Password changed. Other devices were logged out.'); e.target.reset(); }) }, field('Current password', a), field('New password (12+ characters)', b), h('div', {}, h('button', { class: 'pri' }, 'Change password'))), twoForm];
}
start().catch(() => login());
