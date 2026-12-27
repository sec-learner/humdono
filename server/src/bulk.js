// Many items from one filled-in sheet. Each row stands alone: a wrong one is
// named with its reason and never stops the others.
import { sha } from './db.js';
import { KINDS, validate } from './schema.js';
import { readSheet, writeXlsx, SheetError } from './sheet.js';

// ---------- Devanagari to Roman ----------
const HI = /[\u0900-\u097f]/;
const CONS = { क: 'k', ख: 'kh', ग: 'g', घ: 'gh', ङ: 'n', च: 'ch', छ: 'chh', ज: 'j', झ: 'jh', ञ: 'n', ट: 't', ठ: 'th', ड: 'd', ढ: 'dh', ण: 'n', त: 't', थ: 'th', द: 'd', ध: 'dh', न: 'n', प: 'p', फ: 'ph', ब: 'b', भ: 'bh', म: 'm', य: 'y', र: 'r', ल: 'l', व: 'w', श: 'sh', ष: 'sh', स: 's', ह: 'h', ळ: 'l' };
const DOT = { क: 'q', ख: 'kh', ग: 'gh', ज: 'z', ड: 'd', ढ: 'dh', फ: 'f' };
const VOW = { अ: 'a', आ: 'aa', इ: 'i', ई: 'ee', उ: 'u', ऊ: 'oo', ऋ: 'ri', ए: 'e', ऐ: 'ai', ओ: 'o', औ: 'au', ऑ: 'o' };
const SIGN = { 'ा': 'aa', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'oo', 'ृ': 'ri', 'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॉ': 'o' };
const WORDS = { में: 'me', चाय: 'chai', था: 'tha', थी: 'thi', सा: 'sa', जा: 'ja', आ: 'aa', ना: 'na', हो: 'ho', मैं: 'main', है: 'hai', हैं: 'hain', हूँ: 'hoon', नहीं: 'nahi', ये: 'ye', वो: 'wo', वह: 'wo', यह: 'ye', और: 'aur', तुम्हारा: 'tumhara', तुम्हारी: 'tumhari', तुम्हारे: 'tumhare', क्या: 'kya', हम: 'hum', न: 'na', मेरा: 'mera', मेरी: 'meri', मेरे: 'mere', के: 'ke', की: 'ki', का: 'ka', को: 'ko' };
function word(w, learnt) {
  if (learnt?.has(w)) return learnt.get(w);
  if (WORDS[w]) return WORDS[w];
  const u = []; // sounds: [consonant, vowel or null when silent, 'a' when only implied]
  for (const c of w.normalize('NFD')) {
    const l = u.at(-1);
    if (CONS[c]) u.push({ d: c, c: CONS[c], v: 'a', soft: true });
    else if (VOW[c]) u.push({ c: '', v: l && c === 'ई' ? 'i' : l && c === 'ए' && /a$/.test(l.v) ? 'ye' : l && c === 'ऊ' ? 'un' : VOW[c] });
    else if (c === '\u093c' && l) l.c = DOT[l.d] ?? l.c;
    else if (c === '्' && l) { l.v = ''; l.soft = false; }
    else if (SIGN[c] && l) { l.v = SIGN[c]; l.soft = false; }
    else if ((c === 'ं' || c === 'ँ') && l) l.n = 'n';
    else if (c === 'ः' && l) l.n = 'h';
    else u.push({ c: '', v: /\d/.test(c) || c < '\u0900' ? c : '०१२३४५६७८९'.includes(c) ? String('०१२३४५६७८९'.indexOf(c)) : '' });
  }
  // The unwritten "a" is silent at the end and between two spoken syllables.
  const e = u.length - 1;
  if (e > 0 && u[e].soft && !u[e].n) u[e].v = '';
  for (let i = e - 1; i > 0; i--) if (u[i].soft && !u[i].n && u[i - 1].v && u[i + 1].c && u[i + 1].v) u[i].v = '';
  if (e > 0 && u[e].v === 'aa' && !u[e].n) u[e].v = 'a';
  return u.map((x) => x.c + x.v + (x.n ?? '')).join('');
}
const split = (s) => s.split(/\s+/).map((w) => w.replace(/^[^\p{L}]+|[^\p{L}\p{M}]+$/gu, '')).filter(Boolean);
/** How words were spelt until now, from texts that have both scripts. */
export function learn(texts) {
  const n = new Map();
  for (const { hi, hg } of texts) {
    const a = split(hi ?? ''), b = split(hg ?? ''); if (a.length !== b.length) continue;
    a.forEach((w, i) => { if (!HI.test(w) || HI.test(b[i])) return; const m = n.get(w) ?? new Map(), k = b[i].toLowerCase(); m.set(k, (m.get(k) ?? 0) + 1); n.set(w, m); });
  }
  return new Map([...n].map(([w, m]) => [w, [...m].sort((x, y) => y[1] - x[1])[0][0]]));
}
export const roman = (s, learnt) => s.replace(/[\u0900-\u0963\u0966-\u097f]+/g, (w) => word(w, learnt)).replace(/।/g, '.').replace(/॥/g, '.').split('\n').map((l) => l.replace(/[a-z]/, (c) => c.toUpperCase())).join('\n');

// ---------- columns ----------
const c = (key, title, width, extra = {}) => ({ key, title, width, ...extra });
const two = (key, title, width, must) => [c(`${key}.hi`, `${title} (Hindi)`, width, { must }), c(`${key}.hg`, `${title} (Roman)`, width)];
const lines = (l, n) => Array.from({ length: n }, (_, i) => c(`line${i + 1}.${l}`, `Line ${i + 1} (${l === 'hi' ? 'Hindi' : 'Roman'})`, 38, { must: l === 'hi' && i < 2 }));
const pick = (kind, name, title, extra) => c(name, title, 18, { options: KINDS[kind].fields.find((f) => f.name === name).options, ...extra });
const SHEETS = {
  shayari: {
    cols: [...lines('hi', 4), pick('shayari', 'mood', 'Occasion', { must: true }), c('poet.hi', 'Poet (Hindi)', 22), c('died', 'Poet died in (year)', 14), ...lines('hg', 4), c('poet.hg', 'Poet (Roman)', 22), ...two('meaning', 'Simple meaning', 36), ...two('source', 'Source', 24)],
    examples: [
      { 'line1.hi': 'इश्क़ पर ज़ोर नहीं है ये वो आतिश \'ग़ालिब\'', 'line2.hi': 'कि लगाए न लगे और बुझाए न बने', mood: 'pyar', 'poet.hi': 'मिर्ज़ा ग़ालिब', died: 1869, 'line1.hg': 'Ishq par zor nahin hai ye wo aatish \'Ghalib\'', 'line2.hg': 'Ki lagaye na lage aur bujhaye na bane', 'poet.hg': 'Mirza Ghalib', 'meaning.hi': 'प्यार अपने आप होता है, ज़ोर से नहीं।', 'meaning.hg': 'Pyar apne aap hota hai, zor se nahi.', 'source.hi': 'दीवान-ए-ग़ालिब', 'source.hg': 'Diwan-e-Ghalib' },
      { 'line1.hi': 'यहाँ अपनी पहली लाइन लिखो', 'line2.hi': 'यहाँ अपनी दूसरी लाइन लिखो', mood: 'subah' },
    ],
    help: ['One shayari in each row, one line of it in each “Line” column. Never two lines in one cell.', 'Poet: leave the poet and the year empty for lines you wrote yourself.', 'Year of death: only poets who died more than 60 years ago are allowed, because newer work is under copyright. For a poet who is already in the app you can leave the year empty.', 'No film songs, no living poets, no “unknown” verses from the internet.'],
  },
  love: {
    cols: [...two('text', 'Message', 52, true), pick('love', 'mood', 'Occasion', { must: true })],
    examples: [{ 'text.hi': 'यहाँ अपना मैसेज लिखो', 'text.hg': 'Yahan apna message likho', mood: 'pyar' }, { 'text.hi': 'यहाँ दूसरा मैसेज लिखो', mood: 'shukriya' }],
    help: ['One message in each row.', 'The line must suit both a wife and a husband as sender. Avoid words such as “karta” or “karti”.'],
  },
  game: {
    cols: [pick('game', 'group', 'Round', { must: true }), ...two('text', 'Question', 44, true), ...two('a', 'First answer', 24, true), ...two('b', 'Second answer', 24, true)],
    examples: [{ group: 'khana', 'text.hi': 'यहाँ अपना सवाल लिखो?', 'text.hg': 'Yahan apna sawaal likho?', 'a.hi': 'पहला जवाब', 'a.hg': 'Pehla jawab', 'b.hi': 'दूसरा जवाब', 'b.hg': 'Doosra jawab' }, { group: 'ghoom', 'text.hi': 'यहाँ दूसरा सवाल लिखो?', 'a.hi': 'पहला जवाब', 'b.hi': 'दूसरा जवाब' }],
    help: ['One question with its two answers in each row.', 'Keep about ten questions in a round.', 'In the round “Who is it?” the app shows the two names in place of the answers, but fill in both answers anyway.'],
  },
  wish: {
    cols: [...two('name', 'Name', 32, true), pick('wish', 'type', 'Which list', { must: true }), pick('wish', 'group', 'Section', { must: true }), c('emoji', 'Emoji', 10, { must: true })],
    examples: [{ 'name.hi': 'यहाँ खाने का नाम लिखो', 'name.hg': 'Yahan khane ka naam likho', type: 'cook', group: 'khana', emoji: '🍛' }, { 'name.hi': 'यहाँ सामान का नाम लिखो', type: 'bring', group: 'kirana', emoji: '🛒' }],
    help: ['One dish or thing in each row.', 'One emoji for each. Choose older emoji: new ones show as empty boxes on old phones.'],
  },
};
export const BULK_KINDS = Object.keys(SHEETS);

const EXAMPLE = 'EXAMPLE: leave or delete';
export function template(kind) {
  const { cols, examples, help } = SHEETS[kind], label = (x, v) => x.options?.[v] ?? v;
  const all = [...cols, c('note', 'Note (not used)', 28)], choices = cols.filter((x) => x.options), long = Math.max(...choices.map((x) => Object.keys(x.options).length));
  const from = (x) => { const l = String.fromCharCode(65 + choices.indexOf(x)); return `Choices!$${l}$2:$${l}$${Object.keys(x.options).length + 1}`; };
  return writeXlsx([
    { name: 'Fill this', widths: all.map((x) => x.width), lists: Object.fromEntries(all.flatMap((x, i) => (x.options ? [[i, from(x)]] : []))),
      rows: [all.map((x) => x.title + (x.must ? ' *' : '')), ...examples.map((e) => all.map((x) => (x.key === 'note' ? EXAMPLE : label(x, e[x.key]))))] },
    { name: 'Help', widths: [120], rows: [['How to fill this in'], ...['Write in the sheet “Fill this”. Columns marked * are needed, the rest can stay empty.', 'The rows marked EXAMPLE show how it is done. They are never added.', ...help,
      'Roman columns: leave them empty and they are made from the Hindi. You see the result before anything is saved.',
      ...cols.filter((x) => x.options).map((x) => `${x.title}: choose from the list in the cell. Allowed: ${Object.values(x.options).join(', ')}.`),
      'Google Sheets: File > Import > Upload to open this file, and File > Download > Microsoft Excel (.xlsx) when you are done.', 'Then upload the file on the same page. You see every row first, and nothing is saved until you confirm.'].map((x) => [x])] },
    { name: 'Choices', widths: choices.map(() => 26), rows: [choices.map((x) => x.title), ...Array.from({ length: long }, (_, n) => choices.map((x) => Object.values(x.options)[n] ?? ''))] },
  ]);
}

// ---------- reading ----------
/** Two spellings of the same words count as one. */
const bare = (s) => s.normalize('NFD').replace(/[\u093c\u200b-\u200d]/g, '').replace(/ँ/g, 'ं').toLowerCase().replace(/[^\p{L}\p{M}\p{N}]+/gu, '');
const mainOf = (kind, d) => (kind === 'wish' ? d.name : d.text);
const keysOf = (kind, d) => ['hi', 'hg'].map((l) => bare(mainOf(kind, d)[l])).filter(Boolean).map((k) => (kind === 'wish' ? `${d.type}:${k}` : k));
const head = (s) => s.toLowerCase().replace(/[^a-z0-9]/g, '');

/** old: items of this kind that exist already; learnt: spellings from learn(). Returns every row with what would happen to it. */
export function readRows(kind, file, old, learnt) {
  const { cols, examples } = SHEETS[kind];
  let rows; try { rows = readSheet(file); } catch (e) { if (e instanceof SheetError) return { error: e.message }; throw e; }
  const names = new Map(cols.map((x) => [head(x.title), x])), top = rows.shift(), at = [];
  (top?.cells ?? []).forEach((t, i) => { const x = names.get(head(t)); if (x) at[i] = x; else if (head(t).startsWith('note')) at[i] = 'note'; });
  const missing = cols.filter((x) => x.must && !at.includes(x));
  if (missing.length) return { error: `The heading row must stay as it is in the template. Not found: ${missing.map((x) => `“${x.title}”`).join(', ')}` };
  const have = new Map(old.flatMap((r) => keysOf(kind, r.data).map((k) => [k, r.id]))), seen = new Map(), ids = new Set(old.map((r) => r.id));
  const poets = new Map(old.filter((r) => r.data.died).flatMap((r) => ['hi', 'hg'].map((l) => [bare(r.data.poet[l]), r.data])));
  // “Ghalib” is enough when only one poet here is called that.
  const poet = (s) => {
    if (!s) return undefined;
    const w = split(s).map(bare), hits = poets.get(bare(s)) ? [poets.get(bare(s))] : [...poets.values()].filter((d) => ['hi', 'hg'].some((l) => { const n = split(d.poet[l]).map(bare); return w.length && w.every((x) => n.includes(x)); }));
    return new Set(hits.map((d) => d.poet.hg)).size === 1 ? hits[0] : undefined;
  };
  const out = [];
  for (const { line, cells } of rows) {
    const v = {}; let note = '';
    cells.forEach((t, i) => { const s = String(t).replace(/\u00a0/g, ' ').trim(); if (at[i] === 'note') note = s; else if (at[i] && s) v[at[i].key] = s; });
    if (!Object.keys(v).length) continue;
    const errors = [], notes = [], mine = (k) => examples.some((e) => e[k] && e[k] === v[k]);
    const main = { shayari: 'line1.hi', wish: 'name.hi' }[kind] ?? 'text.hi';
    if (note.startsWith('EXAMPLE') && mine(main) || /^यहाँ .* लिखो\??$/.test(v[main] ?? '')) { out.push({ line, state: 'example', text: v[main] ?? '', errors, notes }); continue; }
    if (Object.values(v).some((s) => /\?{3,}|\ufffd/.test(s))) errors.push('The Hindi letters were lost when the file was saved. Save it as .xlsx, not CSV.');
    // Both scripts of a text: a missing one is made from the other.
    let made = false;
    const pair = (hi = '', hg = '') => {
      if (hi && !hg && !HI.test(hi)) [hi, hg] = ['', hi]; // Roman words in the Hindi column
      if (hi && !hg) { made = true; return { hi, hg: roman(hi, learnt) }; }
      if (hg && !hi) { notes.push('No Hindi letters: the Roman text shows for everyone'); return { hi: hg, hg }; }
      return { hi, hg };
    };
    const get = (k) => pair(v[`${k}.hi`], v[`${k}.hg`]), data = {};
    for (const x of cols.filter((y) => y.options)) {
      const s = head(v[x.key] ?? ''), hit = Object.entries(x.options).find(([k, l]) => s && (head(k) === s || head(l) === s));
      if (hit) data[x.key] = hit[0]; else errors.push(v[x.key] ? `${x.title}: “${v[x.key].slice(0, 30)}” is not in the list` : `${x.title} is empty`);
    }
    if (kind === 'shayari') {
      const l = (s) => [1, 2, 3, 4].flatMap((n) => (v[`line${n}.${s}`] ?? '').split(/\s*[\r\n]+\s*/)).filter(Boolean), hi = l('hi'), hg = l('hg');
      if (hi.length < 2 && hg.length < 2) errors.push('At least two lines are needed, each in its own column');
      if (hi.length && hg.length && hi.length !== hg.length) errors.push(`${hi.length} lines in Hindi but ${hg.length} in Roman`);
      data.text = pair(hi.join('\n'), hg.join('\n'));
      const who = v['poet.hi'] || v['poet.hg'], known = poet(v['poet.hi']) ?? poet(v['poet.hg']);
      if (!who) { if (v.died && Number(v.died)) errors.push('A year is given but no poet'); data.poet = { hi: 'हम दोनों', hg: 'Humdono' }; data.died = 0; notes.push('No poet: counted as your own lines'); }
      else {
        data.poet = known && !(v['poet.hi'] && v['poet.hg']) ? known.poet : get('poet');
        data.died = v.died ? Number(v.died) : known?.died;
        if (data.died === undefined) { errors.push('Write the year the poet died'); data.died = 0; }
        else if (data.died === 0) errors.push('A poet is named, so the year of death cannot be 0');
        else if (!v.died) notes.push(`Year ${known.died} taken from this poet’s other shayari`);
      }
      data.meaning = get('meaning'); data.source = get('source');
    } else for (const f of KINDS[kind].fields.filter((x) => x.type === 'text2')) data[f.name] = get(f.name);
    if (kind === 'wish') { data.emoji = v.emoji ?? ''; data.photo = 'none'; if (HI.test(data.emoji) || /[a-z0-9]/i.test(data.emoji)) errors.push('Emoji: one emoji, not words'); }
    if (made) notes.push('Roman made from the Hindi');
    const check = validate(kind, data);
    // A choice that is missing was named above in better words.
    for (const e of check.errors) if (!e.endsWith(': choose one') && !errors.some((x) => x.startsWith(e))) errors.push(e);
    if (!keysOf(kind, data).length && !errors.length) errors.push('There are no words in this row');
    const keys = keysOf(kind, data), dup = keys.map((k) => have.get(k)).find(Boolean), twin = keys.map((k) => seen.get(k)).find(Boolean);
    const row = { line, text: mainOf(kind, data).hi, roman: mainOf(kind, data).hg, errors: [...new Set(errors)], notes: [...new Set(notes)] };
    if (dup) { row.state = 'exists'; row.errors = []; row.notes = [`Already there as “${dup}”`]; }
    else if (twin) { row.state = 'exists'; row.errors = []; row.notes = [`Same as row ${twin}`]; }
    else if (row.errors.length) row.state = 'error';
    else {
      let id = `up-${sha(keys[0]).slice(0, 10)}`; for (let n = 2; ids.has(id); n++) id = `up-${sha(keys[0]).slice(0, 10)}-${n}`;
      ids.add(id); keys.forEach((k) => seen.set(k, line)); Object.assign(row, { state: 'ok', id, data: check.data });
    }
    out.push(row);
  }
  return { rows: out };
}
