// Looks inside an Android app file and proves who signed it, so that nothing
// but our own app can ever be offered on the website. Reads the file in small
// pieces and never holds all of it.
// Format: https://source.android.com/docs/security/features/apksigning/v2
import { createHash, createPublicKey, verify, constants, X509Certificate } from 'node:crypto';
import { inflateRawSync } from 'node:zlib';

export class ApkError extends Error {}
const must = (ok, msg = 'This file is damaged. Please upload it again.') => { if (!ok) throw new ApkError(msg); };
const MB = 1 << 20, BLOCKS = new Set([0x7109871a, 0xf05368c0, 0x1b93ad61]); // v2, v3, v3.1
const PSS = (n) => ({ padding: constants.RSA_PKCS1_PSS_PADDING, saltLength: n });
// Weakest first: Android trusts the strongest one it knows, and so do we.
const ALGS = [[0x0103, 'sha256', {}], [0x0201, 'sha256', {}], [0x0101, 'sha256', PSS(32)], [0x0104, 'sha512', {}], [0x0202, 'sha512', {}], [0x0102, 'sha512', PSS(64)]];

/** Values that each start with their own length. */
function take(b, at) { must(at + 4 <= b.length); const n = b.readUInt32LE(at); must(at + 4 + n <= b.length); return [b.subarray(at + 4, at + 4 + n), at + 4 + n]; }
function list(b) { const out = []; for (let at = 0; at < b.length;) { let v; [v, at] = take(b, at); out.push(v); } return out; }

/** read(from, length) gives the bytes. certs: SHA-256 of the keys we trust. */
export async function inspect(read, size, { certs, pkg }) {
  must(size > 1000 && (await read(0, 4)).readUInt32LE(0) === 0x04034b50, 'This is not an APK file.');
  const tail = await read(Math.max(0, size - 65557), Math.min(size, 65557));
  let e = tail.length - 22; while (e >= 0 && !(tail.readUInt32LE(e) === 0x06054b50 && tail.readUInt16LE(e + 20) === tail.length - e - 22)) e--;
  must(e >= 0, 'This is not a whole APK file. Please upload it again.');
  const end = Buffer.from(tail.subarray(e)), endAt = size - end.length, dirAt = end.readUInt32LE(16), dirSize = end.readUInt32LE(12);
  must(dirAt + dirSize === endAt && dirSize < 16 * MB);

  // ----- who signed it -----
  const UNSIGNED = 'This APK has no signature that Android accepts. Build it with “flutter build apk --release”.';
  must(dirAt > 32, UNSIGNED);
  const foot = await read(dirAt - 24, 24); must(foot.toString('latin1', 8) === 'APK Sig Block 42', UNSIGNED);
  const blockSize = Number(foot.readBigUInt64LE(0)), blockAt = dirAt - blockSize - 8; must(blockSize > 24 && blockSize < 8 * MB && blockAt > 0);
  const block = await read(blockAt + 8, blockSize - 24), wanted = new Map(), who = new Set();
  let signers = 0;
  for (let at = 0; at < block.length;) {
    must(at + 12 <= block.length); const n = Number(block.readBigUInt64LE(at)); must(n >= 4 && at + 8 + n <= block.length);
    const id = block.readUInt32LE(at + 8), v = block.subarray(at + 12, at + 8 + n); at += 8 + n;
    if (!BLOCKS.has(id)) continue;
    for (const s of list(take(v, 0)[0])) {
      const [signed, p] = take(s, 0), [sigs, q] = take(s, p + (id === 0x7109871a ? 0 : 8)), [pub] = take(s, q);
      const have = new Map(list(sigs).map((x) => [x.readUInt32LE(0), take(x, 4)[0]])), alg = ALGS.findLast(([a]) => have.has(a)); must(alg, UNSIGNED);
      const key = createPublicKey({ key: pub, format: 'der', type: 'spki' });
      must(verify(alg[1], signed, { key, ...alg[2] }, have.get(alg[0])), 'The signature of this APK is wrong. Do not use this file.');
      const [digests, c] = take(signed, 0), cert = new X509Certificate(list(take(signed, c)[0])[0]);
      must(cert.publicKey.export({ format: 'der', type: 'spki' }).equals(pub), 'The signature of this APK is wrong. Do not use this file.');
      const d = list(digests).find((x) => x.readUInt32LE(0) === alg[0]); must(d);
      const sum = take(d, 4)[0].toString('hex'); must((wanted.get(alg[1]) ?? sum) === sum); wanted.set(alg[1], sum);
      who.add(cert.fingerprint256); signers++;
    }
  }
  must(signers, UNSIGNED);
  must([...who].every((x) => certs.includes(x)), 'This APK is signed with a different key than Humdono’s. Phones that have the app could not install it as an update, so it is not accepted.');

  // ----- was anything changed after signing -----
  const fixed = Buffer.from(end); fixed.writeUInt32LE(blockAt, 16);
  const whole = createHash('sha256'), tops = new Map([...wanted.keys()].map((a) => [a, []]));
  const chunk = (b) => { const h = Buffer.alloc(5); h[0] = 0xa5; h.writeUInt32LE(b.length, 1); for (const [a, l] of tops) l.push(createHash(a).update(h).update(b).digest()); };
  for (let at = 0; at < blockAt; at += MB) { const b = await read(at, Math.min(MB, blockAt - at)); whole.update(b); chunk(b); }
  whole.update(await read(blockAt, dirAt - blockAt));
  const dir = await read(dirAt, dirSize); whole.update(dir); whole.update(end);
  for (let at = 0; at < dir.length; at += MB) chunk(dir.subarray(at, at + MB));
  chunk(fixed);
  for (const [a, l] of tops) { const h = Buffer.alloc(5); h[0] = 0x5a; h.writeUInt32LE(l.length, 1); must(createHash(a).update(h).update(Buffer.concat(l)).digest('hex') === wanted.get(a), 'This APK was changed or damaged after it was signed. Please upload it again.'); }

  // ----- what it says about itself -----
  let entry;
  for (let at = 0; at + 46 <= dir.length;) {
    must(dir.readUInt32LE(at) === 0x02014b50); const n = dir.readUInt16LE(at + 28);
    if (dir.toString('utf8', at + 46, at + 46 + n) === 'AndroidManifest.xml') { must(!entry); entry = { how: dir.readUInt16LE(at + 10), size: dir.readUInt32LE(at + 20), at: dir.readUInt32LE(at + 42) }; }
    at += 46 + n + dir.readUInt16LE(at + 30) + dir.readUInt16LE(at + 32);
  }
  must(entry && entry.size < 4 * MB, 'This is not an Android app.');
  const lh = await read(entry.at, 30), packed = await read(entry.at + 30 + lh.readUInt16LE(26) + lh.readUInt16LE(28), entry.size);
  const m = manifest(entry.how ? inflateRawSync(packed, { maxOutputLength: 8 * MB }) : packed);
  must(m.pkg === pkg, `This is a different app (${String(m.pkg).slice(0, 80)}), not Humdono.`);
  must(!m.debug, 'This is a debug build. Build it with “flutter build apk --release”.');
  must(m.code > 0 && /^\d+(\.\d+){1,3}$/.test(m.name), 'The version of this APK is not in the form 1.8.0.');
  return { code: m.code, version: m.name, minSdk: m.minSdk, sha256: whole.digest('hex') };
}

/** The few values we need from Android's packed XML. */
function manifest(b) {
  must(b.length > 8 && b.readUInt16LE(0) === 3);
  let strings = [], ids = []; const out = { minSdk: 1 };
  for (let at = 8; at + 8 <= b.length;) {
    const type = b.readUInt16LE(at), head = b.readUInt16LE(at + 2), n = b.readUInt32LE(at + 4); must(n >= 8 && at + n <= b.length);
    const c = b.subarray(at, at + n); at += n;
    if (type === 1 && !strings.length) {
      const utf8 = c.readUInt32LE(16) & 0x100, from = c.readUInt32LE(20);
      strings = Array.from({ length: Math.min(c.readUInt32LE(8), 50000) }, (_, i) => {
        let p = from + c.readUInt32LE(28 + i * 4);
        if (!utf8) { let l = c.readUInt16LE(p); p += 2; if (l & 0x8000) { l = ((l & 0x7fff) << 16) | c.readUInt16LE(p); p += 2; } return c.toString('utf16le', p, p + l * 2); }
        p += c[p] & 0x80 ? 2 : 1; let l = c[p++]; if (l & 0x80) l = ((l & 0x7f) << 8) | c[p++]; return c.toString('utf8', p, p + l);
      });
    } else if (type === 0x180) ids = Array.from({ length: (n - head) >> 2 }, (_, i) => c.readUInt32LE(head + i * 4));
    else if (type === 0x102) {
      const tag = strings[c.readInt32LE(head + 4)], first = head + c.readUInt16LE(head + 8), step = c.readUInt16LE(head + 10);
      for (let i = 0; i < c.readUInt16LE(head + 12); i++) {
        const a = first + i * step, name = c.readInt32LE(a + 4), id = ids[name], v = c.readInt32LE(a + 16), text = c[a + 15] === 3 ? strings[v] : undefined;
        if (tag === 'manifest') { if (id === 0x0101021b) out.code = v; else if (id === 0x0101021c) out.name = text; else if (strings[name] === 'package') out.pkg = text; }
        else if (tag === 'uses-sdk' && id === 0x0101020c) out.minSdk = v;
        else if (tag === 'application' && id === 0x0101000f) out.debug = v !== 0;
      }
    }
  }
  return out;
}
