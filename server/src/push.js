// Google's push service wakes a sleeping phone, the way other chat apps do it.
// It is told that something came and nothing else: no name, no text, no key.
import { createSign } from 'node:crypto';

const PACKAGE = 'app.humdono.care', SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');
const parse = (s, what) => { try { return JSON.parse(Buffer.from(s, 'base64').toString('utf8')); } catch { throw new Error(`${what} is not readable`); } };

/** Both files come from the Firebase console, in base64. Null when they are not set. */
export function openPush({ app, key, fetch = globalThis.fetch } = {}) {
  if (!app && !key) return null;
  if (!app || !key) throw new Error('Push needs both files: google-services.json and the service account key');
  const g = parse(app, 'google-services.json'), k = parse(key, 'The service account key');
  const c = g.client?.find((x) => x.client_info?.android_client_info?.package_name === PACKAGE);
  if (!c) throw new Error(`google-services.json is not for ${PACKAGE}`);
  if (k.type !== 'service_account' || !k.private_key || !k.client_email) throw new Error('That is not a service account key');
  if (k.project_id !== g.project_info.project_id) throw new Error('The two files are from different Firebase projects');
  // What a phone needs to register. Google puts the same values in every app file.
  const config = { on: true, project: g.project_info.project_id, sender: String(g.project_info.project_number), app: c.client_info.mobilesdk_app_id, key: c.api_key?.[0]?.current_key };
  if (!config.key || !config.app) throw new Error('google-services.json is incomplete. Download it again.');

  let token, until = 0, asking;
  const login = () => asking ??= (async () => {
    const t = Math.floor(Date.now() / 1000), head = `${b64({ alg: 'RS256', typ: 'JWT' })}.${b64({ iss: k.client_email, scope: SCOPE, aud: 'https://oauth2.googleapis.com/token', iat: t, exp: t + 3600 })}`;
    const jwt = `${head}.${createSign('RSA-SHA256').update(head).sign(k.private_key, 'base64url')}`;
    const r = await fetch('https://oauth2.googleapis.com/token', { method: 'POST', body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: jwt }), signal: AbortSignal.timeout(15e3) });
    const j = await r.json();
    if (!r.ok) throw new Error(`Google refused the key: ${j.error_description ?? j.error ?? r.status}`);
    token = j.access_token; until = Date.now() + (j.expires_in - 300) * 1000;
  })().finally(() => { asking = null; });

  async function post(body) {
    if (Date.now() >= until) await login();
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${config.project}/messages:send`, { method: 'POST', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: JSON.stringify(body), signal: AbortSignal.timeout(15e3) });
    if (r.status === 401) until = 0;
    return { status: r.status, j: await r.json().catch(() => ({})) };
  }
  const code = (r) => r.j.error?.details?.find((d) => d.errorCode)?.errorCode;

  return {
    config,
    /** 'sent', 'gone' when that phone no longer has the app, or 'failed'. */
    async send(to, data) {
      for (let i = 0; i < 3; i++) {
        if (i) await new Promise((r) => setTimeout(r, 1000 * i).unref());
        let r; try { r = await post({ message: { token: to, data, android: { priority: 'HIGH', ttl: '604800s' } } }); } catch (e) { r = { status: 0, j: { error: { message: e.message } } }; }
        if (r.status === 200) return 'sent';
        if (code(r) === 'UNREGISTERED' || code(r) === 'SENDER_ID_MISMATCH') return 'gone';
        if (r.status && r.status !== 401 && r.status !== 429 && r.status < 500 || i === 2) { console.error('push', r.status, r.j.error?.message ?? ''); return 'failed'; }
      }
    },
    /** Asks Google to look at a message without sending it. */
    async check() {
      const r = await post({ validate_only: true, message: { topic: 'check', data: { n: '0' } } });
      if (r.status !== 200) throw new Error(`Google answered ${r.status}: ${r.j.error?.message ?? ''}`);
    },
  };
}

// node src/push.js: are the two files right, and does Google accept them?
if (process.argv[1] === import.meta.filename) {
  try {
    const p = openPush({ app: process.env.PUSH_APP, key: process.env.PUSH_KEY });
    if (!p) throw new Error('not set up');
    await p.check(); console.log(`Push works. Firebase project: ${p.config.project}`);
  } catch (e) { console.error(`PUSH: ${e.message}`); process.exit(1); }
}
