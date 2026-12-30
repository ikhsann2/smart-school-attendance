export interface PaySetting { baseSalary: number; attendanceAllowancePerDay: number; overtimePerHour: number; latePerMinute: number; absentPerDay: number; }
export interface PayComponent { name: string; kind: 'ALLOWANCE' | 'DEDUCTION'; amount: number; }
export interface PayInput { present: number; absent: number; lateMin: number; overtimeMin: number; }
export interface PayLine { label: string; amount: number; }

/** Gaji bersih = pokok + tunjangan + lembur disetujui - potongan. Semua tarif berasal dari pengaturan; bawaan nol. */
export function calculatePay(s: PaySetting, comps: PayComponent[], r: PayInput) {
  const allowances: PayLine[] = comps.filter((c) => c.kind === 'ALLOWANCE').map((c) => ({ label: c.name, amount: c.amount }));
  if (s.attendanceAllowancePerDay) allowances.push({ label: `Tunjangan kehadiran (${r.present} hari)`, amount: r.present * s.attendanceAllowancePerDay });
  const deductions: PayLine[] = comps.filter((c) => c.kind === 'DEDUCTION').map((c) => ({ label: c.name, amount: c.amount }));
  if (s.latePerMinute && r.lateMin) deductions.push({ label: `Keterlambatan (${r.lateMin} menit)`, amount: r.lateMin * s.latePerMinute });
  if (s.absentPerDay && r.absent) deductions.push({ label: `Tanpa keterangan (${r.absent} hari)`, amount: r.absent * s.absentPerDay });
  const sum = (l: PayLine[]) => l.reduce((a, x) => a + x.amount, 0);
  const overtime = Math.round((r.overtimeMin * s.overtimePerHour) / 60), allowance = sum(allowances), deduction = sum(deductions);
  return { base: s.baseSalary, allowance, overtime, deduction, net: s.baseSalary + allowance + overtime - deduction, allowances, deductions };
}
