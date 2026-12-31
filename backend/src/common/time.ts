/** Indonesia tidak memakai DST, jadi offset tetap per zona aman dipakai. */
const OFFSET: Record<string, number> = { 'Asia/Jakarta': 7, 'Asia/Makassar': 8, 'Asia/Jayapura': 9 };
export const TIMEZONES = Object.keys(OFFSET);
const off = (tz: string) => (OFFSET[tz] ?? 7) * 3600_000;
export const DAY = 86400_000;

/** Tanggal lokal "YYYY-MM-DD" di zona sekolah. */
export const localDate = (at: Date, tz: string) => new Date(at.getTime() + off(tz)).toISOString().slice(0, 10);
export const localTime = (at: Date | null | undefined, tz: string) => (at ? new Date(at.getTime() + off(tz)).toISOString().slice(11, 16) : null);
/** Jam lokal pada tanggal tertentu menjadi waktu absolut. */
export const atLocal = (date: string, hhmm: string, tz: string) => new Date(Date.parse(`${date}T${hhmm}:00.000Z`) - off(tz));
/** Kolom DATE disimpan sebagai tengah malam UTC. */
export const dbDate = (d: string) => new Date(`${d}T00:00:00.000Z`);
export const isoDate = (d: Date) => d.toISOString().slice(0, 10);
export const addDays = (d: string, n: number) => isoDate(new Date(dbDate(d).getTime() + n * DAY));
export const weekday = (d: string) => dbDate(d).getUTCDay();
export function monthDays(year: number, month: number): string[] {
  const n = new Date(Date.UTC(year, month, 0)).getUTCDate();
  return Array.from({ length: n }, (_, i) => `${year}-${String(month).padStart(2, '0')}-${String(i + 1).padStart(2, '0')}`);
}
/** Semua tanggal dari awal sampai akhir, termasuk keduanya. */
export function rangeDays(from: string, to: string): string[] {
  const n = Math.round((dbDate(to).getTime() - dbDate(from).getTime()) / DAY) + 1;
  return Array.from({ length: Math.max(0, n) }, (_, i) => addDays(from, i));
}
export const HARI = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
export const BULAN = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

export function haversineM(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const r = Math.PI / 180;
  const a = Math.sin(((lat2 - lat1) * r) / 2) ** 2 + Math.cos(lat1 * r) * Math.cos(lat2 * r) * Math.sin(((lon2 - lon1) * r) / 2) ** 2;
  return 2 * 6371008.8 * Math.asin(Math.sqrt(a));
}
