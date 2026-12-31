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
  const s = ref.schools[0], code = s.registrationCode;
  await call('PATCH', `/schools/${s.id}`, { name: 'Sekolah Uji Emulator' }, t);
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
} else if (mode === 'izin') {
  // Karyawan kedua yang hari ini mengajukan izin: layar absennya harus tertutup.
  const t = await login(PASS), ref = await call('GET', '/reference', null, t);
  const e = await call('POST', '/employees', { levelId: ref.levels.find((l) => l.code === 'SD').id, fullName: 'Rina Izin', positionId: ref.positions[0].id }, t);
  const go = async (p) => (await call('POST', '/auth/login', { username: e.employeeNo, password: p })).accessToken;
  await call('POST', '/auth/password', { currentPassword: e.temporaryPassword, newPassword: PASS }, await go(e.temporaryPassword));
  const today = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 10), f = new FormData();
  for (const [k, v] of Object.entries({ type: 'LEAVE', startDate: today, endDate: today, reason: 'Urusan keluarga' })) f.append(k, v);
  f.append('file', new Blob([Buffer.from('ffd8ffe000104a46', 'hex')]), 'bukti.jpg');
  const r = await fetch(API + '/leaves', { method: 'POST', headers: { authorization: `Bearer ${await go(PASS)}` }, body: f });
  if (!r.ok) throw new Error(await r.text());
  console.log(e.employeeNo);
} else if (mode === 'qr') {
  const u = JSON.parse(fs.readFileSync(FILE)), t = await login(PASS), out = process.argv[3];
  for (;;) {
    const r = await call('POST', '/attendance/qr', { schoolId: u.school, locationId: u.location, type: 'CHECK_IN' }, t);
    fs.writeFileSync(out + '.tmp', r.token); fs.renameSync(out + '.tmp', out);
    await new Promise((f) => setTimeout(f, 3000));
  }
}
