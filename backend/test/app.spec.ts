/* Uji API penuh dengan PostgreSQL asli. Hanya pembacaan foto wajah yang diganti (lihat face.spec.ts untuk model asli). */
process.env.JWT_SECRET ??= 'x'.repeat(40);
process.env.DATA_KEY ??= 'y'.repeat(40);
import { NestExpressApplication } from '@nestjs/platform-express';
import { Test } from '@nestjs/testing';
import ExcelJS from 'exceljs';
import { AddressInfo } from 'net';
import { io, Socket } from 'socket.io-client';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { totpAt } from '../src/common/crypto';
import { PrismaService } from '../src/common/prisma.service';
import { addDays, atLocal, dbDate, localDate } from '../src/common/time';
import { AttendanceService } from '../src/modules/attendance/attendance.service';
import { FaceEngine, FaceReading } from '../src/modules/face/face-engine';
import { seed } from '../src/seed';
import { configure } from '../src/setup';

const TZ = 'Asia/Jakarta', today = localDate(new Date(), TZ), [Y, M] = today.split('-').map(Number);
let app: NestExpressApplication, db: PrismaService, clock = atLocal(today, '07:05', TZ), sock: Socket;
const PASS = 'kata-sandi-uji-1', live: { event: string; data: any }[] = [];
const http = () => request(app.getHttpServer());
const as = (t: string) => ({
  get: (u: string) => http().get(`/api${u}`).auth(t, { type: 'bearer' }), post: (u: string, b: object = {}) => http().post(`/api${u}`).auth(t, { type: 'bearer' }).send(b),
  put: (u: string, b: object) => http().put(`/api${u}`).auth(t, { type: 'bearer' }).send(b), patch: (u: string, b: object) => http().patch(`/api${u}`).auth(t, { type: 'bearer' }).send(b),
  del: (u: string) => http().delete(`/api${u}`).auth(t, { type: 'bearer' }), files: (u: string, field: string, fs: Buffer[], f: object = {}) => {
    const r = http().post(`/api${u}`).auth(t, { type: 'bearer' });
    Object.entries(f).forEach(([k, v]) => r.field(k, v as string));
    fs.forEach((b) => r.attach(field, b, 'x.jpg'));
    return r;
  },
});
let n = 0;
const shot = (who: number, yaw = 0, smile = 0) => Buffer.from(JSON.stringify({ who, yaw, smile, n: n++ }));
const frame = (who: number, c: string) => (c === 'SMILE' ? shot(who, 0, 0.9) : shot(who, c === 'TURN_LEFT' ? 0.2 : -0.2));

async function first(username: string, temp: string) {
  const a = await http().post('/api/auth/login').send({ username, password: temp }).expect(200);
  await as(a.body.accessToken).get('/notifications').expect(403);
  await as(a.body.accessToken).post('/auth/password', { currentPassword: temp, newPassword: PASS }).expect(200);
  return a.body.accessToken as string;
}
let root: string, admin: string, admin2: string, head: string, guru: string, guru2: string;
let sdId: string, tkId: string, sd: string, smk: string, locId: string, e1: any, e2: any;

beforeAll(async () => {
  const mod = await Test.createTestingModule({ imports: [AppModule] }).overrideProvider(FaceEngine).useValue({
    read: async (b: Buffer): Promise<FaceReading> => { const x = JSON.parse(b.toString()); return { descriptor: [x.who, 0], yaw: x.yaw, smile: x.smile }; },
  }).compile();
  app = mod.createNestApplication<NestExpressApplication>();
  configure(app);
  await app.listen(0);
  db = app.get(PrismaService);
  const tables: { t: string }[] = await db.$queryRaw`select tablename as t from pg_tables where schemaname='public' and tablename not like '\_prisma%'`;
  await db.$executeRawUnsafe(`TRUNCATE ${tables.map((x) => `"${x.t}"`).join(',')} RESTART IDENTITY CASCADE`);
  process.env.SEED_ADMIN_PASSWORD = 'awal-super-admin';
  await seed(db); await seed(db);
  jest.spyOn(app.get(AttendanceService), 'now').mockImplementation(() => new Date(clock));
});
afterAll(async () => { sock?.disconnect(); await app.close(); });

it('menyiapkan sekolah, admin, karyawan, dan jadwal', async () => {
  root = await first('superadmin', 'awal-super-admin');
  const ref = (await as(root).get('/reference').expect(200)).body, lvl = (c: string) => ref.levels.find((l: any) => l.code === c).id, pos = (x: string) => ref.positions.find((p: any) => p.name === x).id;
  expect(ref.levels.map((l: any) => l.code)).toEqual(['TK', 'SD', 'SMP', 'SMA', 'SMK']);
  expect(ref.schools).toHaveLength(1); // satu sekolah, dibuat otomatis
  sdId = ref.schools[0].id; sd = lvl('SD'); smk = lvl('SMK');
  await as(root).post('/schools', { name: 'Sekolah kedua' }).expect(404);
  expect((await as(root).patch(`/schools/${sdId}`, { name: 'Sekolah Uji' }).expect(200)).body.name).toBe('Sekolah Uji');
  expect((await as(root).get('/auth/me')).body.school).toMatchObject({ id: sdId, name: 'Sekolah Uji' });
  // Tidak bisa dibuat lewat aplikasi; dipakai untuk memastikan pagar data tetap bekerja.
  tkId = (await db.school.create({ data: { name: 'Di luar' } })).id;
  const mk = async (username: string, role: string, schoolId?: string) => first(username, (await as(root).post('/admins', { username, role, schoolId }).expect(201)).body.temporaryPassword);
  admin = await mk('admin.sd', 'ADMIN'); admin2 = await mk('admin.tk', 'ADMIN', tkId); head = await mk('kepsek.sd', 'PRINCIPAL', sdId);
  e1 = (await as(admin).post('/employees', { levelId: sd, fullName: 'Guru Satu', positionId: pos('Guru') }).expect(201)).body;
  e2 = (await as(admin).post('/employees', { levelId: sd, fullName: 'Guru Dua', positionId: pos('Guru') }).expect(201)).body;
  await as(admin).post('/employees', { fullName: 'Tanpa Jenjang', positionId: pos('Guru') }).expect(400);
  guru = await first('sd-0001', e1.temporaryPassword); guru2 = await first('sd-0002', e2.temporaryPassword);
  await as(admin).post('/schedules', { schoolId: sdId, name: 'Guru SD', weekdays: [0, 1, 2, 3, 4, 5, 6], startTime: '07:00', endTime: '14:00', lateToleranceMin: 0 }).expect(201);
  locId = (await as(admin).post('/locations', { schoolId: sdId, name: 'Gerbang', latitude: -6.2, longitude: 106.8, radiusM: 100 }).expect(201)).body.id;
});

it('mengisolasi data antar sekolah dan membatasi peran', async () => {
  expect((await as(admin2).get('/employees?page=1').expect(200)).body.total).toBe(0);
  await as(admin2).get(`/employees?page=1&schoolId=${sdId}`).expect(403);
  await as(admin2).patch(`/employees/${e1.id}`, { fullName: 'Diretas' }).expect(403);
  await as(admin2).get(`/reports/employees/${e1.id}?year=${Y}&month=${M}`).expect(403);
  await as(admin2).put(`/payroll/settings/${e1.id}`, { hourlyRate: 1, attendanceAllowancePerDay: 0, overtimePerHour: 0, latePerMinute: 0, absentPerDay: 0, components: [] }).expect(403);
  await as(admin2).post('/attendance/qr', { schoolId: sdId, locationId: locId, type: 'CHECK_IN' }).expect(403);
  await as(guru).get('/employees?page=1').expect(403);
  await as(guru).get(`/reports/employees/${e2.id}?year=${Y}&month=${M}`).expect(403);
  await as(head).post('/payroll/generate', { schoolId: sdId, year: Y, month: M }).expect(403);
  await http().get('/api/employees?page=1').expect(401);
});

it('mendaftarkan wajah hanya dengan persetujuan, liveness, dan verifikasi admin', async () => {
  const set = (w: number) => ['F', 'TURN_LEFT', 'TURN_RIGHT', 'SMILE'].map((c) => (c === 'F' ? shot(w) : frame(w, c)));
  await as(guru).files('/faces/enroll', 'frames', set(1), { consent: 'false' }).expect(400);
  await as(guru).files('/faces/enroll', 'frames', [shot(1), shot(1), shot(1), shot(1)], { consent: 'true' }).expect(400);
  const same = shot(1);
  await as(guru).files('/faces/enroll', 'frames', [same, same, same, same], { consent: 'true' }).expect(400);
  await as(guru).files('/faces/enroll', 'frames', set(1), { consent: 'true' }).expect(201);
  await as(guru2).files('/faces/enroll', 'frames', set(1), { consent: 'true' }).expect(409);
  await as(guru2).files('/faces/enroll', 'frames', set(2), { consent: 'true' }).expect(201);
  await as(guru).post('/attendance/start', { type: 'CHECK_IN', latitude: -6.2, longitude: 106.8, accuracyM: 10 }).expect(403);
  await as(admin).post(`/faces/${e1.id}/review`, { approve: true }).expect(200);
  await as(admin).post(`/faces/${e2.id}/review`, { approve: true }).expect(200);
  const stored = await db.employeeFace.findUniqueOrThrow({ where: { employeeId: e1.id } });
  expect(stored.template).not.toContain('[');
  expect(JSON.stringify((await as(admin).get('/employees?page=1')).body)).not.toContain('template');
});

it('absen masuk GPS: menolak di luar radius dan wajah orang lain, lalu menyiarkan real-time', async () => {
  sock = io(`http://127.0.0.1:${(app.getHttpServer().address() as AddressInfo).port}`, { auth: { token: admin }, transports: ['websocket'] });
  sock.onAny((event, data) => live.push({ event, data }));
  await new Promise((r) => sock.once('ready', () => r(0)));
  const gps = { type: 'CHECK_IN', latitude: -6.2, longitude: 106.8, accuracyM: 10 };
  expect((await as(guru).post('/attendance/start', { ...gps, longitude: 106.81 }).expect(403)).body.message).toMatch('m dari Gerbang');
  await as(guru).post('/attendance/start', { ...gps, accuracyM: 500 }).expect(400);
  await as(guru).post('/attendance/start', { ...gps, type: 'CHECK_OUT' }).expect(400);
  const s = (await as(guru).post('/attendance/start', gps).expect(201)).body;
  const url = `/attendance/sessions/${s.sessionId}/complete`, good = (w: number) => [shot(w), ...s.challenges.map((c: string) => frame(w, c))];
  await as(guru2).files(url, 'frames', good(2)).expect(400);
  expect((await as(guru).files(url, 'frames', good(2)).expect(400)).body.message).toMatch('tidak cocok');
  expect((await as(guru).files(url, 'frames', [shot(1), shot(1), shot(1)]).expect(400)).body.message).toMatch(/Gerakan|Senyum/);
  expect((await as(guru).files(url, 'frames', good(1)).expect(201)).body).toMatchObject({ status: 'LATE', time: '07:05', lateMin: 5 });
  await as(guru).files(url, 'frames', good(1)).expect(400);
  const [raw]: { utc: string }[] = await db.$queryRaw`select to_char(check_in_at at time zone 'UTC', 'HH24:MI') utc from attendance_records`;
  expect(raw.utc).toBe('00:05'); // 07:05 WIB, benar juga bila zona waktu server database bukan UTC
  await as(guru).post('/attendance/start', gps).expect(409);
  await new Promise((r) => setTimeout(r, 200));
  expect(live.find((l) => l.event === 'attendance')?.data).toMatchObject({ fullName: 'Guru Satu', type: 'CHECK_IN', status: 'LATE' });
});

it('QR dinamis: sekali pakai per karyawan, kedaluwarsa, dan terikat jenis absensi', async () => {
  const issue = async (type: string) => (await as(admin).post('/attendance/qr', { schoolId: sdId, locationId: locId, type }).expect(201)).body;
  const q = await issue('CHECK_IN');
  expect(q.rotateMs).toBe(5000);
  await as(guru2).post('/attendance/start', { type: 'CHECK_IN', qrToken: q.token.slice(0, 20) + 'zz' + q.token.slice(22) }).expect(400);
  await as(guru2).post('/attendance/start', { type: 'CHECK_IN', qrToken: (await issue('CHECK_OUT')).token }).expect(400);
  const s = (await as(guru2).post('/attendance/start', { type: 'CHECK_IN', qrToken: q.token }).expect(201)).body;
  await as(guru2).post('/attendance/start', { type: 'CHECK_IN', qrToken: q.token }).expect(409);
  const old = await issue('CHECK_IN'), t = clock;
  clock = new Date(t.getTime() + 8001);
  expect((await as(guru2).post('/attendance/start', { type: 'CHECK_IN', qrToken: old.token }).expect(400)).body.message).toMatch('kedaluwarsa');
  clock = atLocal(today, '06:50', TZ);
  await as(guru2).files(`/attendance/sessions/${s.sessionId}/complete`, 'frames', [shot(2), ...s.challenges.map((c: string) => frame(2, c))]).expect(201);
  await as(admin).put('/methods', { schoolId: sdId, mode: 'QR' }).expect(200);
  clock = atLocal(today, '14:00', TZ);
  await as(guru2).post('/attendance/start', { type: 'CHECK_OUT', latitude: -6.2, longitude: 106.8, accuracyM: 5 }).expect(400);
  await as(admin).put('/methods', { schoolId: sdId, mode: 'EITHER' }).expect(200);
});

it('absen pulang terlambat tidak otomatis menjadi lembur; lokasi palsu masuk pemeriksaan', async () => {
  clock = atLocal(today, '17:00', TZ);
  const s = (await as(guru).post('/attendance/start', { type: 'CHECK_OUT', latitude: -6.2, longitude: 106.8, accuracyM: 5, isMocked: true }).expect(201)).body;
  expect((await as(guru).files(`/attendance/sessions/${s.sessionId}/complete`, 'frames', [shot(1), ...s.challenges.map((c: string) => frame(1, c))]).expect(201)).body.review).toBe('NEEDS_REVIEW');
  const r = await db.attendanceRecord.findFirstOrThrow({ where: { employeeId: e1.id } });
  expect(r).toMatchObject({ extraMin: 180, overtimeApprovedMin: 0, workedMin: 415 });
  expect(r.scheduledEnd).toEqual(atLocal(today, '14:00', TZ));
  await as(admin).post(`/attendance/records/${r.id}/overtime`, { minutes: 200 }).expect(400);
  await as(admin).post(`/attendance/records/${r.id}/overtime`, { minutes: 60 }).expect(200);
  await as(admin).post(`/attendance/records/${r.id}/review`, { approve: true }).expect(200);
  await as(admin2).post(`/attendance/records/${r.id}/review`, { approve: false }).expect(403);
});

it('izin dan sakit: bukti wajib, isi file diperiksa, diputuskan admin', async () => {
  const body = { type: 'SICK', startDate: '2027-01-04', endDate: '2027-01-05', reason: 'Demam tinggi' }, jpg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.from('gambar')]);
  await as(guru).files('/leaves', 'file', [], body).expect(400);
  await as(guru).files('/leaves', 'file', [Buffer.from('<script>')], body).expect(400);
  const l = (await as(guru).files('/leaves', 'file', [jpg], body).expect(201)).body;
  expect(l.status).toBe('PENDING');
  await as(guru).files('/leaves', 'file', [jpg], body).expect(400);
  expect((await as(admin).get(`/leaves/${l.id}/document`).expect(200)).body).toEqual(jpg);
  await as(admin2).get(`/leaves/${l.id}/document`).expect(403);
  await as(guru2).get(`/leaves/${l.id}/document`).expect(404);
  await as(guru).post(`/leaves/${l.id}/decide`, { status: 'APPROVED' }).expect(403);
  await as(head).post(`/leaves/${l.id}/decide`, { status: 'REJECTED' }).expect(400);
  await as(head).post(`/leaves/${l.id}/decide`, { status: 'APPROVED', note: 'Semoga cepat sembuh' }).expect(200);
  expect((await as(guru).get('/notifications').expect(200)).body.map((x: any) => x.body).join()).toMatch('disetujui');
  const doc = await db.supportingDocument.findFirstOrThrow();
  expect(Buffer.from(doc.data).includes('gambar')).toBe(false);
});

it('sakit dan izin ditutup untuk hari yang sudah diabsen', async () => {
  const jpg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.from('x')]);
  for (const type of ['SICK', 'LEAVE']) {
    const r = await as(guru).files('/leaves', 'file', [jpg], { type, startDate: today, endDate: today, reason: 'Mendadak sakit' }).expect(400);
    expect(r.body.message).toMatch('sudah absen');
  }
  // Diajukan sebelum absen, lalu orangnya tetap masuk: tidak bisa disetujui lagi.
  const l = await db.leaveRequest.create({ data: { employeeId: e1.id, schoolId: sdId, type: 'LEAVE', startDate: dbDate(today), endDate: dbDate(today), reason: 'Urusan keluarga' } });
  expect((await as(admin).post(`/leaves/${l.id}/decide`, { status: 'APPROVED' }).expect(400)).body.message).toMatch('sudah absen');
  await as(admin).post(`/leaves/${l.id}/decide`, { status: 'REJECTED', note: 'Sudah hadir' }).expect(200);
});

it('koreksi absensi mengubah catatan hanya setelah disetujui', async () => {
  const c = (await as(guru2).post('/attendance/corrections', { date: today, checkOut: '14:00', reason: 'Lupa absen pulang' }).expect(201)).body;
  expect((await db.attendanceRecord.findFirstOrThrow({ where: { employeeId: e2.id } })).checkOutAt).toBeNull();
  await as(admin).post(`/attendance/corrections/${c.id}/decide`, { status: 'APPROVED' }).expect(200);
  await as(admin).post(`/attendance/corrections/${c.id}/decide`, { status: 'APPROVED' }).expect(400);
  expect(await db.attendanceRecord.findFirstOrThrow({ where: { employeeId: e2.id } })).toMatchObject({ workedMin: 420, methodOut: 'KOREKSI' });
});

it('monitoring, rekap, PDF, dan Excel', async () => {
  expect((await as(admin).get('/monitoring/today').expect(200)).body.summary).toMatchObject({ total: 2, present: 2, late: 1, working: 0 });
  await as(admin).get('/monitoring/trend').expect(200);
  const r = (await as(admin).get(`/reports/recap?year=${Y}&month=${M}`).expect(200)).body;
  expect(r.find((x: any) => x.employeeNo === 'SD-0001')).toMatchObject({ present: 1, late: 1, overtimeMin: 60, lateMin: 5 });
  const bin = (r2: request.Test) => r2.buffer().parse((res, cb) => { const p: Buffer[] = []; res.on('data', (d) => p.push(d)); res.on('end', () => cb(null, Buffer.concat(p))); });
  expect((await bin(as(admin).get(`/reports/recap/export?year=${Y}&month=${M}&format=pdf`)).expect(200)).body.subarray(0, 5).toString()).toBe('%PDF-');
  expect((await bin(as(admin).get(`/reports/recap/export?year=${Y}&month=${M}&format=xlsx`)).expect(200)).body.subarray(0, 2).toString()).toBe('PK');
  expect((await bin(as(guru).get(`/reports/employees/${e1.id}/export?year=${Y}&month=${M}&format=pdf`)).expect(200)).body.length).toBeGreaterThan(1000);
});

it('gaji per jam: tarif sekolah Rp15.000, bisa diubah untuk semua atau satu orang', async () => {
  const est = async () => (await as(admin).get(`/reports/pay?from=${today}&to=${today}&employeeId=${e2.id}`).expect(200)).body[0];
  expect(await est()).toMatchObject({ workedMin: 420, hourlyRate: 15_000, net: 105_000 }); // 7 jam
  await as(guru).put('/payroll/rate', { hourlyRate: 99_000 }).expect(403);
  await as(admin).put('/payroll/rate', { hourlyRate: 20_000 }).expect(200);
  expect((await est()).net).toBe(140_000);
  const own = { attendanceAllowancePerDay: 0, overtimePerHour: 0, latePerMinute: 0, absentPerDay: 0, components: [] };
  await as(admin).put(`/payroll/settings/${e2.id}`, { ...own, hourlyRate: 30_000 }).expect(200);
  expect((await est()).net).toBe(210_000);
  await as(admin).put(`/payroll/settings/${e2.id}`, own).expect(200); // dikosongkan: kembali ikut sekolah
  await as(admin).put('/payroll/rate', { hourlyRate: 15_000 }).expect(200);
  expect((await est()).net).toBe(105_000);
});

it('hitungan gaji tidak terlihat oleh karyawan', async () => {
  await as(guru).get(`/payroll/estimate?year=${Y}&month=${M}`).expect(404);
  await as(guru).get(`/reports/pay?from=${today}&to=${today}`).expect(403);
  for (const p of ['/auth/me', '/reference', '/attendance/today', `/reports/employees/${e1.id}?year=${Y}&month=${M}`, '/payroll/mine']) {
    const r = await as(guru).get(p).expect(200);
    expect([p, JSON.stringify(r.body).match(/"(hourlyRate|net|base)"/)]).toEqual([p, null]);
  }
});

it('payroll: persetujuan terpisah dan snapshot tidak berubah', async () => {
  await as(admin).put(`/payroll/settings/${e1.id}`, { attendanceAllowancePerDay: 0, overtimePerHour: 0, latePerMinute: 1000, absentPerDay: 0, components: [{ name: 'Transport', kind: 'ALLOWANCE', amount: 200_000 }] }).expect(200);
  const gen = { schoolId: sdId, year: Y, month: M };
  expect((await as(admin).post('/payroll/generate', gen).expect(201)).body).toEqual({ created: 2, locked: 0 });
  const get = async () => (await as(admin).get(`/payroll?year=${Y}&month=${M}`)).body.items.find((x: any) => x.employeeId === e1.id), p = await get();
  expect(p.net).toBe(103_750 + 200_000 + 15_000 - 5_000); // 6 jam 55 menit, transport, lembur 1 jam, telat 5 menit
  expect((await as(admin).get(`/payroll?year=${Y}&month=${M}`)).body.items.find((x: any) => x.employeeId === e2.id).net).toBe(105_000);
  await as(guru).get(`/payroll/${p.id}/slip`).expect(404);
  await as(head).post(`/payroll/${p.id}/status`, { status: 'APPROVED' }).expect(400);
  await as(admin).post(`/payroll/${p.id}/status`, { status: 'PENDING_APPROVAL' }).expect(200);
  await as(admin).post(`/payroll/${p.id}/status`, { status: 'APPROVED' }).expect(403);
  await as(head).post(`/payroll/${p.id}/status`, { status: 'APPROVED' }).expect(200);
  await db.attendanceRecord.updateMany({ where: { employeeId: e1.id }, data: { lateMin: 300, overtimeApprovedMin: 0 } });
  expect((await as(admin).post('/payroll/generate', gen).expect(201)).body).toEqual({ created: 1, locked: 1 });
  expect((await get()).net).toBe(p.net);
  await as(admin).post(`/payroll/${p.id}/status`, { status: 'PAID' }).expect(200);
  await as(guru).get(`/payroll/${p.id}/slip`).expect(200);
  await as(guru2).get(`/payroll/${p.id}/slip`).expect(404);
  await as(admin).get(`/payroll/export?year=${Y}&month=${M}`).expect(200);
});

it('rekap jam dan gaji: cari satu karyawan, pilih tanggal, ganti tarif, unduh Excel', async () => {
  const get = async (t: string, q: string, code = 200) => (await as(t).get(`/reports/pay?${q}`).expect(code)).body;
  const day = `from=${today}&to=${today}`, end = new Date(Date.UTC(Y, M, 0)).toISOString().slice(0, 10), month = `from=${today.slice(0, 8)}01&to=${end}`;
  const [one, ...none] = await get(admin, `${day}&q=guru dua`);
  expect(none).toHaveLength(0);
  expect(one).toMatchObject({ employeeNo: 'SD-0002', present: 1, workdays: 1, workedMin: 420, hourlyRate: 15_000, net: 105_000 }); // 7 jam
  expect((await get(admin, `${day}&q=sd-0002`)).map((x: any) => x.fullName)).toEqual(['Guru Dua']);
  expect((await get(admin, `${day}&q=sd-0002&rate=20000`))[0].net).toBe(140_000);
  expect((await get(admin, `${day}&q=sd-0002`))[0].net).toBe(105_000); // tarif coba-coba tidak tersimpan
  expect(await get(admin, `${day}&level=SD`)).toHaveLength(2);
  expect(await get(admin, `${day}&level=TK`)).toHaveLength(0);
  expect(await get(admin, `${day}&q=%25`)).toHaveLength(0);
  // Bulan utuh ikut tunjangan bulanan dan sama dengan payroll; sebagian bulan hanya jam kerja.
  await db.attendanceRecord.updateMany({ where: { employeeId: e1.id }, data: { lateMin: 0, overtimeApprovedMin: 60 } });
  expect((await get(admin, `${month}&employeeId=${e1.id}`))[0]).toMatchObject({ base: 103_750, overtime: 15_000, allowance: 200_000, net: 318_750 });
  const part = (await get(admin, `${day}&employeeId=${e1.id}`))[0];
  expect(part.net).toBe(today.endsWith('-01') && end === today ? 318_750 : 118_750);
  expect(part.days).toHaveLength(1);
  expect((await get(admin, `from=${Y - 1}-12-15&to=${Y}-01-15&employeeId=${e1.id}`))[0].months).toHaveLength(2);
  for (const bad of ['from=2026-02-31&to=2026-03-01', 'from=2026-03-02&to=2026-03-01', 'from=2020-01-01&to=2026-01-01', 'from=x&to=y', `${day}&rate=-5`, `${day}&level=XX`]) await get(admin, bad, 400);
  await get(guru, day, 403);
  expect(await get(admin2, day)).toHaveLength(0); // sekolah lain
  await get(admin2, `${day}&schoolId=${sdId}`, 403);

  const book = async (q: string) => {
    const r = await as(admin).get(`/reports/pay/export?${q}`).buffer().parse((res, cb) => { const p: Buffer[] = []; res.on('data', (d) => p.push(d)); res.on('end', () => cb(null, Buffer.concat(p))); }).expect(200);
    const wb = new ExcelJS.Workbook();
    await wb.xlsx.load(r.body);
    return wb;
  };
  const find = (ws: ExcelJS.Worksheet, label: string) => { let v: any; ws.eachRow((r) => { if (r.getCell(1).value === label) v = r.getCell(9).value; }); return v; };
  const solo = await book(`${day}&q=sd-0002`), ws = solo.worksheets[0];
  expect(solo.worksheets.map((w) => w.name)).toEqual(['SD-0002']);
  expect(find(ws, 'Total jam kerja').result.toISOString()).toMatch('T07:00:00'); // terbaca sebagai lama waktu, bukan teks
  expect(find(ws, 'Gaji per jam')).toBe(15_000);
  expect(find(ws, 'TOTAL GAJI')).toMatchObject({ result: 105_000, formula: expect.stringContaining('I14') });
  const all = await book(`${month}`);
  expect(all.worksheets.map((w) => w.name)).toEqual(['Semua karyawan', 'SD-0002', 'SD-0001']);
  await as(admin).get(`/reports/pay/export?${day}&q=tidakada`).expect(404);
  expect(await db.auditLog.count({ where: { action: 'EXPORT', entity: 'pay_report' } })).toBe(2);
});

it('sakit atau izin hari itu menutup absen; hari lain tetap terbuka', async () => {
  const day1 = addDays(today, 1), day2 = addDays(today, 2), jpg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.from('x')]), old = clock;
  const start = () => as(guru2).post('/attendance/start', { type: 'CHECK_IN', latitude: -6.2, longitude: 106.8, accuracyM: 5 }), now = async () => (await as(guru2).get('/attendance/today').expect(200)).body.leave;
  const ask = async (type: string, date: string) => (await as(guru2).files('/leaves', 'file', [jpg], { type, startDate: date, endDate: date, reason: 'Keperluan keluarga' }).expect(201)).body.id;
  const id = await ask('LEAVE', day1);
  expect(await now()).toBeNull(); // izin besok tidak menutup hari ini
  clock = atLocal(day1, '07:00', TZ);
  expect(await now()).toEqual({ type: 'LEAVE', status: 'PENDING', endDate: day1 });
  expect((await start().expect(403)).body.message).toMatch('izin hari ini');
  await as(admin).post(`/leaves/${id}/decide`, { status: 'REJECTED', note: 'Tetap masuk' }).expect(200);
  const s = (await start().expect(201)).body; // ditolak admin: terbuka lagi
  // Absen sudah dimulai, lalu mengajukan sakit: wajah yang dikirim belakangan tetap ditolak.
  const sick = await ask('SICK', day1);
  await as(guru2).files(`/attendance/sessions/${s.sessionId}/complete`, 'frames', [shot(2), ...s.challenges.map((c: string) => frame(2, c))]).expect(403);
  await as(admin).post(`/leaves/${sick}/decide`, { status: 'APPROVED' }).expect(200);
  expect((await start().expect(403)).body.message).toMatch('sakit hari ini');
  expect(await db.attendanceRecord.count({ where: { employeeId: e2.id, date: dbDate(day1) } })).toBe(0);
  clock = atLocal(day2, '07:00', TZ);
  expect(await now()).toBeNull();
  await start().expect(201);
  // Izin per jam: tetap harus absen.
  await db.leaveRequest.create({ data: { employeeId: e2.id, schoolId: sdId, type: 'LEAVE', startDate: dbDate(day2), endDate: dbDate(day2), startTime: '10:00', endTime: '11:00', reason: 'Ke bank', status: 'APPROVED' } });
  await start().expect(201);
  // Koreksi tidak bisa menjadi jalan belakang.
  const past = addDays(today, -3);
  await db.leaveRequest.create({ data: { employeeId: e2.id, schoolId: sdId, type: 'SICK', startDate: dbDate(past), endDate: dbDate(past), reason: 'Demam', status: 'APPROVED' } });
  expect((await as(guru2).post('/attendance/corrections', { date: past, checkIn: '07:00', checkOut: '14:00', reason: 'Tetap masuk' }).expect(400)).body.message).toMatch('ditutup');
  clock = old;
});

it('asisten hanya melihat data sesuai hak akses', async () => {
  expect((await as(admin).post('/ai/ask', { question: 'Berapa guru SD yang terlambat bulan ini?' }).expect(200)).body.answer).toMatch('1 guru SD terlambat');
  expect((await as(admin2).post('/ai/ask', { question: 'Berapa guru yang terlambat bulan ini?' }).expect(200)).body.answer).toMatch('Tidak ada');
  await as(guru).post('/ai/ask', { question: 'Total gaji bulan ini?' }).expect(403);
  for (const u of [`/ai/anomalies?year=${Y}&month=${M}`, `/ai/report?year=${Y}&month=${M}`, '/ai/recommendations', '/audit-logs?page=1', '/schedules', '/attendance/reviews']) await as(admin).get(u).expect(200);
  for (const u of ['/attendance/today', '/attendance/history?page=1', '/schedules/mine', '/leaves/mine', '/attendance/corrections', '/payroll/mine']) await as(guru).get(u).expect(200);
});

it('daftar sendiri: kode sekolah, rekam wajah, lalu persetujuan admin', async () => {
  const code = (await as(admin).get('/reference')).body.schools[0].registrationCode as string;
  expect(code).toMatch(/^[A-Z2-9]{8}$/);
  expect(JSON.stringify((await as(guru).get('/reference')).body)).not.toContain(code);
  await http().get('/api/auth/register?code=SALAH').expect(404);
  const info = (await http().get(`/api/auth/register?code=${code.toLowerCase()}`).expect(200)).body;
  expect(info.school).toBe('Sekolah Uji');
  expect(info.levels.map((l: any) => l.code)).toEqual(['TK', 'SD', 'SMP', 'SMA', 'SMK']);
  const body = { code, levelId: smk, employeeNo: 'SD-900', fullName: 'Guru Baru', positionId: info.positions[0].id, phone: '081234567890', password: PASS };
  await http().post('/api/auth/register').send({ ...body, password: 'pendek' }).expect(400);
  await http().post('/api/auth/register').send({ ...body, role: 'SUPER_ADMIN' }).expect(400);
  expect((await http().post('/api/auth/register').send({ ...body, levelId: undefined }).expect(400)).body.message).toMatch('jenjang');
  const made = (await http().post('/api/auth/register').send(body).expect(201)).body, t = made.accessToken;
  expect(made.employeeNo).toBe('SMK-0003'); // jenjang + nomor urut, bukan SD-900 yang dikirim
  expect((await as(t).get('/attendance/today').expect(200)).body.approval).toBe('PENDING');
  await as(t).post('/attendance/corrections', { date: today, checkIn: '07:00', reason: 'mencoba curang' }).expect(403);
  const [r] = (await as(admin).get('/registrations').expect(200)).body;
  expect((await as(admin2).get('/registrations').expect(200)).body).toHaveLength(0);
  await as(admin2).post(`/registrations/${r.id}/decide`, { approve: true }).expect(403);
  await as(admin).post(`/registrations/${r.id}/decide`, { approve: true }).expect(400);
  await as(t).files('/faces/enroll', 'frames', [shot(9), frame(9, 'TURN_LEFT'), frame(9, 'TURN_RIGHT'), frame(9, 'SMILE')], { consent: 'true' }).expect(201);
  await as(admin).post(`/faces/${r.id}/review`, { approve: true }).expect(400);
  clock = atLocal(today, '07:00', TZ);
  await as(t).post('/attendance/start', { type: 'CHECK_IN', latitude: -6.2, longitude: 106.8, accuracyM: 5 }).expect(403);
  expect((await as(admin).get('/monitoring/today')).body.summary.total).toBe(2);
  await as(admin).post(`/registrations/${r.id}/decide`, { approve: true }).expect(200);
  const s = (await as(t).post('/attendance/start', { type: 'CHECK_IN', latitude: -6.2, longitude: 106.8, accuracyM: 5 }).expect(201)).body;
  await as(t).files(`/attendance/sessions/${s.sessionId}/complete`, 'frames', [shot(9), ...s.challenges.map((c: string) => frame(9, c))]).expect(201);
  // Nama sama, didaftarkan bersamaan: ID tetap berbeda.
  const same = await Promise.all([1, 2, 3].map(() => http().post('/api/auth/register').send(body).expect(201)));
  expect(new Set(same.map((x) => x.body.employeeNo)).size).toBe(3);
  for (const x of (await as(admin).get('/registrations')).body) await as(admin).post(`/registrations/${x.id}/decide`, { approve: false }).expect(200);
  await http().post('/api/auth/login').send({ username: same[0].body.employeeNo, password: PASS }).expect(401);
  await as(admin).post(`/schools/${sdId}/registration-code`, { enabled: false }).expect(200);
  await http().get(`/api/auth/register?code=${code}`).expect(404);
});

it('keamanan: setiap alamat terkunci tanpa login, dan karyawan tidak bisa memakai alamat admin', async () => {
  const stack = (app.getHttpAdapter().getInstance() as any).router.stack.filter((l: any) => l.route);
  const routes: [string, string][] = stack.flatMap((l: any) => Object.keys(l.route.methods).map((m) => [m, l.route.path]));
  expect(routes.length).toBeGreaterThan(60);
  const open = new Set(['get /api/health', 'post /api/auth/login', 'post /api/auth/refresh', 'post /api/auth/forget', 'get /api/auth/register', 'post /api/auth/register']);
  const fill = (p: string) => p.replace(/:\w+/g, '00000000-0000-4000-8000-000000000000');
  const leaks: string[] = [];
  for (const [m, p] of routes) {
    const key = `${m} ${p}`;
    if (open.has(key)) continue;
    const r = await (http() as any)[m](fill(p)).send({});
    if (r.status !== 401) leaks.push(`${key} -> ${r.status}`);
  }
  expect(leaks).toEqual([]);

  // Alamat yang memang untuk karyawan; semua yang lain harus ditolak.
  const own = [/^\S+ \/api\/auth\//, /^get \/api\/(reference|attendance\/(today|history|corrections)|schedules\/mine|leaves\/mine|leaves\/:id\/document|payroll\/(mine|:id\/slip)|notifications|reports\/employees\/:id(\/export)?)$/,
    /^post \/api\/(attendance\/(start|corrections|sessions\/:id\/complete)|leaves|faces\/enroll|payroll\/:id\/status|notifications\/(read-all|:id\/read))$/, /^patch \/api\/employees\/me$/, /^delete \/api\/faces\/me$/];
  const wrong: string[] = [];
  for (const [m, p] of routes) {
    const key = `${m} ${p}`;
    if (open.has(key) || own.some((x) => x.test(key))) continue;
    const r = await (http() as any)[m](fill(p)).set('Authorization', `Bearer ${guru}`).send({});
    if (r.status !== 403) wrong.push(`${key} -> ${r.status}`);
  }
  expect(wrong).toEqual([]);
  // Milik orang lain, meski alamatnya boleh dipakai.
  const [p] = await db.payrollRecord.findMany({ where: { employeeId: e2.id } });
  await as(guru).get(`/payroll/${p.id}/slip`).expect(404);
  await as(guru).post(`/payroll/${p.id}/status`, { status: 'PAID' }).then((r: any) => expect(r.status).toBeGreaterThanOrEqual(400));
});

it('keamanan: data rahasia tidak pernah keluar, dan header pelindung terpasang', async () => {
  const bodies = await Promise.all(['/auth/me', '/reference', '/employees?page=1', '/admins', '/registrations', '/audit-logs?page=1', '/faces/pending'].map(async (p) => JSON.stringify((await as(root).get(p).expect(200)).body)));
  for (const b of bodies) expect(b).not.toMatch(/passwordHash|password_hash|tokenHash|mfaSecret|"template"|\$argon2/);
  expect(JSON.stringify(await db.user.findMany())).not.toContain(PASS);
  const h = (await http().get('/api/health')).headers;
  expect(h['content-security-policy']).toMatch("script-src 'self'");
  expect(h['x-content-type-options']).toBe('nosniff');
  expect(h['strict-transport-security']).toBeDefined();
  expect(h['cache-control']).toBe('no-store');
  expect(h['x-powered-by']).toBeUndefined();
  for (const username of ["' OR 1=1 --", 'superadmin\u0000', '{"$ne":null}']) expect((await http().post('/api/auth/login').send({ username, password: 'x' })).status).toBeGreaterThanOrEqual(400);
  await http().post('/api/auth/login').send({ username: { $ne: null }, password: { $ne: null } }).expect(400);
  const forged = [Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url'), Buffer.from(JSON.stringify({ sub: e1.userId, sid: 'x' })).toString('base64url'), ''].join('.');
  await http().get('/api/auth/me').set('Authorization', `Bearer ${forged}`).expect(401);
});

it('sesi: rotasi refresh token, deteksi pemakaian ulang, MFA, penguncian, pencabutan', async () => {
  const log = (b: object) => http().post('/api/auth/login').send(b), ref = (t: string) => http().post('/api/auth/refresh').send({ refreshToken: t });
  const a = (await log({ username: 'sd-0002', password: PASS }).expect(200)).body, b = (await ref(a.refreshToken).expect(200)).body;
  // Jawaban b hilang di jalan: ponsel mencoba lagi dengan token lamanya dan tetap masuk.
  const c = (await ref(a.refreshToken).expect(200)).body, d = (await ref(c.refreshToken).expect(200)).body;
  // Token yang sudah dua langkah tertinggal adalah salinan: seluruh sesi dicabut.
  await ref(a.refreshToken).expect(401);
  await ref(d.refreshToken).expect(401);
  // Dua ponsel memegang token yang sama (dicuri): begitu keduanya dipakai, sesi mati.
  const e = (await log({ username: 'sd-0002', password: PASS }).expect(200)).body, thief = (await ref(e.refreshToken).expect(200)).body, owner = (await ref(e.refreshToken).expect(200)).body;
  await ref(owner.refreshToken).expect(200);
  await ref(thief.refreshToken).expect(401);
  // Sesi diperpanjang setiap dipakai; admin lebih pendek daripada karyawan.
  const days = async (token: string) => Math.round(((await db.userSession.findUniqueOrThrow({ where: { id: token.split('.')[0] } })).expiresAt.getTime() - Date.now()) / 86400_000);
  const g = (await log({ username: 'sd-0002', password: PASS }).expect(200)).body, sid = g.refreshToken.split('.')[0];
  await db.userSession.update({ where: { id: sid }, data: { expiresAt: new Date(Date.now() + 86400_000) } });
  expect(await days((await ref(g.refreshToken).expect(200)).body.refreshToken)).toBe(90);
  expect(await days((await log({ username: 'admin.sd', password: PASS }).expect(200)).body.refreshToken)).toBe(14);
  // Hapus akun dari ponsel: token yang diingat langsung mati, dan tebakan asal tidak berpengaruh.
  const h = (await log({ username: 'sd-0002', password: PASS }).expect(200)).body, forget = (t: string) => http().post('/api/auth/forget').send({ refreshToken: t }).expect(200);
  await forget(`${h.refreshToken.split('.')[0]}.tebakan`);
  const h2 = (await ref(h.refreshToken).expect(200)).body;
  await forget(h2.refreshToken);
  await ref(h2.refreshToken).expect(401);
  await as(b.accessToken).get('/auth/me').expect(401);
  const { secret } = (await as(root).post('/auth/mfa/setup').expect(200)).body, step = Math.floor(Date.now() / 30000);
  await as(root).post('/auth/mfa/enable', { code: totpAt(secret, step) }).expect(200);
  expect((await log({ username: 'superadmin', password: PASS }).expect(200)).body).toEqual({ mfaRequired: true });
  await log({ username: 'superadmin', password: PASS, code: totpAt(secret, step) }).expect(401);
  await log({ username: 'superadmin', password: PASS, code: totpAt(secret, step + 1) }).expect(200);
  await as(root).patch(`/employees/${e2.id}`, { active: false }).expect(200);
  await as(guru2).get('/auth/me').expect(401);
  await as(root).del(`/employees/${e1.id}`).expect(200);
  expect(await db.employeeFace.count({ where: { employeeId: e1.id } })).toBe(0);
  await db.user.update({ where: { username: 'admin.tk' }, data: { failedLogins: 4 } });
  await log({ username: 'admin.tk', password: 'salah' }).expect(401);
  await log({ username: 'admin.tk', password: PASS }).expect(403);
  for (let i = 0; i < 60; i++) await log({ username: 'tidak.ada', password: 'x' });
  await log({ username: 'tidak.ada', password: 'x' }).expect(429);
});
