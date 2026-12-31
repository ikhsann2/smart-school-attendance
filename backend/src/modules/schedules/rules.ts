import { AttType, WorkSchedule } from '@prisma/client';
import { addDays, atLocal, dbDate, weekday } from '../../common/time';

export type Sched = Pick<WorkSchedule, 'employeeId' | 'positionId' | 'levelId' | 'weekday' | 'date' | 'isHoliday' | 'startTime' | 'endTime' | 'lateToleranceMin'
  | 'openBeforeMin' | 'closeAfterStartMin' | 'checkOutUntilMin' | 'breakMin' | 'effectiveFrom' | 'effectiveTo' | 'createdAt' | 'name'>;

/** Prioritas: tanggal khusus lebih kuat dari mingguan; karyawan > jabatan > jenjang > sekolah; yang terbaru menang. */
export function resolveSchedule<T extends Sched>(all: T[], emp: { id: string; positionId: string; levelId: string }, date: string): T | null {
  const d = dbDate(date).getTime();
  const score = (s: T) => (s.date ? 10 : 0) + (s.employeeId ? 4 : (s.positionId ? 2 : 0) + (s.levelId ? 1 : 0));
  return all
    .filter((s) => (s.employeeId ? s.employeeId === emp.id : (!s.positionId || s.positionId === emp.positionId) && (!s.levelId || s.levelId === emp.levelId)))
    .filter((s) => (s.date ? s.date.getTime() === d : s.weekday === weekday(date)))
    .filter((s) => s.effectiveFrom.getTime() <= d && (!s.effectiveTo || s.effectiveTo.getTime() >= d))
    .sort((a, b) => score(b) - score(a) || b.createdAt.getTime() - a.createdAt.getTime())[0] ?? null;
}

export function bounds(s: Sched, date: string, tz: string) {
  const start = atLocal(date, s.startTime, tz);
  const end = atLocal(s.endTime <= s.startTime ? addDays(date, 1) : date, s.endTime, tz);
  return { start, end };
}
const MIN = 60_000;

/** null bila diizinkan, selain itu alasan penolakan. */
export function windowError(s: Sched, date: string, tz: string, type: AttType, now: Date): string | null {
  const { start, end } = bounds(s, date, tz);
  if (type === 'CHECK_IN') {
    if (now.getTime() < start.getTime() - s.openBeforeMin * MIN) return 'Absen masuk belum dibuka';
    if (now.getTime() > Math.min(start.getTime() + s.closeAfterStartMin * MIN, end.getTime())) return 'Batas waktu absen masuk sudah lewat';
  } else if (now.getTime() > end.getTime() + s.checkOutUntilMin * MIN) return 'Batas waktu absen pulang sudah lewat. Ajukan koreksi absensi';
  return null;
}

export interface Times { checkInAt: Date | null; checkOutAt: Date | null; scheduledStart: Date | null; scheduledEnd: Date | null; breakMin: number; toleranceMin: number; }
/**
 * Jam kerja dihitung hanya di dalam jadwal. Waktu di luar jadwal pulang dicatat terpisah (extraMin)
 * dan baru menjadi lembur bila disetujui.
 */
export function computeTimes(t: Times) {
  const floor = (ms: number) => Math.max(0, Math.floor(ms / MIN));
  const { checkInAt: i, checkOutAt: o, scheduledStart: s, scheduledEnd: e } = t;
  const late = i && s ? floor(i.getTime() - s.getTime()) : 0;
  const lateMin = late > t.toleranceMin ? late : 0;
  let workedMin = 0, extraMin = 0;
  if (i && o) {
    const from = s ? Math.max(i.getTime(), s.getTime()) : i.getTime();
    const to = e ? Math.min(o.getTime(), e.getTime()) : o.getTime();
    const span = floor(to - from);
    workedMin = Math.max(0, span - (span > t.breakMin ? t.breakMin : 0));
    if (e) extraMin = floor(o.getTime() - Math.max(e.getTime(), i.getTime()));
  }
  return { lateMin, workedMin, extraMin, status: lateMin > 0 ? ('LATE' as const) : ('PRESENT' as const) };
}
