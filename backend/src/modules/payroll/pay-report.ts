import { BadRequestException, Controller, Get, NotFoundException, Query, Res } from '@nestjs/common';
import { Type } from 'class-transformer';
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator';
import type { Response } from 'express';
import { AuthUser, Me, Perm, scopeSchool } from '../../common/auth';
import { SchoolQuery, YMD } from '../../common/dto';
import { LEVELS } from '../../common/levels';
import { PrismaService } from '../../common/prisma.service';
import { addDays, dbDate, isoDate, localDate, rangeDays } from '../../common/time';
import { AuditService } from '../audit/audit';
import { Recap, RecapService } from '../reports/recap';
import { sendFile } from '../reports/reports';
import { calculatePay, PayLine } from './calc';
import { payExcel } from './pay-excel';
import { effective } from './payroll';

const MAX_DAYS = 366;
class PayQuery extends SchoolQuery {
  @Matches(YMD) from: string;
  @Matches(YMD) to: string;
  /** Nama atau ID, cukup sebagian. */
  @IsOptional() @IsString() @MaxLength(80) q?: string;
  @IsOptional() @IsIn(LEVELS.map(([code]) => code)) level?: string;
  @IsOptional() @IsUUID() employeeId?: string;
  /** Tarif coba-coba untuk hitungan ini saja; tarif tersimpan tidak berubah. */
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(10_000_000) rate?: number;
}
export interface MonthPart { month: string; present: number; workedMin: number; overtimeMin: number; pay: number; }
export interface PayRow extends Omit<Recap, 'days'> {
  days?: Recap['days']; months: MonthPart[]; today: string; hourlyRate: number; overtimeRate: number;
  base: number; overtime: number; allowance: number; deduction: number; net: number; allowances: PayLine[]; deductions: PayLine[];
}

/** Banyaknya bulan utuh bila rentangnya tepat dari awal sampai akhir bulan; selain itu nol. */
export function wholeMonths(from: string, to: string) {
  if (!from.endsWith('-01') || !addDays(to, 1).endsWith('-01')) return 0;
  const [a, b] = [from, to].map((d) => Number(d.slice(0, 4)) * 12 + Number(d.slice(5, 7)));
  return b - a + 1;
}

/** Rekap kehadiran dan gaji untuk rentang tanggal bebas, satu karyawan atau semuanya. */
@Controller('reports/pay')
export class PayReportController {
  constructor(private db: PrismaService, private recap: RecapService, private audit: AuditService) {}

  private async rows(me: AuthUser, q: PayQuery): Promise<PayRow[]> {
    for (const d of [q.from, q.to]) if (isoDate(dbDate(d)) !== d) throw new BadRequestException('Tanggal tidak valid');
    if (q.from > q.to) throw new BadRequestException('Tanggal awal harus sebelum tanggal akhir');
    const days = rangeDays(q.from, q.to), needle = q.q?.trim().toLowerCase();
    if (days.length > MAX_DAYS) throw new BadRequestException('Rentang paling lama satu tahun');
    const recaps = (await this.recap.days({ schoolId: scopeSchool(me, q.schoolId), id: q.employeeId, level: q.level ? { code: q.level } : undefined }, days))
      .filter((r) => !needle || r.fullName.toLowerCase().includes(needle) || r.employeeNo.toLowerCase().includes(needle));
    const emps = await this.db.employee.findMany({ where: { id: { in: recaps.map((r) => r.employeeId) } }, include: { payrollSetting: true, payrollComponents: true, school: true } });
    const months = wholeMonths(q.from, q.to);
    return recaps.map((r) => {
      const e = emps.find((x) => x.id === r.employeeId)!, s = effective(e.payrollSetting, e.school.hourlyRate);
      if (q.rate != null) s.hourlyRate = q.rate;
      const overtimeRate = s.overtimePerHour || s.hourlyRate;
      // Komponen bulanan (misalnya transport) hanya masuk akal untuk bulan utuh.
      const p = calculatePay(s, months ? e.payrollComponents.map((c) => ({ ...c, amount: c.amount * months })) : [], r);
      const parts = new Map<string, MonthPart>();
      for (const d of r.days) {
        const k = d.date.slice(0, 7), m = parts.get(k) ?? { month: k, present: 0, workedMin: 0, overtimeMin: 0, pay: 0 };
        if (d.status === 'PRESENT' || d.status === 'LATE') m.present++;
        m.workedMin += d.workedMin; m.overtimeMin += d.overtimeMin;
        parts.set(k, m);
      }
      for (const m of parts.values()) m.pay = Math.round((m.workedMin * s.hourlyRate) / 60) + Math.round((m.overtimeMin * overtimeRate) / 60);
      return { ...r, months: [...parts.values()], today: localDate(new Date(), e.school.timezone), hourlyRate: s.hourlyRate, overtimeRate, ...p };
    });
  }

  @Get() @Perm('report.view', 'payroll.view') async list(@Me() me: AuthUser, @Query() q: PayQuery) {
    const rows = await this.rows(me, q);
    return rows.map(({ days, ...r }) => (q.employeeId ? { ...r, days } : r));
  }
  @Get('export') @Perm('report.view', 'payroll.view') async export(@Me() me: AuthUser, @Query() q: PayQuery, @Res({ passthrough: true }) res: Response) {
    const rows = await this.rows(me, q);
    if (!rows.length) throw new NotFoundException('Tidak ada karyawan yang cocok');
    await this.audit.log(me, 'EXPORT', 'pay_report', rows.length === 1 ? rows[0].employeeId : null, scopeSchool(me, q.schoolId), { from: q.from, to: q.to, q: q.q, level: q.level, rate: q.rate, count: rows.length });
    return sendFile(res, await payExcel(rows[0].school, rows, q.from, q.to), `rekap-gaji-${rows.length === 1 ? rows[0].employeeNo.replace(/[^\w-]/g, '') : 'karyawan'}-${q.from}-${q.to}`, 'xlsx');
  }
}
