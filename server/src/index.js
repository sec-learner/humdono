import { randomBytes } from 'node:crypto';
import { openDb, addUser } from './db.js';
import { createApp } from './app.js';

const env = (k, d) => process.env[k] || d;
const PORT = Number(env('PORT', '8080'));
const db = await openDb(env('MONGO_URL', 'mongodb://127.0.0.1:27017'), env('MONGO_DB', 'humdono'));

if (!await db.users.findOne({}, { projection: { _id: 1 } })) {
  const email = env('ADMIN_EMAIL', 'admin@localhost').toLowerCase(), given = env('ADMIN_PASSWORD');
  const pw = given ?? randomBytes(12).toString('base64url');
  if (pw.length < 12) { console.error('ADMIN_PASSWORD needs at least 12 characters'); process.exit(1); }
  await addUser(db, email, pw, 'owner');
  console.log(`First admin created: ${email}${given ? '' : `  password: ${pw}  (change it after logging in)`}`);
}
const server = await createApp(db, { trustProxy: env('TRUST_PROXY') === '1', secureCookie: env('INSECURE_COOKIE') !== '1', androidCert: env('ANDROID_CERT') });
server.listen(PORT, () => console.log(`Humdono server on port ${PORT}. Admin: /admin`));
for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => { server.close(async () => { await db.close(); process.exit(0); }); server.endLive(); server.closeIdleConnections(); });
