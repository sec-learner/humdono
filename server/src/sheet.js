// Reads and writes small .xlsx files, so that a list can be filled in with
// Excel or Google Sheets. CSV can be read too, but Excel often saves Hindi in
// it as question marks, so the template is a real workbook.
import { deflateRawSync, inflateRawSync, crc32 } from 'node:zlib';

const MAX_PART = 20e6, MAX_ROWS = 2000, MAX_COLS = 40;
export class SheetError extends Error {}
const fail = (m) => { throw new SheetError(m); };
const esc = (s) => String(s).replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\ufffe\uffff]/g, '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const plain = (s) => s.replace(/&(?:#x([0-9a-f]{1,6})|#(\d{1,7})|(amp|lt|gt|quot|apos));/gi, (_, x, d, n) => {
  if (n) return { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" }[n.toLowerCase()];
  const c = x ? parseInt(x, 16) : Number(d); return c <= 0x10ffff ? String.fromCodePoint(c) : '';
});
const colName = (i) => (i >= 26 ? colName(Math.floor(i / 26) - 1) : '') + String.fromCharCode(65 + (i % 26));

// ---------- zip ----------
function zip(files) {
  const body = [], dir = []; let at = 0;
  for (const [name, text] of files) {
    const n = Buffer.from(name), raw = Buffer.from(text), z = deflateRawSync(raw), h = Buffer.alloc(30), d = Buffer.alloc(46);
    h.writeUInt32LE(0x04034b50, 0); h.writeUInt16LE(20, 4); h.writeUInt16LE(0x800, 6); h.writeUInt16LE(8, 8); h.writeUInt16LE(0x21, 12);
    h.writeUInt32LE(crc32(raw), 14); h.writeUInt32LE(z.length, 18); h.writeUInt32LE(raw.length, 22); h.writeUInt16LE(n.length, 26);
    d.writeUInt32LE(0x02014b50, 0); d.writeUInt16LE(20, 4); h.copy(d, 6, 4, 30); d.writeUInt32LE(at, 42);
    body.push(h, n, z); dir.push(d, n); at += 30 + n.length + z.length;
  }
  const d = Buffer.concat(dir), e = Buffer.alloc(22);
  e.writeUInt32LE(0x06054b50, 0); e.writeUInt16LE(files.length, 8); e.writeUInt16LE(files.length, 10); e.writeUInt32LE(d.length, 12); e.writeUInt32LE(at, 16);
  return Buffer.concat([...body, d, e]);
}
function unzip(b) {
  let e = b.length - 22;
  while (e >= 0 && e > b.length - 66000 && b.readUInt32LE(e) !== 0x06054b50) e--;
  if (e < 0 || b.readUInt32LE(e) !== 0x06054b50) fail('This Excel file is damaged. Save it again and retry.');
  const files = new Map(); let p = b.readUInt32LE(e + 16);
  for (let i = b.readUInt16LE(e + 10); i > 0; i--) {
    if (p + 46 > b.length || b.readUInt32LE(p) !== 0x02014b50) fail('This Excel file is damaged. Save it again and retry.');
    const how = b.readUInt16LE(p + 10), size = b.readUInt32LE(p + 20), n = b.readUInt16LE(p + 28), at = b.readUInt32LE(p + 42);
    files.set(b.toString('utf8', p + 46, p + 46 + n), () => {
      const from = at + 30 + b.readUInt16LE(at + 26) + b.readUInt16LE(at + 28), part = b.subarray(from, from + size);
      return (how === 0 ? part : how === 8 ? inflateRawSync(part, { maxOutputLength: MAX_PART }) : fail('This file is packed in a way that cannot be read')).toString('utf8');
    });
    p += 46 + n + b.readUInt16LE(p + 30) + b.readUInt16LE(p + 32);
  }
  return (name) => files.get(name)?.();
}

// ---------- write ----------
/** sheets: [{ name, rows: [[…]], widths: […], lists: { column: "Sheet!$A$1:$A$9" } }]. The first row is the heading. */
export function writeXlsx(sheets) {
  const X = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n', M = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main', R = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships', P = 'http://schemas.openxmlformats.org/package/2006';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  const page = ({ rows, widths = [], lists = {} }) => {
    const v = Object.entries(lists).map(([c, l]) => `<dataValidation type="list" allowBlank="1" sqref="${colName(Number(c))}2:${colName(Number(c))}${MAX_ROWS}"><formula1>${esc(l)}</formula1></dataValidation>`);
    return `${X}<worksheet xmlns="${M}"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>`
      + (widths.length ? `<cols>${widths.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1" style="2"/>`).join('')}</cols>` : '')
      + `<sheetData>${rows.map((r, y) => `<row r="${y + 1}">${r.map((c, x) => c === '' || c == null ? '' : `<c r="${colName(x)}${y + 1}" s="${y ? 2 : 1}" ${typeof c === 'number' ? `><v>${c}</v>` : `t="inlineStr"><is><t xml:space="preserve">${esc(c)}</t></is>`}</c>`).join('')}</row>`).join('')}</sheetData>`
      + (v.length ? `<dataValidations count="${v.length}">${v.join('')}</dataValidations>` : '') + '</worksheet>';
  };
  return zip([
    ['[Content_Types].xml', `${X}<Types xmlns="${P}/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="${type}.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="${type}.styles+xml"/>${sheets.map((_, i) => `<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="${type}.worksheet+xml"/>`).join('')}</Types>`],
    ['_rels/.rels', `${X}<Relationships xmlns="${P}/relationships"><Relationship Id="rId1" Type="${R}/officeDocument" Target="xl/workbook.xml"/></Relationships>`],
    ['xl/workbook.xml', `${X}<workbook xmlns="${M}" xmlns:r="${R}"><sheets>${sheets.map((s, i) => `<sheet name="${esc(s.name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`).join('')}</sheets></workbook>`],
    ['xl/_rels/workbook.xml.rels', `${X}<Relationships xmlns="${P}/relationships">${sheets.map((_, i) => `<Relationship Id="rId${i + 1}" Type="${R}/worksheet" Target="worksheets/sheet${i + 1}.xml"/>`).join('')}<Relationship Id="rId${sheets.length + 1}" Type="${R}/styles" Target="styles.xml"/></Relationships>`],
    ['xl/styles.xml', `${X}<styleSheet xmlns="${M}"><fonts count="2"><font><sz val="12"/><name val="Nirmala UI"/></font><font><b/><sz val="12"/><color rgb="FFFFFFFF"/><name val="Nirmala UI"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF27306B"/></patternFill></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" borderId="0" xfId="0" fontId="1" fillId="2" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>`],
    ...sheets.map((s, i) => [`xl/worksheets/sheet${i + 1}.xml`, page(s)]),
  ]);
}

// ---------- read ----------
const texts = (xml) => [...xml.replace(/<(?:\w+:)?rPh\b[\s\S]*?<\/(?:\w+:)?rPh>/g, '').matchAll(/<(?:\w+:)?t(?:\s[^>]*)?>([\s\S]*?)<\/(?:\w+:)?t>/g)].map((m) => plain(m[1])).join('');
function readXlsx(b) {
  const file = unzip(b), book = file('xl/workbook.xml') ?? fail('This is not an Excel workbook'), rels = file('xl/_rels/workbook.xml.rels') ?? '';
  const id = /<(?:\w+:)?sheet\s[^>]*?r:id="([^"]+)"/.exec(book)?.[1], rel = [...rels.matchAll(/<(?:\w+:)?Relationship\s[^>]*>/g)].map((m) => m[0]).find((r) => r.includes(`Id="${id}"`));
  const target = (/Target="([^"]+)"/.exec(rel ?? '')?.[1] ?? 'worksheets/sheet1.xml').replace(/^\/?(xl\/)?/, 'xl/');
  const xml = file(target) ?? fail('The first sheet could not be found');
  const shared = [...(file('xl/sharedStrings.xml') ?? '').matchAll(/<(?:\w+:)?si>([\s\S]*?)<\/(?:\w+:)?si>/g)].map((m) => texts(m[1]));
  const rows = []; let y = 0;
  for (const r of xml.matchAll(/<(?:\w+:)?row\b([^>]*?)(?:\/>|>([\s\S]*?)<\/(?:\w+:)?row>)/g)) {
    y = Number(/\br="(\d+)"/.exec(r[1])?.[1] ?? y + 1);
    if (!r[2]) continue;
    const row = []; let x = -1;
    for (const c of r[2].matchAll(/<(?:\w+:)?c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/(?:\w+:)?c>)/g)) {
      const ref = /\br="([A-Z]{1,3})\d+"/.exec(c[1])?.[1];
      x = ref ? [...ref].reduce((n, l) => n * 26 + l.charCodeAt(0) - 64, 0) - 1 : x + 1;
      if (x >= MAX_COLS || !c[2]) continue;
      const t = /\bt="(\w+)"/.exec(c[1])?.[1], v = /<(?:\w+:)?v(?:\s[^>]*)?>([\s\S]*?)<\/(?:\w+:)?v>/.exec(c[2])?.[1];
      row[x] = t === 'inlineStr' ? texts(c[2]) : v == null ? '' : t === 's' ? shared[Number(v)] ?? '' : plain(v);
    }
    if (row.some((c) => c?.trim())) rows.push({ line: y, cells: Array.from(row, (c) => c ?? '') });
    if (rows.length > MAX_ROWS) fail(`At most ${MAX_ROWS} rows at once. Split the file in two.`);
  }
  return rows;
}
function readCsv(b) {
  let s;
  if (b[0] === 0xff && b[1] === 0xfe) s = b.toString('utf16le', 2);
  else { try { s = new TextDecoder('utf-8', { fatal: true }).decode(b); } catch { fail('The Hindi letters in this CSV cannot be read. Save it as an Excel workbook (.xlsx) instead.'); } }
  const first = s.slice(0, s.search(/[\r\n]|$/)), sep = ['\t', ';', ','].map((c) => [first.split(c).length, c]).sort((x, y) => y[0] - x[0])[0][1];
  const rows = []; let row = [], cell = '', q = false, line = 1, from = 1;
  const end = () => { row.push(cell); cell = ''; if (row.some((c) => c.trim())) rows.push({ line: from, cells: row.slice(0, MAX_COLS) }); row = []; if (rows.length > MAX_ROWS) fail(`At most ${MAX_ROWS} rows at once. Split the file in two.`); };
  for (let i = 0; i < s.length; i++) {
    const c = s[i]; if (c === '\n') line++;
    if (q) { if (c !== '"') cell += c; else if (s[i + 1] === '"') { cell += c; i++; } else q = false; }
    else if (c === '"' && !cell) q = true;
    else if (c === sep) { row.push(cell); cell = ''; }
    else if (c === '\n') { end(); from = line; }
    else if (c !== '\r') cell += c;
  }
  end(); return rows;
}
/** The first sheet as [{ line, cells: [text] }], without empty rows. */
export function readSheet(b) {
  if (b.length > 3 && b.readUInt32BE(0) === 0x504b0304) { try { return readXlsx(b); } catch (e) { if (e instanceof SheetError) throw e; fail('This Excel file is damaged. Save it again and retry.'); } }
  if (b.length > 3 && b.readUInt32BE(0) === 0xd0cf11e0) fail('This is the old .xls format, or the file has a password. Save it as .xlsx without a password.');
  return readCsv(b);
}
