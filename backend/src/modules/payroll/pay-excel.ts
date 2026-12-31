import ExcelJS from 'exceljs';
import { BULAN, dbDate, HARI } from '../../common/time';
import { safe } from '../reports/files';
import type { DayRow } from '../reports/recap';
import type { PayRow } from './pay-report';

const JAM = '[h]" jam "mm" mnt";;"-"', RP = '"Rp "#,##0;-"Rp "#,##0', RP_DAY = '"Rp "#,##0;-"Rp "#,##0;"-"', BLUE = 'FF1769AA', INPUT = 'FFFFF3C4';
const STATUS: Record<DayRow['status'], string> = { PRESENT: 'Hadir', LATE: 'Terlambat', SICK: 'Sakit', LEAVE: 'Izin', ABSENT: 'Tanpa keterangan', OFF: 'Libur', PENDING: 'Belum' };
export const longDate = (d: string) => `${Number(d.slice(8))} ${BULAN[Number(d.slice(5, 7)) - 1]} ${d.slice(0, 4)}`;
export const period = (from: string, to: string) => (from === to ? longDate(from) : `${longDate(from)} s.d. ${longDate(to)}`);
/** Excel menyimpan lama waktu sebagai pecahan hari. */
const dur = (min: number) => min / 1440;
/** Jam x tarif. Menit dibulatkan dulu supaya hasil Excel sama persis dengan hitungan server. */
const payOf = (time: string, rate: string) => `ROUND(ROUND(${time}*1440,0)*${rate}/60,0)`;
const f = (formula: string, result: number) => ({ formula, result }) as ExcelJS.CellFormulaValue;
const fill = (argb: string): ExcelJS.Fill => ({ type: 'pattern', pattern: 'solid', fgColor: { argb } });
function header(r: ExcelJS.Row, numbers: number[]) {
  r.font = { name: 'Calibri', size: 11,  bold: true, color: { argb: 'FFFFFFFF' } };
  r.alignment = { vertical: 'middle', wrapText: true };
  r.eachCell((c, k) => { c.fill = fill(BLUE); if (numbers.includes(k)) c.alignment = { vertical: 'middle', wrapText: true, horizontal: 'right' }; });
}

/** Satu lembar untuk satu karyawan: ringkasan, hitungan gaji, lalu rincian harian. Angka dihubungkan dengan rumus. */
function personSheet(wb: ExcelJS.Workbook, name: string, school: string, r: PayRow, from: string, to: string) {
  const ws = wb.addWorksheet(name, { pageSetup: { paperSize: 9, orientation: 'portrait', fitToPage: true, fitToWidth: 1, fitToHeight: 0 } });
  [13, 11, 22, 9, 9, 16, 16, 12, 17].forEach((w, i) => { ws.getColumn(i + 1).width = w; });
  ws.getCell('A1').value = 'Rekap Kehadiran dan Gaji';
  ws.getCell('A1').font = { name: 'Calibri', bold: true, size: 15, color: { argb: BLUE } };
  ws.getCell('A2').value = safe(school);
  const left: [string, string][] = [['Nama', r.fullName], ['ID', r.employeeNo], ['Jenjang', r.level], ['Jabatan', r.position], ['Periode', period(from, to)]];
  const right: [string, number][] = [['Hari kerja', r.workdays], ['Hadir', r.present], ['Terlambat', r.late], ['Sakit', r.sick], ['Izin', r.leave], ['Tanpa keterangan', r.absent]];
  left.forEach(([a, b], i) => { ws.getCell(4 + i, 1).value = a; ws.getCell(4 + i, 2).value = safe(b); ws.getCell(4 + i, 2).font = { name: 'Calibri', size: 11,  bold: true }; });
  right.forEach(([a, b], i) => { ws.getCell(4 + i, 7).value = a; ws.getCell(4 + i, 9).value = b; ws.getCell(4 + i, 9).font = { name: 'Calibri', size: 11,  bold: true }; });

  const months = r.months.length > 1 ? r.months : [];
  const lines: { label: string; time?: boolean; value: (at: number) => ExcelJS.CellValue; key?: string }[] = [];
  const row: Record<string, number> = {};
  const extra = [...r.allowances.map((x) => ({ label: x.label, n: x.amount })), ...r.deductions.map((x) => ({ label: `Potongan: ${x.label}`, n: -x.amount }))];
  const count = (r.overtimeMin ? 5 : 2) + (extra.length ? 1 : 0) + extra.length + 1;
  const first = 13 + count + 1 + (months.length ? months.length + 3 : 0) + 1, last = first + r.days!.length - 1, total = last + 1;
  if (r.overtimeMin) {
    lines.push({ key: 'work', label: 'Jam kerja', time: true, value: () => f(`F${total}`, dur(r.workedMin)) }, { key: 'over', label: 'Lembur disetujui', time: true, value: () => f(`G${total}`, dur(r.overtimeMin)) });
    lines.push({ key: 'all', label: 'Total jam kerja', time: true, value: () => f(`I${row.work}+I${row.over}`, dur(r.workedMin + r.overtimeMin)) });
  } else lines.push({ key: 'work', label: 'Total jam kerja', time: true, value: () => f(`F${total}`, dur(r.workedMin)) });
  lines.push({ key: 'rate', label: 'Gaji per jam', value: () => r.hourlyRate });
  if (r.overtimeMin) lines.push({ key: 'overRate', label: 'Lembur per jam', value: () => (r.overtimeRate === r.hourlyRate ? f(`I${row.rate}`, r.hourlyRate) : r.overtimeRate) });
  if (extra.length) lines.push({ key: 'base', label: 'Total jam kerja x gaji per jam', value: () => f(basePay(), r.base + r.overtime) });
  for (const x of extra) lines.push({ label: x.label, value: () => x.n });
  const basePay = () => payOf(`I${row.work}`, `I${row.rate}`) + (r.overtimeMin ? `+${payOf(`I${row.over}`, `I${row.overRate}`)}` : '');
  lines.push({ key: 'net', label: 'TOTAL GAJI', value: (at) => f(extra.length ? `SUM(I${row.base}:I${at - 1})` : basePay(), r.net) });
  ws.getCell('A12').value = 'Perhitungan gaji';
  ws.getCell('A12').font = { name: 'Calibri', bold: true, size: 12, color: { argb: BLUE } };
  lines.forEach((l, i) => { if (l.key) row[l.key] = 13 + i; });
  lines.forEach((l, i) => {
    const at = 13 + i, c = ws.getCell(at, 9);
    ws.getCell(at, 1).value = safe(l.label);
    c.value = l.value(at);
    c.numFmt = l.time ? JAM : RP;
    if (l.key === 'rate') c.fill = fill(INPUT);
    if (l.key === 'net') for (let k = 1; k <= 9; k++) Object.assign(ws.getCell(at, k), { font: { name: 'Calibri', bold: true, size: 13 }, border: { top: { style: 'medium', color: { argb: BLUE } } } });
  });

  if (months.length) {
    const at = 13 + count + 1;
    ws.getRow(at).values = ['Bulan', '', 'Hadir', '', '', 'Jam kerja', 'Lembur', '', 'Gaji jam kerja'];
    header(ws.getRow(at), [3, 6, 7, 9]);
    months.forEach((m, i) => {
      const n = at + 1 + i;
      ws.getRow(n).values = [`${BULAN[Number(m.month.slice(5)) - 1]} ${m.month.slice(0, 4)}`, '', m.present, '', '', dur(m.workedMin), dur(m.overtimeMin), '', f(payOf(`F${n}`, `$I$${row.rate}`) + (r.overtimeMin ? `+${payOf(`G${n}`, `$I$${row.overRate}`)}` : ''), m.pay)];
      for (const k of [6, 7]) ws.getCell(n, k).numFmt = JAM;
      ws.getCell(n, 9).numFmt = RP;
    });
  }

  ws.getRow(first - 1).values = ['Tanggal', 'Hari', 'Status', 'Masuk', 'Pulang', 'Jam kerja', 'Lembur', 'Terlambat (mnt)', 'Gaji hari itu'];
  header(ws.getRow(first - 1), [6, 7, 8, 9]);
  r.days!.forEach((d, i) => {
    const n = first + i, date = dbDate(d.date), forgot = d.checkIn && !d.checkOut && r.today > d.date;
    ws.getRow(n).values = [date, HARI[date.getUTCDay()], forgot ? 'Belum absen pulang' : STATUS[d.status], d.checkIn, d.checkOut, dur(d.workedMin), dur(d.overtimeMin), d.lateMin,
      f(payOf(`F${n}`, `$I$${row.rate}`) + (r.overtimeMin ? `+${payOf(`G${n}`, `$I$${row.overRate}`)}` : ''), Math.round((d.workedMin * r.hourlyRate) / 60) + Math.round((d.overtimeMin * r.overtimeRate) / 60))];
    ws.getCell(n, 1).numFmt = 'dd/mm/yyyy';
    ws.getCell(n, 1).alignment = { horizontal: 'left' };
    for (const k of [6, 7]) ws.getCell(n, k).numFmt = JAM;
    ws.getCell(n, 9).numFmt = RP_DAY;
    if (d.status === 'OFF') ws.getRow(n).font = { name: 'Calibri', size: 11,  color: { argb: 'FF98A2B3' } };
    if (forgot || d.status === 'ABSENT') ws.getCell(n, 3).font = { name: 'Calibri', size: 11,  bold: true, color: { argb: 'FFB4232A' } };
  });
  const sum = (c: string, v: number) => f(`SUM(${c}${first}:${c}${last})`, v);
  ws.getRow(total).values = ['TOTAL', '', `${r.present} hari hadir`, '', '', sum('F', dur(r.workedMin)), sum('G', dur(r.overtimeMin)), sum('H', r.lateMin)];
  ws.getRow(total).font = { name: 'Calibri', size: 11,  bold: true };
  for (const k of [6, 7]) ws.getCell(total, k).numFmt = JAM;
  for (let k = 1; k <= 9; k++) ws.getCell(total, k).border = { top: { style: 'medium', color: { argb: BLUE } } };
  if (r.noCheckout) ws.getCell(total + 2, 1).value = `${r.noCheckout} hari belum absen pulang, jadi jam kerjanya belum terhitung. Perbaiki lewat Koreksi absensi, lalu unduh lagi.`;
}

function listSheet(wb: ExcelJS.Workbook, school: string, rows: PayRow[], from: string, to: string) {
  const ws = wb.addWorksheet('Semua karyawan', { views: [{ state: 'frozen', ySplit: 4, xSplit: 2 }], pageSetup: { paperSize: 9, orientation: 'landscape', fitToPage: true, fitToWidth: 1, fitToHeight: 0 } });
  [12, 28, 9, 18, 8, 8, 10, 8, 8, 9, 16, 16, 14, 16, 14, 14, 14, 17].forEach((w, i) => { ws.getColumn(i + 1).width = w; });
  ws.getCell('A1').value = 'Rekap Kehadiran dan Gaji';
  ws.getCell('A1').font = { name: 'Calibri', bold: true, size: 15, color: { argb: BLUE } };
  ws.getCell('A2').value = safe(`${school}, ${period(from, to)}`);
  ws.getRow(4).values = ['ID', 'Nama', 'Jenjang', 'Jabatan', 'Hari kerja', 'Hadir', 'Terlambat', 'Sakit', 'Izin', 'Tanpa ket.', 'Jam kerja', 'Lembur', 'Gaji per jam', 'Gaji jam kerja', 'Gaji lembur', 'Tunjangan', 'Potongan', 'TOTAL GAJI'];
  header(ws.getRow(4), [5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18]);
  rows.forEach((r, i) => {
    const n = 5 + i;
    ws.getRow(n).values = [safe(r.employeeNo), safe(r.fullName), r.level, safe(r.position), r.workdays, r.present, r.late, r.sick, r.leave, r.absent, dur(r.workedMin), dur(r.overtimeMin), r.hourlyRate, f(payOf(`K${n}`, `M${n}`), r.base), r.overtime, r.allowance, r.deduction, f(`N${n}+O${n}+P${n}-Q${n}`, r.net)];
    ws.getCell(n, 13).fill = fill(INPUT);
    ws.getCell(n, 18).font = { name: 'Calibri', size: 11,  bold: true };
  });
  const n = 5 + rows.length, add = (k: 'workedMin' | 'overtimeMin' | 'base' | 'overtime' | 'allowance' | 'deduction' | 'net') => rows.reduce((a, r) => a + r[k], 0), sum = (c: string, v: number) => f(`SUM(${c}5:${c}${n - 1})`, v);
  ws.getRow(n).values = ['', 'TOTAL', '', '', '', '', '', '', '', '', sum('K', dur(add('workedMin'))), sum('L', dur(add('overtimeMin'))), '', sum('N', add('base')), sum('O', add('overtime')), sum('P', add('allowance')), sum('Q', add('deduction')), sum('R', add('net'))];
  ws.getRow(n).font = { name: 'Calibri', size: 11,  bold: true };
  for (let i = 5; i <= n; i++) {
    for (const k of [11, 12]) ws.getCell(i, k).numFmt = JAM;
    for (const k of [13, 14, 15, 16, 17, 18]) ws.getCell(i, k).numFmt = RP;
  }
  ws.autoFilter = { from: { row: 4, column: 1 }, to: { row: n - 1, column: 18 } };
}

export async function payExcel(school: string, rows: PayRow[], from: string, to: string): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  wb.calcProperties.fullCalcOnLoad = true;
  if (rows.length !== 1) listSheet(wb, school, rows, from, to);
  // Rincian tiap karyawan ikut di lembar masing-masing selama berkasnya masih ringan.
  if (rows.length && rows.length * rows[0].days!.length <= 8000) for (const r of rows) personSheet(wb, r.employeeNo.replace(/[\\/?*[\]:']/g, '-').slice(0, 31), school, r, from, to);
  return Buffer.from(await wb.xlsx.writeBuffer());
}
