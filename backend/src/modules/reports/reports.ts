import { Controller, ForbiddenException, Get, Param, ParseUUIDPipe, Query, Res, StreamableFile } from '@nestjs/common';
import { PositionKind } from '@prisma/client';
import { Type } from 'class-transformer';
import { IsEnum, IsIn, IsInt, IsOptional, IsString, IsUUID, Max, MaxLength, Min } from 'class-validator';
import type { Response } from 'express';
import { assertSchool, AuthUser, Me, Perm, scopeSchool } from '../../common/auth';
import { MonthQuery, SchoolQuery } from '../../common/dto';
import { byLevel } from '../../common/levels';
import { PrismaService } from '../../common/prisma.service';
import { BULAN, dbDate, isoDate, localDate, localTime } from '../../common/time';
import { searchWhere } from '../employees/employees';
import { hours, toExcel, toPdf } from './files';
import { RecapService } from './recap';

const MIME = { pdf: 'application/pdf', xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' };
export function sendFile(res: Response, data: Buffer, name: string, format: keyof typeof MIME) {
  res.set({ 'Content-Type': MIME[format], 'Content-Disposition': `attachment; filename="${name}.${format}"`, 'Cache-Control': 'no-store' });
  return new StreamableFile(data);
}
class RecapQuery extends MonthQuery {
  @IsOptional() @IsString() @MaxLength(80) q?: string;
  @IsOptional() @IsEnum(PositionKind) kind?: PositionKind;
}
class ExportQuery extends RecapQuery { @IsIn(['pdf', 'xlsx']) format: 'pdf' | 'xlsx'; }
class OneQuery {
  @Type(() => Number) @IsInt() @Min(2020) @Max(2100) year: number;
  @Type(() => Number) @IsInt() @Min(1) @Max(12) month: number;
}
class OneExport extends OneQuery { @IsIn(['pdf', 'xlsx']) format: 'pdf' | 'xlsx'; }
const HEAD = ['ID', 'Nama', 'Jenjang', 'Jabatan', 'Hari kerja', 'Hadir', 'Terlambat', 'Sakit', 'Izin', 'Tanpa ket.', 'Jam kerja', 'Lembur', 'Telat (mnt)', '%'];

@Controller()
export class ReportsController {
  constructor(private recap: RecapService, private db: PrismaService) {}

  /** Status seluruh karyawan hari ini: dasar dashboard dan panel monitoring. */
  @Get('monitoring/today') @Perm('attendance.view') async today(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    const schoolId = scopeSchool(me, q.schoolId), now = new Date();
    const schools = await this.db.school.findMany({ where: { id: schoolId, deletedAt: null } });
    const items: { status: string; checkIn: string | null; checkOut: string | null; [k: string]: unknown }[] = [];
    for (const s of schools) {
      const date = localDate(now, s.timezone), [y, m] = date.split('-').map(Number);
      const [recs, rows] = await Promise.all([
        this.db.attendanceRecord.findMany({ where: { schoolId: s.id, date: dbDate(date) } }), this.recap.month({ schoolId: s.id, active: true }, y, m, now),
      ]);
      for (const r of rows) {
        const d = r.days.find((x) => x.date === date)!, a = recs.find((x) => x.employeeId === r.employeeId);
        items.push({
          employeeId: r.employeeId, fullName: r.fullName, employeeNo: r.employeeNo, schoolId: s.id, level: r.level, position: r.position, kind: r.kind,
          status: d.status, checkIn: localTime(a?.checkInAt, s.timezone), checkOut: localTime(a?.checkOutAt, s.timezone), method: a?.methodIn ?? null, distanceM: a?.distanceInM ?? null, review: a?.review ?? 'NONE',
        });
      }
    }
    const n = (st: string) => items.filter((i) => i.status === st).length, due = items.filter((i) => i.status !== 'OFF').length, present = n('PRESENT') + n('LATE');
    return {
      summary: { total: items.length, present, late: n('LATE'), leave: n('LEAVE'), sick: n('SICK'), notYet: n('PENDING'), off: n('OFF'), working: items.filter((i) => i.checkIn && !i.checkOut).length, pct: due ? Math.round((present / due) * 1000) / 10 : null },
      items,
    };
  }

  /** Grafik 14 hari dan perbandingan per jenjang, dihitung dari catatan absensi nyata. */
  @Get('monitoring/trend') @Perm('attendance.view') async trend(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    const from = new Date(Date.now() - 13 * 86400_000);
    from.setUTCHours(0, 0, 0, 0);
    const recs = await this.db.attendanceRecord.findMany({
      where: { schoolId: scopeSchool(me, q.schoolId), date: { gte: from }, review: { not: 'REJECTED' } }, select: { date: true, status: true, employee: { select: { level: { select: { code: true } } } } },
    });
    const daily = Array.from({ length: 14 }, (_, i) => {
      const date = isoDate(new Date(from.getTime() + i * 86400_000)), d = recs.filter((r) => isoDate(r.date) === date);
      return { date, onTime: d.filter((r) => r.status === 'PRESENT').length, late: d.filter((r) => r.status === 'LATE').length };
    });
    const levels = [...new Set(recs.map((r) => r.employee.level.code))].sort(byLevel).map((code) => ({ level: code, present: recs.filter((r) => r.employee.level.code === code).length }));
    return { daily, levels };
  }

  private rows(me: AuthUser, q: RecapQuery) {
    return this.recap.month({ schoolId: scopeSchool(me, q.schoolId), ...searchWhere(q.q), position: q.kind ? { kind: q.kind } : undefined }, q.year, q.month);
  }
  @Get('reports/recap') @Perm('report.view') async list(@Me() me: AuthUser, @Query() q: RecapQuery) {
    return (await this.rows(me, q)).map(({ days: _d, ...r }) => r);
  }
  @Get('reports/recap/export') @Perm('report.view') async export(@Me() me: AuthUser, @Query() q: ExportQuery, @Res({ passthrough: true }) res: Response) {
    const rows = await this.rows(me, q);
    const t = {
      title: 'Rekap Absensi Karyawan', subtitle: `${BULAN[q.month - 1]} ${q.year}`, head: HEAD, widths: [1.3, 2.6, 0.9, 1.8, 0.9, 0.8, 1.1, 0.8, 0.7, 1, 1.2, 1, 1, 0.8],
      rows: rows.map((r) => [r.employeeNo, r.fullName, r.level, r.position, r.workdays, r.present, r.late, r.sick, r.leave, r.absent, hours(r.workedMin), hours(r.overtimeMin), r.lateMin, r.attendancePct]),
    };
    return sendFile(res, q.format === 'pdf' ? await toPdf(t) : await toExcel(t), `rekap-${q.year}-${q.month}`, q.format);
  }
  private async allowed(me: AuthUser, id: string) {
    const e = await this.db.employee.findUniqueOrThrow({ where: { id } });
    if (me.employeeId === id) return;
    if (!me.permissions.includes('report.view')) throw new ForbiddenException('Anda tidak memiliki hak akses');
    assertSchool(me, e.schoolId);
  }
  @Get('reports/employees/:id') async one(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Query() q: OneQuery) {
    await this.allowed(me, id);
    const prev = q.month === 1 ? { y: q.year - 1, m: 12 } : { y: q.year, m: q.month - 1 };
    const [cur, before] = await Promise.all([this.recap.one(id, q.year, q.month), this.recap.one(id, prev.y, prev.m)]);
    const { days: _d, ...previous } = before;
    return { ...cur, previous };
  }
  @Get('reports/employees/:id/export') async oneExport(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Query() q: OneExport, @Res({ passthrough: true }) res: Response) {
    await this.allowed(me, id);
    const r = await this.recap.one(id, q.year, q.month);
    const L = { PRESENT: 'Hadir', LATE: 'Terlambat', SICK: 'Sakit', LEAVE: 'Izin', ABSENT: 'Tanpa keterangan', OFF: 'Libur', PENDING: 'Belum' };
    const t = {
      title: `Absensi ${r.fullName}`,
      subtitle: `${r.employeeNo} | ${r.school} (${r.level}) | ${r.position} | ${BULAN[q.month - 1]} ${q.year} | Hadir ${r.present} dari ${r.workdays} hari, terlambat ${r.late}, sakit ${r.sick}, izin ${r.leave}, tanpa keterangan ${r.absent}`,
      head: ['Tanggal', 'Status', 'Masuk', 'Pulang', 'Jam kerja', 'Terlambat (mnt)', 'Lembur disetujui'],
      rows: r.days.map((d) => [d.date, L[d.status], d.checkIn, d.checkOut, hours(d.workedMin), d.lateMin, hours(d.overtimeMin)]),
    };
    return sendFile(res, q.format === 'pdf' ? await toPdf(t, false) : await toExcel(t), `absensi-${r.employeeNo}-${q.year}-${q.month}`, q.format);
  }
}
