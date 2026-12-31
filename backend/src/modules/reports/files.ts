import ExcelJS from 'exceljs';
import PDFDocument from 'pdfkit';

export type Cell = string | number | null;
export interface Table { title: string; subtitle?: string; head: string[]; rows: Cell[][]; widths?: number[]; }
export const rupiah = (n: number) => `${n < 0 ? '-' : ''}Rp ${Math.abs(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.')}`;
export const hours = (min: number) => `${Math.floor(min / 60)}j ${min % 60}m`;

/** Mencegah formula injection bila sel dibuka di Excel. */
export const safe = (c: Cell) => (typeof c === 'string' && /^[=+\-@\t\r]/.test(c) ? `'${c}` : c);

export async function toExcel(t: Table): Promise<Buffer> {
  const wb = new ExcelJS.Workbook(), ws = wb.addWorksheet('Laporan', { views: [{ state: 'frozen', ySplit: 3 }] });
  ws.addRow([t.title]).font = { bold: true, size: 14 };
  ws.addRow([t.subtitle ?? '']);
  const h = ws.addRow(t.head);
  h.font = { bold: true, color: { argb: 'FFFFFFFF' } };
  h.eachCell((c) => { c.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FF1769AA' } }; });
  t.rows.forEach((r) => ws.addRow(r.map(safe)));
  t.head.forEach((x, i) => { ws.getColumn(i + 1).width = Math.min(40, Math.max(x.length, ...t.rows.map((r) => String(r[i] ?? '').length)) + 3); });
  return Buffer.from(await wb.xlsx.writeBuffer());
}

function pdf(landscape: boolean, draw: (d: PDFKit.PDFDocument) => void): Promise<Buffer> {
  return new Promise((ok, fail) => {
    const d = new PDFDocument({ size: 'A4', layout: landscape ? 'landscape' : 'portrait', margin: 36 }), parts: Buffer[] = [];
    d.on('data', (c) => parts.push(c)).on('end', () => ok(Buffer.concat(parts))).on('error', fail);
    draw(d);
    d.end();
  });
}
const heading = (d: PDFKit.PDFDocument, title: string, sub?: string) => {
  d.font('Helvetica-Bold').fontSize(15).fillColor('#1769AA').text(title);
  if (sub) d.font('Helvetica').fontSize(9.5).fillColor('#667085').text(sub);
  d.moveDown(0.8);
};

export function toPdf(t: Table, landscape = true): Promise<Buffer> {
  return pdf(landscape, (d) => {
    heading(d, t.title, t.subtitle);
    const full = d.page.width - 72, w = t.widths ?? t.head.map(() => 1), sum = w.reduce((a, b) => a + b, 0), col = w.map((x) => (x / sum) * full);
    const line = (cells: Cell[], head: boolean) => {
      d.font(head ? 'Helvetica-Bold' : 'Helvetica').fontSize(8);
      const h = Math.max(...cells.map((c, i) => d.heightOfString(String(c ?? '-'), { width: col[i] - 6 }))) + 7;
      if (d.y + h > d.page.height - 40) { d.addPage(); line(t.head, true); d.font(head ? 'Helvetica-Bold' : 'Helvetica').fontSize(8); }
      const y = d.y;
      let x = 36;
      if (head) d.rect(36, y, full, h).fill('#1769AA');
      cells.forEach((c, i) => { d.fillColor(head ? '#FFFFFF' : '#1D2939').text(String(c ?? '-'), x + 3, y + 4, { width: col[i] - 6 }); x += col[i]; });
      d.moveTo(36, y + h).lineTo(36 + full, y + h).lineWidth(0.4).stroke('#D0D5DD');
      d.x = 36; d.y = y + h;
    };
    line(t.head, true);
    t.rows.forEach((r) => line(r, false));
  });
}

export function toSlip(title: string, sub: string, groups: { title: string; rows: [string, string][] }[], total: [string, string]): Promise<Buffer> {
  return pdf(false, (d) => {
    heading(d, title, sub);
    const right = d.page.width - 36;
    const row = (a: string, b: string, bold = false) => {
      const y = d.y;
      d.font(bold ? 'Helvetica-Bold' : 'Helvetica').fontSize(bold ? 12 : 10).fillColor('#1D2939').text(a, 36, y, { width: 330 });
      const after = d.y;
      d.text(b, 370, y, { width: right - 370, align: 'right' });
      d.x = 36; d.y = after + 4;
    };
    for (const g of groups) {
      d.font('Helvetica-Bold').fontSize(11).fillColor('#1769AA').text(g.title, 36).moveDown(0.3);
      g.rows.forEach(([a, b]) => row(a, b));
      d.moveDown(0.6);
    }
    d.moveTo(36, d.y).lineTo(right, d.y).stroke('#1769AA').moveDown(0.5);
    row(total[0], total[1], true);
  });
}
