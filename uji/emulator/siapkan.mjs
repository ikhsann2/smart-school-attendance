// Menyiapkan sekolah uji lewat API, lalu: node siapkan.mjs qr <folder>  terus memperbarui QR; node siapkan.mjs setujui  menyetujui pendaftar.
import fs from 'node:fs';
const API = 'http://localhost:3000/api', PASS = 'uji-emulator-123', FILE = '/tmp/uji.json';
const call = async (method, path, body, token) => {
  const r = await fetch(API + path, { method, headers: { 'content-type': 'application/json', ...(token && { authorization: `Bearer ${token}` }) }, body: body && JSON.stringify(body) });
  const t = await r.json();
  if (!r.ok) throw new Error(`${method} ${path}: ${r.status} ${JSON.stringify(t)}`);
  return t;
};
const login = async (p) => (await call('POST', '/auth/login', { username: 'superadmin', password: p })).accessToken;
const mode = process.argv[2];

if (mode === 'awal') {
  const first = process.env.SEED_ADMIN_PASSWORD;
  await call('POST', '/auth/password', { currentPassword: first, newPassword: PASS }, await login(first));
  const t = await login(PASS), ref = await call('GET', '/reference', null, t);
  const s = await call('POST', '/schools', { name: 'SD Uji Emulator', levelId: ref.levels.find((l) => l.code === 'SD').id }, t);
  const code = (await call('GET', '/reference', null, t)).schools.find((x) => x.id === s.id).registrationCode;
  const [h, m] = new Date(Date.now() + 7 * 3600e3).toISOString().slice(11, 16).split(':').map(Number), from = Math.max(0, h * 60 + m - 5);
  const hm = (x) => `${String(Math.floor(x / 60) % 24).padStart(2, '0')}:${String(x % 60).padStart(2, '0')}`;
  await call('POST', '/schedules', { schoolId: s.id, name: 'Uji', weekdays: [0, 1, 2, 3, 4, 5, 6], startTime: hm(from), endTime: hm(from + 480), lateToleranceMin: 120 }, t);
  const l = await call('POST', '/locations', { schoolId: s.id, name: 'Gerbang', latitude: -6.2, longitude: 106.8, radiusM: 100 }, t);
  fs.writeFileSync(FILE, JSON.stringify({ school: s.id, location: l.id, code }));
  console.log(code);
} else if (mode === 'setujui') {
  const t = await login(PASS), l = await call('GET', '/registrations', null, t);
  for (const r of l) await call('POST', `/registrations/${r.id}/decide`, { approve: true }, t);
  console.log(l.map((r) => `${r.employeeNo} ${r.fullName}`).join(', '));
} else if (mode === 'qr') {
  const u = JSON.parse(fs.readFileSync(FILE)), t = await login(PASS), out = process.argv[3];
  for (;;) {
    const r = await call('POST', '/attendance/qr', { schoolId: u.school, locationId: u.location, type: 'CHECK_IN' }, t);
    fs.writeFileSync(out + '.tmp', r.token); fs.renameSync(out + '.tmp', out);
    await new Promise((f) => setTimeout(f, 3000));
  }
}
