import { BULAN } from '../../common/time';
import type { Recap } from '../reports/recap';

export type Intent = 'LATE' | 'ABSENT' | 'SICK' | 'LEAVE' | 'RECAP' | 'PAYROLL' | 'NO_CHECKOUT' | 'NOT_YET' | 'PRESENT_TODAY' | 'UNKNOWN';
export interface Parsed { intent: Intent; level?: string; kind?: 'TEACHER' | 'STAFF'; year: number; month: number; today: boolean; ranking: boolean; }

/** Mengubah kalimat bahasa Indonesia menjadi satu dari daftar kueri tetap. Tidak pernah menghasilkan SQL. */
export function parseQuestion(text: string, today: string): Parsed {
  const t = ` ${text.toLowerCase().replace(/[^a-z0-9 -]/g, ' ').replace(/\s+/g, ' ')} `, has = (r: RegExp) => r.test(t);
  let [year, month] = today.split('-').map(Number);
  const named = BULAN.findIndex((b) => has(new RegExp(`\\b${b.toLowerCase()}\\b`)));
  const y = t.match(/\b(20\d{2})\b/);
  if (named >= 0) {
    if (y) year = Number(y[1]);
    else if (named + 1 > month) year--;
    month = named + 1;
  } else if (has(/bulan (lalu|kemarin)/)) { month--; if (!month) { month = 12; year--; } }
  const intent: Intent =
    has(/gaji|payroll|penggajian/) ? 'PAYROLL'
    : has(/belum.*(check-? ?out|pulang)/) ? 'NO_CHECKOUT'
    : has(/belum.*(absen|check-? ?in|masuk|hadir)/) ? 'NOT_YET'
    : has(/terlambat|telat/) ? 'LATE'
    : has(/tidak hadir|tanpa keterangan|alpa|alpha|bolos|mangkir/) ? 'ABSENT'
    : has(/sakit/) ? 'SICK' : has(/izin|ijin|cuti/) ? 'LEAVE'
    : has(/rekap|laporan|ringkas/) ? 'RECAP'
    : has(/hadir/) ? (has(/hari ini/) ? 'PRESENT_TODAY' : 'RECAP') : 'UNKNOWN';
  return {
    intent, year, month, today: has(/hari ini|sekarang/), ranking: has(/paling|tersering|terbanyak|tertinggi/),
    level: t.match(/\b(tk|sd|smp|sma|smk)\b/)?.[1].toUpperCase(), kind: has(/\bguru\b|wali kelas/) ? 'TEACHER' : has(/\bstaf+\b/) ? 'STAFF' : undefined,
  };
}

export interface Anomaly { employeeId: string; fullName: string; employeeNo: string; level: 'SEDANG' | 'TINGGI'; reasons: string[]; }
const median = (x: number[]) => { const s = [...x].sort((a, b) => a - b), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const mins = (h: string) => Number(h.slice(0, 2)) * 60 + Number(h.slice(3));

/** Statistik robust (median dan MAD) terhadap riwayat karyawan itu sendiri. Hasilnya indikator, bukan vonis. */
export function detectAnomalies(cur: Recap[], prev: Recap[], failed: Map<string, number>): Anomaly[] {
  return cur.flatMap((r) => {
    const reasons: string[] = [], old = prev.find((p) => p.employeeId === r.employeeId);
    const rate = (x: Recap) => (x.present ? x.late / x.present : 0);
    if (r.late >= 3 && rate(r) >= 0.3) reasons.push(`Terlambat ${r.late} dari ${r.present} kehadiran bulan ini`);
    if (old && old.workdays >= 8 && r.workdays >= 5 && old.attendancePct != null && r.attendancePct != null && old.attendancePct - r.attendancePct >= 20) reasons.push(`Kehadiran turun dari ${old.attendancePct}% ke ${r.attendancePct}%`);
    const outs = [...(old?.days ?? []), ...r.days].filter((d) => d.checkOut).map((d) => ({ date: d.date, m: mins(d.checkOut!) }));
    if (outs.length >= 8) {
      const med = median(outs.map((o) => o.m)), mad = Math.max(5, median(outs.map((o) => Math.abs(o.m - med))));
      const odd = outs.filter((o) => o.date >= r.days[0].date && Math.abs(o.m - med) > Math.max(60, (3.5 * mad) / 0.6745));
      if (odd.length) reasons.push(`Jam pulang di luar kebiasaan pada ${odd.map((o) => o.date).join(', ')}`);
    }
    const f = failed.get(r.employeeId) ?? 0;
    if (f >= 5) reasons.push(`${f} percobaan absensi gagal bulan ini`);
    return reasons.length ? [{ employeeId: r.employeeId, fullName: r.fullName, employeeNo: r.employeeNo, level: reasons.length > 1 ? 'TINGGI' as const : 'SEDANG' as const, reasons }] : [];
  });
}
