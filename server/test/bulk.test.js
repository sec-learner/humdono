import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { readSheet, writeXlsx } from '../src/sheet.js';
import { BULK_KINDS, template, readRows, roman, learn } from '../src/bulk.js';

const seed = JSON.parse(readFileSync(new URL('../seed/content.json', import.meta.url)));
const old = (kind) => seed[kind].map(({ id, ...data }) => ({ id, data }));
const book = (rows) => writeXlsx([{ name: 'S', rows }]);
const HEAD = ['Line 1 (Hindi) *', 'Line 2 (Hindi) *', 'Occasion *', 'Poet (Hindi)', 'Poet died in (year)', 'Line 1 (Roman)', 'Line 2 (Roman)'];

test('a workbook comes back as it was written', () => {
  const rows = [['A & <b>', 'दिल "हाँ"'], ['1\n2', ''], ['', ''], ['x', 'y  z']];
  assert.deepEqual(readSheet(book(rows)), [{ line: 1, cells: ['A & <b>', 'दिल "हाँ"'] }, { line: 2, cells: ['1\n2'] }, { line: 4, cells: ['x', 'y  z'] }]);
  assert.deepEqual(readSheet(Buffer.from('\ufeffa,b\r\n"x, ""y""\nz",दिल\r\n')), [{ line: 1, cells: ['a', 'b'] }, { line: 2, cells: ['x, "y"\nz', 'दिल'] }]);
});
test('every template can be uploaded as it is and adds nothing', () => {
  for (const k of BULK_KINDS) { const r = readRows(k, template(k), old(k)); assert.equal(r.error, undefined); assert.deepEqual(r.rows.map((x) => x.state), ['example', 'example'], k); }
});
test('wrong rows are named and the right ones stay', () => {
  const g = seed.shayari.find((x) => x.id === 'ghalib-4').text.hi.split('\n');
  const { rows } = readRows('shayari', book([HEAD,
    ['नई सुबह की पहली किरण', 'तुम्हारे नाम का उजाला है', 'Morning'],
    ['एक ही लाइन', '', 'Love'],
    ['एक लाइन यहाँ', 'दूसरी लाइन यहाँ', 'Birthday'],
    ['कोई शेर यहाँ', 'दूसरा मिसरा यहाँ', 'love', 'कोई नया शायर', '2001'],
    ['कोई और शेर', 'और दूसरा मिसरा', 'love', 'कोई अनजान'],
    ['एक और पुरानी बात', 'जो अब तक याद है', 'love', 'ग़ालिब'],
    ['पुराने शायर की बात', 'बस इतनी सी बात', 'love', seed.shayari.find((x) => x.id === 'ghalib-4').poet.hi],
    [g[0], g[1], 'Love', 'ग़ालिब'],
    ['नई सुबह की पहली किरण!', 'तुम्हारे नाम का उजाला है।', 'Love'],
    ['???? ??? ??', '?? ????', 'Love'],
  ]), old('shayari'));
  assert.deepEqual(rows.map((r) => r.state), ['ok', 'error', 'error', 'error', 'error', 'ok', 'ok', 'exists', 'exists', 'error']);
  assert.match(rows[1].errors[0], /two lines/); assert.match(rows[2].errors[0], /Birthday/); assert.match(rows[3].errors[0], /copyright/); assert.match(rows[4].errors[0], /year the poet died/); assert.match(rows[9].errors[0], /xlsx/);
  assert.deepEqual([rows[0].line, rows[0].data.died, rows[0].data.text.hi.split('\n').length, rows[0].data.text.hg.split('\n').length], [2, 0, 2, 2]);
  assert.deepEqual([rows[5].data.poet.hg, rows[5].data.died, rows[6].data.poet.hg, rows[6].data.died], ['Mirza Ghalib', 1869, 'Mirza Ghalib', 1869]); assert.match(rows[7].notes[0], /ghalib-4/); assert.match(rows[8].notes[0], /row 2/);
});
test('damaged and foreign files give a clear answer', () => {
  const b = template('love');
  for (const f of [b.subarray(0, 900), Buffer.concat([b.subarray(0, -700), Buffer.alloc(700, 7)]), Buffer.from([0xd0, 0xcf, 0x11, 0xe0, 1]), Buffer.from('hello'), Buffer.from([0x80, 0x81, 0x2c]), Buffer.from([1])]) assert.ok(readRows('love', f, []).error);
});
test('missing Roman text is made from the Hindi, in the spelling used so far', () => {
  assert.equal(roman('शब्द तेज़ थे, दिल नहीं'), 'Shabd tez the, dil nahi');
  assert.equal(roman('बाज़ार में शॉल', learn([{ hi: 'बाज़ार का शॉल', hg: 'Bazaar ka shawl' }])), 'Bazaar me shawl');
});
