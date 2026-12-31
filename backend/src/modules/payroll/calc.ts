export interface PaySetting { hourlyRate: number; attendanceAllowancePerDay: number; overtimePerHour: number; latePerMinute: number; absentPerDay: number; }
export interface PayComponent { name: string; kind: 'ALLOWANCE' | 'DEDUCTION'; amount: number; }
export interface PayInput { workedMin: number; present: number; absent: number; lateMin: number; overtimeMin: number; }
export interface PayLine { label: string; amount: number; }

/**
 * Gaji = total jam kerja sebulan x gaji per jam, dihitung sampai menit (1 jam 30 menit = 1,5 jam).
 * Lembur yang disetujui memakai tarif yang sama, kecuali tarif lembur diisi. Tunjangan dan potongan bawaannya nol.
 */
export function calculatePay(s: PaySetting, comps: PayComponent[], r: PayInput) {
  const allowances: PayLine[] = comps.filter((c) => c.kind === 'ALLOWANCE').map((c) => ({ label: c.name, amount: c.amount }));
  if (s.attendanceAllowancePerDay) allowances.push({ label: `Tunjangan kehadiran (${r.present} hari)`, amount: r.present * s.attendanceAllowancePerDay });
  const deductions: PayLine[] = comps.filter((c) => c.kind === 'DEDUCTION').map((c) => ({ label: c.name, amount: c.amount }));
  if (s.latePerMinute && r.lateMin) deductions.push({ label: `Keterlambatan (${r.lateMin} menit)`, amount: r.lateMin * s.latePerMinute });
  if (s.absentPerDay && r.absent) deductions.push({ label: `Tanpa keterangan (${r.absent} hari)`, amount: r.absent * s.absentPerDay });
  const sum = (l: PayLine[]) => l.reduce((a, x) => a + x.amount, 0), pay = (min: number, rate: number) => Math.round((min * rate) / 60);
  const base = pay(r.workedMin, s.hourlyRate), overtime = pay(r.overtimeMin, s.overtimePerHour || s.hourlyRate), allowance = sum(allowances), deduction = sum(deductions);
  return { base, allowance, overtime, deduction, net: base + allowance + overtime - deduction, allowances, deductions };
}
