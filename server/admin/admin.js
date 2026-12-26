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
  if (r.status === 401 && path !== '/login') { me = null; login(); throw new Error('Login khatam ho gaya. Dobara login karo.'); }
  if (!r.ok) throw Object.assign(new Error(j.error || 'Kuch gadbad hui'), j);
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
    h('h1', {}, 'Admin login'), field('Email', email), field('Password', pw), codeBox, h('button', { class: 'pri' }, 'Login karo'))));
  email.focus();
}

const PAGES = {
  dashboard: ['Dashboard', dashboard], task: ['Care kaam', () => items('task')], nudge: ['Notification aur popup', () => items('nudge')],
  lesson: ['Lessons', () => items('lesson')], question: ['Roz ka sawaal', () => items('question')], idea: ['Date aur gift ideas', () => items('idea')], event: ['Tyohaar', () => items('event')], love: ['Pyar ke message', () => items('love')], wish: ['Khana aur farmaish', () => items('wish')], shayari: ['Shayari', () => items('shayari')], phase: ['Cycle ke shabd', () => items('phase')], page: ['Privacy aur niyam', () => items('page')],
  config: ['App settings', () => items('config')], publish: ['Publish', publish], feedback: ['Feedback', feedback],
  codes: ['Premium codes', codes, 'owner'], users: ['Team', users, 'owner'], audit: ['Kisne kya kiya', auditPage, 'owner'], account: ['Mera account', account],
};
let main, dirty = false;
async function route() {
  if (!me) return;
  if (dirty && !confirm('Save nahi kiya hua badlaav chhod dein?')) return;
  dirty = false;
  const id = Object.hasOwn(PAGES, location.hash.slice(1)) ? location.hash.slice(1) : 'dashboard';
  document.querySelectorAll('nav a').forEach((a) => a.hash === '#' + id ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
  main.replaceChildren(h('p', { class: 'mut' }, 'Khul raha hai…'));
  try { const kids = await PAGES[id][1](); if (me) main.replaceChildren(...[kids].flat().filter(Boolean)); } catch (e) { if (me) main.replaceChildren(h('p', { class: 'err' }, e.message), h('button', { onclick: route }, 'Dobara koshish karo')); }
  badges();
}
async function badges() {
  const p = await api('GET', '/publish').catch(() => null); const a = $('nav a[href="#publish"]'); if (!p || !a) return;
  a.querySelector('.badge')?.remove(); if (p.changes.length) a.append(h('span', { class: 'badge', title: 'Publish hona baaki' }, String(p.changes.length)));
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
  const tip = h('div', { class: 'tip', hidden: true }), svg = h('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': 'Chart, neeche table me wahi number hain' });
  for (const v of [0, max / 2, max]) svg.append(h('line', { class: 'grid', x1: L, x2: W - 8, y1: y(v), y2: y(v) }), h('text', { x: L - 6, y: y(v) + 4, 'text-anchor': 'end' }, String(v)));
  if (goal) svg.append(h('line', { class: 'goal', x1: L, x2: W - 8, y1: y(goal), y2: y(goal) }), h('text', { x: L + 4, y: y(goal) - 5 }, `Target ${goal}${unit}`));
  const has = points.map((p, i) => ({ ...p, i })).filter((p) => p.v != null);
  if (kind === 'line') { svg.append(h('path', { class: 'series', d: has.map((p, j) => `${j ? 'L' : 'M'}${x(p.i)} ${y(p.v)}`).join('') })); has.forEach((p) => svg.append(h('circle', { class: 'pt', cx: x(p.i), cy: y(p.v), r: 5 }))); }
  else has.forEach((p) => { const bw = Math.min(24, step - 2), hgt = hh * p.v / max, r = Math.min(4, hgt); if (hgt) svg.append(h('path', { class: 'bar', d: `M${x(p.i) - bw / 2} ${y(0)}v${-(hgt - r)}q0 ${-r} ${r} ${-r}h${bw - 2 * r}q${r} 0 ${r} ${r}v${hgt - r}z` })); });
  points.forEach((p, i) => {
    if (i % every === 0) svg.append(h('text', { x: x(i), y: H - 6, 'text-anchor': 'middle' }, p.short));
    const show = () => { tip.textContent = `${p.label}: ${p.v == null ? 'abhi data nahi' : p.v + unit}${p.note ? ` (${p.note})` : ''}`; tip.hidden = false; tip.style.left = `${Math.min(80, Math.max(20, x(i) / W * 100))}%`; tip.style.top = `${y(p.v ?? 0) / H * 100}%`; };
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
    head('Dashboard', 'Sirf un logon ki ginti jinhone anonymous ginti ki permission di. Kisi ek insaan ka data yahan nahi aata.'),
    d.pending > 0 && h('div', { class: 'card row' }, h('span', {}, `${d.pending} badlaav publish hona baaki hain.`), h('a', { href: '#publish' }, 'Dekho aur publish karo')),
    h('div', { class: 'stats' }, stat(w4.pct == null ? '–' : w4.pct + '%', 'hafte 4 me bhi active (target 25%)'), stat(d.installs, 'installs'), stat(d.opens, 'app khuli, 30 din'), stat(d.tasksDone, 'care kaam poore, 30 din'), stat(d.premium, 'premium couples'), stat(d.feedback, 'naye feedback')),
    h('div', { class: 'two' },
      h('section', { class: 'card' }, h('h2', {}, 'Kitne log tike'), h('p', { class: 'mut small' }, 'Install ke hafte baad kitne % ne us hafte app kholi'),
        chart(d.retention.map((r) => ({ short: 'H' + r.week, label: `Hafta ${r.week}`, v: r.pct, note: r.base ? `${r.kept}/${r.base}` : '' })), { kind: 'line', max: 100, unit: '%', goal: 25 }),
        h('details', {}, h('summary', {}, 'Table dekho'), table(['Hafta', 'Install', 'Active', '%'], d.retention.map((r) => [r.week, r.base, r.kept, r.pct ?? '–'])))),
      h('section', { class: 'card' }, h('h2', {}, 'Roz kitni baar khuli'), h('p', { class: 'mut small' }, 'Pichhle 30 din'),
        chart(days, { kind: 'bar', max: niceMax(Math.max(...days.map((x) => x.v))), every: 5 }),
        h('details', {}, h('summary', {}, 'Table dekho'), table(['Din', 'Kitni baar'], days.map((x) => [x.label, x.v]))))),
    h('div', { class: 'two' },
      h('section', { class: 'card' }, h('h2', {}, 'Notification ka asar'), h('p', { class: 'mut small' }, 'Kam khulne wale message ko badlo ya draft karo'), d.nudges.length ? table(['Message', 'Gaye', 'Khule', '%'], d.nudges.map((n) => [n.title, n.sent, n.open, n.sent ? Math.min(100, Math.round(n.open / n.sent * 100)) : '–'])) : h('p', {}, 'Abhi data nahi hai.')),
      h('section', { class: 'card' }, h('h2', {}, 'Sabse zyada kiye gaye kaam'), h('p', { class: 'mut small' }, 'Pichhle 30 din'), d.tasks.length ? table(['Kaam', 'Baar'], d.tasks.map((t) => [t.title, t.n])) : h('p', {}, 'Abhi data nahi hai.'))),
    h('p', { class: 'mut small' }, `Server par: ${d.backups} locked backup (${(d.backupBytes / 1048576).toFixed(1)} MB), ${d.relay} message raaste me. Live content v${d.version}. Premium ${d.premiumOpen ? 'abhi sabke liye free hai' : 'paid hai'}.`),
  ];
}

// ---------- content ----------
const fill = (s) => s.replaceAll('{partner}', 'Priya').replaceAll('{name}', 'Rahul').replaceAll('{count}', '7').replaceAll('{week}', '4');
async function items(kind) {
  const def = me.kinds[kind], rows = await api('GET', '/items/' + kind);
  if (kind === 'config') return editor(kind, rows[0]);
  const nameOf = (r) => (r.data.title ?? r.data.name ?? r.data.text).hg;
  const box = h('ul', { class: 'list' }), count = h('span', { class: 'mut small' });
  const search = h('input', { type: 'search', placeholder: 'Dhoondho', 'aria-label': 'Dhoondho' });
  const group = kind === 'nudge' ? def.fields.find((f) => f.name === 'trigger').options : kind === 'task' || kind === 'lesson' ? def.fields.find((f) => f.name === 'mode').options : null;
  const filter = group && sel({ '': 'Sab', ...group }, '', { 'aria-label': 'Filter' });
  const draw = () => {
    const s = search.value.toLowerCase(), f = filter?.value;
    const list = rows.filter((r) => JSON.stringify(r.data).toLowerCase().includes(s) && (!f || r.data[kind === 'nudge' ? 'trigger' : 'mode'] === f));
    count.textContent = `${list.length} item`;
    box.replaceChildren(...(list.length ? list.map((r) => h('li', {}, h('button', { class: 'item' + (r.status === 'draft' ? ' off' : ''), onclick: () => open(r) },
      h('b', {}, r.data.mode && h('span', { class: 'dot ' + r.data.mode }), nameOf(r), r.status === 'draft' && ' (draft)'),
      h('span', { class: 'mut small' }, kind === 'nudge' ? `${def.fields[2].options[r.data.trigger]} · ${def.fields[4].options[r.data.principle]}` : kind === 'task' ? `${r.data.minutes} min · ${r.data.when.map((w) => def.fields[4].options[w]).join(', ')}` : (r.data.date ? r.data.date + (r.data.yearly ? ', har saal · ' : ' · ') : '') + (r.data.why ?? r.data.poet ?? (r.data.emoji && { hg: r.data.emoji }) ?? r.data.him ?? r.data.body ?? { hg: '' }).hg.slice(0, 110))))) : [h('li', { class: 'item' }, 'Kuch nahi mila.')]));
  };
  search.oninput = draw; if (filter) filter.onchange = draw; draw();
  const open = (r) => { main.replaceChildren(...editor(kind, r)); scrollTo(0, 0); };
  return [head(def.label, def.hint, !def.fixed && can('editor') && h('button', { class: 'pri', onclick: () => open(null) }, 'Naya jodo')),
    h('div', { class: 'row' }, h('div', {}, search), filter && h('div', {}, filter), count), h('p', {}, '\u00a0'), box];
}
function editor(kind, r) {
  const def = me.kinds[kind], get = {}, cur = r?.data ?? {}, ro = !can('editor');
  const err = h('p', { class: 'err', role: 'alert' });
  const preview = h('div', { class: 'lock', 'aria-label': 'Phone par aisa dikhega' });
  const body = def.fields.map((f) => {
    const v = cur[f.name];
    if (f.type === 'text2' || f.type === 'long2') {
      const mk = (l) => h('textarea', { class: f.type === 'long2' && 'long', maxlength: f.max, lang: l === 'hi' ? 'hi' : 'hi-Latn', value: v?.[l] ?? '', disabled: ro });
      const a = mk('hg'), b = mk('hi'); get[f.name] = () => ({ hg: a.value, hi: b.value });
      return h('div', { class: 'two' }, field(`${f.label} (Hinglish)`, a), field(`${f.label} (हिंदी)`, b));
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
  const id = h('input', { value: r?.id ?? '', disabled: !!r, placeholder: 'jaise h-chai-2', pattern: '[a-z0-9][a-z0-9\\-]{0,39}', maxlength: 40, required: true });
  const status = sel({ live: 'Live (agle publish me jayega)', draft: 'Draft (app me nahi jayega)' }, r?.status ?? 'draft', { disabled: ro });
  const back = () => { dirty = false; route(); };
  const collect = () => Object.fromEntries(Object.entries(get).map(([k, g]) => [k, g()]));
  const draw = () => { if (kind !== 'nudge') return; const d = collect(); preview.replaceChildren(h('div', {}, h('small', {}, 'Humdono · abhi'), h('b', {}, fill(d.title.hg) || 'Title'), fill(d.body.hg) || 'Message')); };
  const form = h('form', { class: 'stack', oninput: () => { dirty = true; draw(); }, onsubmit: run(async () => {
    err.textContent = '';
    try {
      const x = await api('PUT', `/items/${kind}/${encodeURIComponent(r?.id ?? id.value.trim())}`, { data: collect(), status: status.value, create: !r, base: r?.updated_at });
      dirty = false; toast(['Save ho gaya. App me bhejne ke liye Publish karo.', ...x.warnings].join('\n')); route();
    } catch (e) { err.textContent = e.message; throw e; }
  }) }, h('div', { class: 'card stack' }, !r && field('ID (baad me nahi badlega)', id), body, !def.fixed && field('Status', status)),
    kind === 'nudge' && preview, err,
    h('div', { class: 'row' }, !ro && h('button', { class: 'pri' }, 'Save karo'), kind !== 'config' && h('button', { type: 'button', onclick: back }, 'Wapas'),
      r && !def.fixed && !ro && h('button', { type: 'button', class: 'bad', onclick: run(async () => { if (!confirm('Ise hata dein? Purane version me ye bacha rahega.')) return; await api('DELETE', `/items/${kind}/${r.id}`); toast('Hata diya.'); back(); }) }, 'Hatao')));
  draw();
  return [head(r ? (cur.title ?? cur.name ?? cur.text)?.hg ?? def.label : `Naya: ${def.label}`, def.hint), form];
}

// ---------- publish ----------
async function publish() {
  const d = await api('GET', '/publish'), note = h('input', { placeholder: 'jaise: Diwali ke 5 naye kaam', maxlength: 200, required: true });
  return [head('Publish', 'Save kiya hua content yahan se app me jaata hai. Phone agli baar internet par khulne par naya content le leta hai.'),
    d.problems.length > 0 && h('div', { class: 'card err' }, d.problems.join('\n')),
    h('div', { class: 'card stack' }, d.changes.length ? [table(['Kya', 'Badlaav'], d.changes.map((c) => [`${me.kinds[c.kind].label}: ${c.id}`, c.change])),
      can('owner') ? h('form', { class: 'stack', onsubmit: run(async () => { const r = await api('POST', '/publish', { note: note.value }); toast(`v${r.version} live hai.`); route(); }) }, field('Kya badla', note), h('div', {}, h('button', { class: 'pri', disabled: d.problems.length > 0 }, 'App me bhejo'))) : h('p', { class: 'mut' }, 'Sirf owner publish kar sakta hai.')] : h('p', {}, 'Sab kuch live hai. Koi badlaav baaki nahi.')),
    can('editor') && h('div', { class: 'card stack' }, h('h2', {}, 'Content ki file'), h('p', { class: 'mut' }, 'Apne paas copy rakho, ya bahut saara content ek saath badal kar wapas daalo.'), h('div', { class: 'row' },
      h('button', { onclick: run(async () => { const u = URL.createObjectURL(new Blob([JSON.stringify(await api('GET', '/export'), null, 1)], { type: 'application/json' })); h('a', { href: u, download: 'humdono-content.json' }).click(); setTimeout(() => URL.revokeObjectURL(u), 5000); }) }, 'Download karo'),
      can('owner') && (() => { const i = h('input', { type: 'file', accept: '.json', 'aria-label': 'Content file', hidden: true, onchange: run(async () => { const f = i.files[0]; if (!f || !confirm('File ke item yahan ke item ki jagah le lenge. Publish aap baad me karoge.')) return; let j; try { j = JSON.parse(await f.text()); } catch { throw new Error('File JSON nahi hai'); } const r = await api('POST', '/import', j); toast(`${r.count} item aa gaye. Ab Publish karo.`); route(); }) }); return [i, h('button', { onclick: () => i.click() }, 'File se daalo')]; })())),
    h('h2', {}, 'Purane version'), h('ul', { class: 'list' }, d.versions.map((v, i) => h('li', { class: 'item' }, h('b', {}, `v${v.id} · ${v.note}`), h('span', { class: 'mut small' }, `${when(v.at)} · ${v.by}`),
      i === 0 ? h('span', { class: 'small' }, 'Abhi live') : can('owner') && h('div', {}, h('button', { onclick: run(async () => { if (!confirm(`v${v.id} ko turant live kar dein? Abhi ke jo badlaav publish nahi hue wo hat jayenge.`)) return; await api('POST', '/rollback/' + v.id); toast('Purana version live hai.'); route(); }) }, 'Is par wapas jao')))))];
}

// ---------- others ----------
async function feedback() {
  const rows = await api('GET', '/feedback'), K = { bug: 'Dikkat', idea: 'Sujhav', other: 'Baaki' };
  return [head('Feedback', 'App ke andar se bheja gaya. Bhejne wale ki pehchaan nahi hoti.'), rows.length ? h('ul', { class: 'list' }, rows.map((f) => h('li', { class: 'item' + (f.done ? ' off' : '') }, h('span', { class: 'mut small' }, `${K[f.kind]} · ${when(f.at)} · build ${f.build || '?'}`), h('p', {}, f.text),
    can('editor') && h('div', { class: 'row' }, h('button', { onclick: run(async () => { await api('POST', '/feedback/' + f.id, { done: !f.done }); route(); }) }, f.done ? 'Phir kholo' : 'Ho gaya'), h('button', { class: 'bad', onclick: run(async () => { if (!confirm('Ye feedback hamesha ke liye hata dein?')) return; await api('DELETE', '/feedback/' + f.id); route(); }) }, 'Hatao'))))) : h('div', { class: 'card' }, 'Abhi koi feedback nahi aaya.')];
}
async function codes() {
  const rows = await api('GET', '/codes'), n = (v, max) => h('input', { type: 'number', min: 1, max, value: v, required: true });
  const count = n(1, 200), days = n(365, 3660), uses = n(1, 10000), note = h('input', { maxlength: 100, placeholder: 'jaise: testers' });
  return [head('Premium codes', 'Testers aur gift ke liye. Ek code dono partner ke liye chalta hai. Play Store payment alag se jodna baaki hai.'),
    h('form', { class: 'card stack', onsubmit: run(async () => { const r = await api('POST', '/codes', { count: +count.value, days: +days.value, uses: +uses.value, note: note.value }); toast(`${r.codes.length} code ban gaye.`); route(); }) }, h('div', { class: 'two' }, field('Kitne code', count), field('Kitne din ka premium', days), field('Ek code kitne couple chala sakte hain', uses), field('Note', note)), h('div', {}, h('button', { class: 'pri' }, 'Code banao'))),
    rows.length > 0 && h('div', { class: 'card scroll' }, h('table', {}, h('thead', {}, h('tr', {}, ['Code', 'Din', 'Baaki upyog', 'Note', ''].map((x) => h('th', {}, x)))), h('tbody', {}, rows.map((c) => h('tr', {}, h('td', {}, h('code', {}, c.code.match(/.{4}/g).join('-'))), h('td', {}, String(c.days)), h('td', {}, String(c.uses_left)), h('td', {}, c.note), h('td', {}, h('button', { class: 'bad', onclick: run(async () => { if (!confirm('Code hata dein? Jinhone chala liya unka premium chalta rahega.')) return; await api('DELETE', '/codes/' + c.code); route(); }) }, 'Hatao')))))))];
}
const ROLES = { viewer: 'Viewer: sirf dekhe', editor: 'Editor: content likhe', owner: 'Owner: sab kuch' };
async function users() {
  const rows = await api('GET', '/users'), email = h('input', { type: 'email', required: true }), pw = h('input', { type: 'password', minlength: 12, required: true, autocomplete: 'new-password' }), role = sel(ROLES, 'editor');
  return [head('Team', 'Kaun admin panel khol sakta hai.'), h('ul', { class: 'list' }, rows.map((u) => { const s = sel(ROLES, u.role, { 'aria-label': 'Role', disabled: u.email === me.email }); const save = (active) => run(async () => { await api('PUT', '/users/' + u.id, { role: s.value, active }); toast('Badal diya.'); route(); });
    s.onchange = save(!!u.active); return h('li', { class: 'item' + (u.active ? '' : ' off') }, h('b', {}, u.email, !u.active && ' (band)'), h('div', { class: 'row' }, h('div', {}, s), u.email !== me.email && h('button', { onclick: save(!u.active) }, u.active ? 'Access band karo' : 'Access kholo'), u.email !== me.email && !!u.twofa && h('button', { onclick: run(async () => { if (!confirm('Inka 2-step login hata dein? Tabhi karo jab phone kho gaya ho.')) return; await api('PUT', '/users/' + u.id, { role: s.value, active: !!u.active, reset2fa: true }); route(); }) }, '2-step hatao'))); })), h('p', {}, '\u00a0'),
    h('form', { class: 'card stack', onsubmit: run(async () => { await api('POST', '/users', { email: email.value, password: pw.value, role: role.value }); toast('Team me jod diya.'); route(); }) }, h('h2', {}, 'Naya member'), h('div', { class: 'two' }, field('Email', email), field('Password (12+ akshar)', pw), field('Role', role)), h('div', {}, h('button', { class: 'pri' }, 'Jodo')))];
}
async function auditPage() {
  const rows = await api('GET', '/audit');
  return [head('Kisne kya kiya', 'Pichhle 300 kaam.'), h('div', { class: 'card scroll' }, h('table', {}, h('tbody', {}, rows.map((r) => h('tr', {}, h('td', { class: 'mut' }, when(r.at)), h('td', {}, r.who), h('td', {}, r.action), h('td', {}, r.detail))))))];
}
async function account() {
  const two = await api('GET', '/2fa'), tp = h('input', { type: 'password', autocomplete: 'current-password', required: true }), box = h('div', { class: 'stack' });
  const twoForm = h('form', { class: 'card stack', onsubmit: run(async () => {
    if (two.on) { await api('POST', '/2fa/disable', { password: tp.value }); toast('2-step login band.'); return route(); }
    const s = await api('POST', '/2fa/start', { password: tp.value }), code = h('input', { inputmode: 'numeric', maxlength: 7 });
    box.replaceChildren(h('p', {}, 'Google Authenticator me “Enter a setup key” dabao aur ye key daalo:'), h('code', {}, s.secret.match(/.{4}/g).join(' ')), h('a', { href: s.link }, 'Isi phone me authenticator hai? Yahan dabao'), field('App me dikh raha 6 number ka code', code),
      h('div', {}, h('button', { type: 'button', class: 'pri', onclick: run(async () => { await api('POST', '/2fa/enable', { code: code.value }); toast('2-step login on ho gaya.'); route(); }) }, 'On karo')));
  }) }, h('h2', {}, '2-step login'), h('p', { class: 'mut' }, two.on ? 'On hai. Login par phone ka code bhi lagta hai.' : 'Password chori ho jaye tab bhi koi andar nahi aa payega.'), field('Password', tp), h('div', {}, h('button', {}, two.on ? 'Band karo' : 'Setup shuru karo')), box);
  const a = h('input', { type: 'password', autocomplete: 'current-password', required: true }), b = h('input', { type: 'password', autocomplete: 'new-password', minlength: 12, required: true });
  return [head('Mera account', me.email, h('button', { onclick: run(async () => { await api('POST', '/logout'); me = null; login(); }) }, 'Logout')),
    h('form', { class: 'card stack', onsubmit: run(async (e) => { await api('POST', '/password', { old: a.value, new: b.value }); toast('Password badal gaya. Baaki jagah se logout ho gaya.'); e.target.reset(); }) }, field('Purana password', a), field('Naya password (12+ akshar)', b), h('div', {}, h('button', { class: 'pri' }, 'Password badlo'))), twoForm];
}
start().catch(() => login());
