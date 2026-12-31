process.env.JWT_SECRET ??= 'x'.repeat(40);
process.env.DATA_KEY ??= 'y'.repeat(40);
import { checkTotp, decryptText, encryptText, signQr, totpAt, verifyQr } from '../src/common/crypto';
import { atLocal, dbDate, haversineM, localDate } from '../src/common/time';
import { detectAnomalies, parseQuestion } from '../src/modules/ai/logic';
import { checkChallenges, FaceReading } from '../src/modules/face/face-engine';
import { sniff } from '../src/modules/leave/leave';
import { calculatePay } from '../src/modules/payroll/calc';
import type { Recap } from '../src/modules/reports/recap';
import { computeTimes, resolveSchedule, Sched, windowError } from '../src/modules/schedules/rules';

const JKT = 'Asia/Jakarta', D = '2026-12-07'; // Senin
const at = (h: string) => atLocal(D, h, JKT);
const sched = (x: Partial<Sched> = {}): Sched => ({
  employeeId: null, positionId: null, levelId: null, weekday: 1, date: null, isHoliday: false, startTime: '07:00', endTime: '14:00', lateToleranceMin: 10, openBeforeMin: 60,
  closeAfterStartMin: 180, checkOutUntilMin: 240, breakMin: 0, effectiveFrom: dbDate('2026-01-01'), effectiveTo: null, createdAt: new Date(0), name: 's', ...x,
});
const base = { scheduledStart: at('07:00'), scheduledEnd: at('14:00'), breakMin: 0, toleranceMin: 10 };

describe('perhitungan jam kerja', () => {
  it('pulang 17.00 pada jadwal 14.00: jadwal tetap, 3 jam dicatat terpisah, bukan jam kerja', () => {
    expect(computeTimes({ ...base, checkInAt: at('07:00'), checkOutAt: at('17:00') })).toEqual({ lateMin: 0, workedMin: 420, extraMin: 180, status: 'PRESENT' });
  });
  it('datang lebih awal tidak menambah jam kerja', () => expect(computeTimes({ ...base, checkInAt: at('06:20'), checkOutAt: at('14:00') }).workedMin).toBe(420));
  it('toleransi keterlambatan', () => {
    expect(computeTimes({ ...base, checkInAt: at('07:10'), checkOutAt: null }).status).toBe('PRESENT');
    expect(computeTimes({ ...base, checkInAt: at('07:11'), checkOutAt: null })).toMatchObject({ status: 'LATE', lateMin: 11 });
  });
  it('istirahat dikurangi', () => expect(computeTimes({ ...base, breakMin: 60, checkInAt: at('07:00'), checkOutAt: at('14:00') }).workedMin).toBe(360));
});

describe('jadwal', () => {
  const emp = { id: 'e', positionId: 'p', levelId: 'sd' };
  it('karyawan > jabatan > sekolah, dan tanggal khusus paling kuat', () => {
    const all = [sched({ name: 'school' }), sched({ name: 'pos', positionId: 'p' }), sched({ name: 'emp', employeeId: 'e' })];
    expect(resolveSchedule(all, emp, D)?.name).toBe('emp');
    expect(resolveSchedule(all, { id: 'x', positionId: 'p', levelId: 'sd' }, D)?.name).toBe('pos');
    expect(resolveSchedule([...all, sched({ name: 'libur', weekday: null, date: dbDate(D), isHoliday: true })], emp, D)?.name).toBe('libur');
  });
  it('jadwal jenjang hanya untuk jenjang itu, dan kalah dari jabatan', () => {
    const all = [sched({ name: 'school' }), sched({ name: 'tk', levelId: 'tk' }), sched({ name: 'sma', levelId: 'sma' }), sched({ name: 'pos', positionId: 'p' }), sched({ name: 'pos-tk', positionId: 'p', levelId: 'tk' })];
    const who = (positionId: string, levelId: string) => resolveSchedule(all, { id: 'x', positionId, levelId }, D)?.name;
    expect([who('q', 'sd'), who('q', 'tk'), who('q', 'sma'), who('p', 'sma'), who('p', 'tk')]).toEqual(['school', 'tk', 'sma', 'pos', 'pos-tk']);
  });
  it('versi lama tetap berlaku untuk tanggal lama', () => {
    const all = [sched({ name: 'lama', effectiveTo: dbDate('2026-12-07') }), sched({ name: 'baru', effectiveFrom: dbDate('2026-12-08') })];
    expect(resolveSchedule(all, emp, '2026-12-07')?.name).toBe('lama');
    expect(resolveSchedule(all, emp, '2026-12-14')?.name).toBe('baru');
  });
  it('jendela absen dan shift malam', () => {
    expect(windowError(sched(), D, JKT, 'CHECK_IN', at('05:30'))).toMatch('belum dibuka');
    expect(windowError(sched(), D, JKT, 'CHECK_IN', at('07:05'))).toBeNull();
    expect(windowError(sched(), D, JKT, 'CHECK_IN', at('11:00'))).toMatch('lewat');
    expect(windowError(sched({ startTime: '22:00', endTime: '06:00' }), D, JKT, 'CHECK_OUT', atLocal('2026-12-08', '06:30', JKT))).toBeNull();
  });
  it('zona waktu', () => { expect(localDate(new Date('2026-12-06T18:00:00Z'), JKT)).toBe(D); expect(at('07:00').toISOString()).toBe('2026-12-07T00:00:00.000Z'); });
});

describe('keamanan', () => {
  it('QR yang diubah ditolak', () => {
    const id = '3f2b8c1a-0d4e-4f6a-9b7c-1234567890ab', t = signQr(id);
    expect(t).toHaveLength(43);
    expect(verifyQr(t)).toBe(id);
    expect(verifyQr((t[0] === 'A' ? 'B' : 'A') + t.slice(1))).toBeNull();
    expect(verifyQr(t.slice(0, 30) + (t[30] === 'A' ? 'B' : 'A') + t.slice(31))).toBeNull();
    expect(verifyQr('abc')).toBeNull();
  });
  it('enkripsi acak dan utuh', () => { const a = encryptText('rahasia'); expect(a).not.toBe(encryptText('rahasia')); expect(decryptText(a)).toBe('rahasia'); });
  it('TOTP sesuai vektor RFC 6238 dan tidak bisa dipakai ulang', () => {
    const key = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
    expect(totpAt(key, 1)).toBe('287082');
    expect(checkTotp(key, '287082', 0, 59_000)).toBe(1);
    expect(checkTotp(key, '287082', 1, 59_000)).toBeNull();
  });
  it('jenis file dari isi', () => { expect(sniff(Buffer.from('%PDF-1.7'))).toBe('application/pdf'); expect(sniff(Buffer.from('<html>'))).toBeNull(); });
  it('jarak GPS', () => expect(haversineM(-6.2, 106.8, -6.2, 106.801)).toBeCloseTo(110.5, 0));
});

describe('liveness', () => {
  const f = (yaw: number, smile = 0): FaceReading => ({ descriptor: [], yaw, smile });
  it('menerima gerakan benar, termasuk kamera yang mencerminkan', () => {
    expect(checkChallenges(f(0), [f(0.2), f(-0.2)], ['TURN_LEFT', 'TURN_RIGHT'])).toBeNull();
    expect(checkChallenges(f(0), [f(-0.2), f(0.2)], ['TURN_LEFT', 'TURN_RIGHT'])).toBeNull();
  });
  it('menolak foto diam, arah sama, dan senyum sejak awal', () => {
    expect(checkChallenges(f(0), [f(0.01), f(0)], ['TURN_LEFT', 'SMILE'])).toMatch('menoleh');
    expect(checkChallenges(f(0), [f(0.2), f(0.2)], ['TURN_LEFT', 'TURN_RIGHT'])).toMatch('Arah');
    expect(checkChallenges(f(0, 0.9), [f(0, 0.95)], ['SMILE'])).toMatch('Senyum');
  });
});

describe('payroll', () => {
  const none = { attendanceAllowancePerDay: 0, overtimePerHour: 0, latePerMinute: 0, absentPerDay: 0 }, worked = (workedMin: number, x = {}) => ({ workedMin, present: 1, absent: 0, lateMin: 0, overtimeMin: 0, ...x });
  it.each([[60, 15_000], [120, 30_000], [90, 22_500], [160 * 60, 2_400_000], [0, 0]])('%i menit kerja x Rp15.000 per jam = Rp%i', (min, want) => {
    expect(calculatePay({ hourlyRate: 15_000, ...none }, [], worked(min)).net).toBe(want);
  });
  it('lembur disetujui memakai tarif per jam yang sama, kecuali tarif lembur diisi', () => {
    expect(calculatePay({ hourlyRate: 15_000, ...none }, [], worked(60, { overtimeMin: 60 })).net).toBe(30_000);
    expect(calculatePay({ hourlyRate: 15_000, ...none, overtimePerHour: 20_000 }, [], worked(60, { overtimeMin: 60 })).net).toBe(35_000);
  });
  it('tunjangan dan potongan', () => {
    const r = calculatePay({ hourlyRate: 15_000, attendanceAllowancePerDay: 20_000, overtimePerHour: 30_000, latePerMinute: 500, absentPerDay: 100_000 },
      [{ name: 'Jabatan', kind: 'ALLOWANCE', amount: 500_000 }, { name: 'Koperasi', kind: 'DEDUCTION', amount: 50_000 }], { workedMin: 6000, present: 20, absent: 1, lateMin: 30, overtimeMin: 90 });
    expect(r).toMatchObject({ base: 1_500_000, allowance: 900_000, overtime: 45_000, deduction: 165_000, net: 2_280_000 });
  });
  it('tanpa pengaturan tidak ada potongan sepihak', () => {
    expect(calculatePay({ hourlyRate: 15_000, ...none }, [], worked(60, { absent: 9, lateMin: 999 })).net).toBe(15_000);
  });
});

describe('asisten', () => {
  const q = (s: string) => parseQuestion(s, '2026-12-30');
  it.each([
    ['Berapa guru SD yang terlambat bulan ini?', { intent: 'LATE', level: 'SD', kind: 'TEACHER', month: 12 }],
    ['Siapa karyawan yang paling sering tidak hadir?', { intent: 'ABSENT', ranking: true }],
    ['Tampilkan rekap absensi guru TK bulan Desember.', { intent: 'RECAP', level: 'TK', month: 12, year: 2026 }],
    ['Berapa total gaji seluruh staff bulan ini?', { intent: 'PAYROLL', kind: 'STAFF' }],
    ['Siapa yang belum melakukan check-out hari ini?', { intent: 'NO_CHECKOUT', today: true }],
    ['siapa yang telat bulan lalu', { intent: 'LATE', month: 11 }],
    ['Berapa guru SMK yang sakit bulan ini', { intent: 'SICK', level: 'SMK' }],
    ['resep nasi goreng', { intent: 'UNKNOWN' }],
  ])('%s', (s, want) => expect(q(s)).toMatchObject(want));
  it('anomali: sering terlambat ditandai, yang normal tidak', () => {
    const r = (id: string, late: number): Recap => ({ employeeId: id, fullName: id, employeeNo: id, school: '', level: 'SD', position: '', kind: '', workdays: 10, present: 10, late, sick: 0, leave: 0, absent: 0, noCheckout: 0, workedMin: 0, overtimeMin: 0, lateMin: 0, attendancePct: 100, days: [{ date: D, status: 'PRESENT', checkIn: null, checkOut: null, workedMin: 0, lateMin: 0, overtimeMin: 0 }] });
    expect(detectAnomalies([r('a', 5), r('b', 1)], [], new Map()).map((x) => x.employeeId)).toEqual(['a']);
  });
});
