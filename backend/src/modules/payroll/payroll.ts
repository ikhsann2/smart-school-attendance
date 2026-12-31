import { BadRequestException, Body, Controller, ForbiddenException, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Post, Put, Query, Res } from '@nestjs/common';
import { ComponentKind, PayrollStatus, Prisma } from '@prisma/client';
import { Type } from 'class-transformer';
import { ArrayMaxSize, IsArray, IsEnum, IsIn, IsInt, IsOptional, IsString, IsUUID, Max, MaxLength, Min, MinLength, ValidateNested } from 'class-validator';
import type { Response } from 'express';
import { assertSchool, AuthUser, Me, Perm, scopeSchool, selfEmployee } from '../../common/auth';
import { MonthQuery, NoteDto } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { BULAN, localDate } from '../../common/time';
import { AuditService } from '../audit/audit';
import { NotificationService } from '../notifications/notifications';
import { hours, rupiah, toExcel, toSlip } from '../reports/files';
import { RecapService } from '../reports/recap';
import { sendFile } from '../reports/reports';
import { calculatePay, PayLine } from './calc';

const MAX = 1_000_000_000;
class ComponentDto { @IsString() @MinLength(2) @MaxLength(60) name: string; @IsEnum(ComponentKind) kind: ComponentKind; @IsInt() @Min(0) @Max(MAX) amount: number; }
class SettingDto {
  /** Kosong berarti ikut tarif sekolah. */
  @IsOptional() @IsInt() @Min(0) @Max(MAX) hourlyRate?: number | null;
  @IsInt() @Min(0) @Max(MAX) attendanceAllowancePerDay: number;
  @IsInt() @Min(0) @Max(MAX) overtimePerHour: number;
  @IsInt() @Min(0) @Max(1_000_000) latePerMinute: number;
  @IsInt() @Min(0) @Max(MAX) absentPerDay: number;
  @IsArray() @ArrayMaxSize(20) @ValidateNested({ each: true }) @Type(() => ComponentDto) components: ComponentDto[];
}
class RateDto { @IsInt() @Min(0) @Max(10_000_000) hourlyRate: number; }
class GenerateDto { @IsUUID() schoolId: string; @IsInt() @Min(2020) @Max(2100) year: number; @IsInt() @Min(1) @Max(12) month: number; }
class StatusDto extends NoteDto { @IsIn(['PENDING_APPROVAL', 'APPROVED', 'DRAFT', 'PAID']) status: PayrollStatus; }
/** hourlyRate kosong pada payroll lama yang masih memakai gaji pokok bulanan. */
interface Snap { attendance: { present: number; workdays: number; late: number; sick: number; leave: number; absent: number; workedMin: number; overtimeMin: number }; setting: { hourlyRate?: number }; allowances: PayLine[]; deductions: PayLine[]; }
type Stored = { hourlyRate: number | null; attendanceAllowancePerDay: number; overtimePerHour: number; latePerMinute: number; absentPerDay: number };
/** Tarif karyawan bila diatur, selain itu tarif sekolah. */
export const effective = (s: Stored | null, schoolRate: number) => ({
  hourlyRate: s?.hourlyRate ?? schoolRate, attendanceAllowancePerDay: s?.attendanceAllowancePerDay ?? 0, overtimePerHour: s?.overtimePerHour ?? 0, latePerMinute: s?.latePerMinute ?? 0, absentPerDay: s?.absentPerDay ?? 0,
});
const FLOW: Record<string, { to: PayrollStatus; perm: string }[]> = {
  DRAFT: [{ to: 'PENDING_APPROVAL', perm: 'payroll.manage' }],
  PENDING_APPROVAL: [{ to: 'APPROVED', perm: 'payroll.approve' }, { to: 'DRAFT', perm: 'payroll.approve' }],
  APPROVED: [{ to: 'PAID', perm: 'payroll.manage' }],
  PAID: [],
};

@Controller('payroll')
export class PayrollController {
  constructor(private db: PrismaService, private recap: RecapService, private audit: AuditService, private notif: NotificationService) {}

  private async emp(me: AuthUser, id: string) {
    const e = await this.db.employee.findUnique({ where: { id }, include: { payrollSetting: true, payrollComponents: true, school: true } });
    if (!e) throw new NotFoundException();
    assertSchool(me, e.schoolId);
    return e;
  }
  @Get('settings/:employeeId') @Perm('payroll.view') async setting(@Me() me: AuthUser, @Param('employeeId', ParseUUIDPipe) id: string) {
    const e = await this.emp(me, id);
    return { ...effective(e.payrollSetting, e.school.hourlyRate), hourlyRate: e.payrollSetting?.hourlyRate ?? null, schoolRate: e.school.hourlyRate, components: e.payrollComponents };
  }
  @Put('settings/:employeeId') @Perm('payroll.manage') async save(@Me() me: AuthUser, @Param('employeeId', ParseUUIDPipe) id: string, @Body() d: SettingDto) {
    const e = await this.emp(me, id);
    if (e.userId === me.id) throw new ForbiddenException('Tidak dapat mengatur gaji sendiri');
    const { components, ...rest } = d, s = { ...rest, hourlyRate: d.hourlyRate ?? null };
    await this.db.$transaction([
      this.db.payrollSetting.upsert({ where: { employeeId: id }, create: { employeeId: id, ...s }, update: s }),
      this.db.payrollComponent.deleteMany({ where: { employeeId: id } }),
      this.db.payrollComponent.createMany({ data: components.map((c) => ({ ...c, employeeId: id })) }),
    ]);
    await this.audit.log(me, 'UPDATE', 'payroll_setting', id, e.schoolId, { before: { ...e.payrollSetting, updatedAt: undefined }, after: d });
    return { ok: true };
  }

  @Put('rate') @Perm('payroll.manage') async rate(@Me() me: AuthUser, @Body() d: RateDto) {
    const school = me.schoolId ? await this.db.school.findUniqueOrThrow({ where: { id: me.schoolId } }) : await this.db.mainSchool();
    await this.db.school.update({ where: { id: school.id }, data: d });
    await this.audit.log(me, 'UPDATE', 'hourly_rate', school.id, school.id, { from: school.hourlyRate, to: d.hourlyRate });
    return d;
  }

  /** Perkiraan gaji karyawan yang sedang masuk, dari jam kerja yang sudah tercatat. */
  @Get('estimate') async estimate(@Me() me: AuthUser, @Query() q: MonthQuery) {
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: selfEmployee(me) }, include: { payrollSetting: true, payrollComponents: true, school: true } });
    const r = await this.recap.one(e.id, q.year, q.month), s = effective(e.payrollSetting, e.school.hourlyRate), p = calculatePay(s, e.payrollComponents, r);
    return { workedMin: r.workedMin, overtimeMin: r.overtimeMin, hourlyRate: s.hourlyRate, base: p.base, overtime: p.overtime, allowance: p.allowance, deduction: p.deduction, net: p.net };
  }

  /** Menghitung ulang hanya payroll berstatus DRAFT. Yang sudah diajukan atau disetujui tidak pernah tersentuh. */
  @Post('generate') @Perm('payroll.manage') async generate(@Me() me: AuthUser, @Body() d: GenerateDto) {
    assertSchool(me, d.schoolId);
    const school = await this.db.school.findUniqueOrThrow({ where: { id: d.schoolId } }), today = localDate(new Date(), school.timezone);
    if (`${d.year}-${String(d.month).padStart(2, '0')}` > today.slice(0, 7)) throw new BadRequestException('Bulan belum berjalan');
    const recaps = await this.recap.month({ schoolId: d.schoolId, active: true }, d.year, d.month);
    const emps = await this.db.employee.findMany({ where: { id: { in: recaps.map((r) => r.employeeId) } }, include: { payrollSetting: true, payrollComponents: true } });
    const existing = await this.db.payrollRecord.findMany({ where: { schoolId: d.schoolId, year: d.year, month: d.month } });
    let created = 0, locked = 0;
    for (const r of recaps) {
      const e = emps.find((x) => x.id === r.employeeId)!, old = existing.find((x) => x.employeeId === r.employeeId);
      if (old && old.status !== 'DRAFT') { locked++; continue; }
      const s = effective(e.payrollSetting, school.hourlyRate);
      const p = calculatePay(s, e.payrollComponents, r), { days: _d, ...summary } = r;
      const snapshot = JSON.parse(JSON.stringify({ attendance: summary, setting: s, allowances: p.allowances, deductions: p.deductions, calculatedAt: new Date() })) as Prisma.InputJsonValue;
      const data = { base: p.base, allowance: p.allowance, overtime: p.overtime, deduction: p.deduction, net: p.net, snapshot };
      if (old) await this.db.payrollRecord.updateMany({ where: { id: old.id, status: 'DRAFT' }, data });
      else await this.db.payrollRecord.create({ data: { employeeId: e.id, schoolId: d.schoolId, year: d.year, month: d.month, ...data } });
      created++;
    }
    await this.audit.log(me, 'GENERATE', 'payroll', null, d.schoolId, { year: d.year, month: d.month, created, locked });
    return { created, locked };
  }

  private rows(me: AuthUser, q: MonthQuery) {
    return this.db.payrollRecord.findMany({ where: { schoolId: scopeSchool(me, q.schoolId), year: q.year, month: q.month }, include: { employee: { select: { fullName: true, employeeNo: true, level: { select: { code: true } } } } }, orderBy: { employee: { fullName: 'asc' } } });
  }
  @Get() @Perm('payroll.view') async list(@Me() me: AuthUser, @Query() q: MonthQuery) {
    const items = await this.rows(me, q);
    return { totalNet: items.reduce((a, x) => a + x.net, 0), items };
  }
  @Get('export') @Perm('payroll.view') async export(@Me() me: AuthUser, @Query() q: MonthQuery, @Res({ passthrough: true }) res: Response) {
    const r = await this.rows(me, q);
    await this.audit.log(me, 'EXPORT', 'payroll', null, scopeSchool(me, q.schoolId), { year: q.year, month: q.month });
    const x = await toExcel({
      title: 'Rekap Penggajian', subtitle: `${BULAN[q.month - 1]} ${q.year}`, head: ['ID', 'Nama', 'Jenjang', 'Jam kerja', 'Gaji per jam', 'Gaji jam kerja', 'Tunjangan', 'Lembur', 'Potongan', 'Gaji bersih', 'Status'],
      rows: [...r.map((p) => [p.employee.employeeNo, p.employee.fullName, p.employee.level.code, hours((p.snapshot as unknown as Snap).attendance.workedMin), (p.snapshot as unknown as Snap).setting.hourlyRate ?? null, p.base, p.allowance, p.overtime, p.deduction, p.net, p.status]), ['', 'TOTAL', '', '', null, null, null, null, null, r.reduce((a, p) => a + p.net, 0), '']],
    });
    return sendFile(res, x, `payroll-${q.year}-${q.month}`, 'xlsx');
  }
  @Get('mine') mine(@Me() me: AuthUser) {
    return this.db.payrollRecord.findMany({ where: { employeeId: selfEmployee(me), status: { in: ['APPROVED', 'PAID'] } }, orderBy: [{ year: 'desc' }, { month: 'desc' }], select: { id: true, year: true, month: true, status: true, net: true, paidAt: true } });
  }

  @Post(':id/status') @HttpCode(200) async status(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: StatusDto) {
    const p = await this.db.payrollRecord.findUnique({ where: { id }, include: { employee: true, approvals: { orderBy: { at: 'desc' } } } });
    if (!p) throw new NotFoundException();
    assertSchool(me, p.schoolId);
    const step = FLOW[p.status].find((f) => f.to === d.status);
    if (!step) throw new BadRequestException('Perubahan status tidak diizinkan');
    if (!me.permissions.includes(step.perm)) throw new ForbiddenException('Anda tidak memiliki hak akses');
    if (p.employee.userId === me.id) throw new ForbiddenException('Tidak dapat memproses gaji sendiri');
    if (d.status === 'APPROVED' && me.role !== 'SUPER_ADMIN' && p.approvals.find((a) => a.toStatus === 'PENDING_APPROVAL')?.byUserId === me.id) throw new ForbiddenException('Pengaju tidak boleh menyetujui sendiri');
    if (d.status === 'APPROVED' && p.net < 0) throw new BadRequestException('Gaji bersih minus. Periksa potongan');
    await this.db.$transaction(async (tx) => {
      const u = await tx.payrollRecord.updateMany({ where: { id, status: p.status }, data: { status: d.status, paidAt: d.status === 'PAID' ? new Date() : null } });
      if (!u.count) throw new BadRequestException('Status sudah berubah. Muat ulang');
      await tx.payrollApproval.create({ data: { payrollId: id, toStatus: d.status, byUserId: me.id, note: d.note } });
    });
    await this.audit.log(me, `PAYROLL_${d.status}`, 'payroll', id, p.schoolId, { from: p.status, note: d.note });
    if (d.status === 'APPROVED' || d.status === 'PAID') await this.notif.send([p.employee.userId], { title: 'Slip gaji', body: `${BULAN[p.month - 1]} ${p.year} ${d.status === 'PAID' ? 'sudah dibayarkan' : 'disetujui'}`, kind: 'PAYROLL' });
    return { status: d.status };
  }

  @Get(':id/slip') async slip(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Res({ passthrough: true }) res: Response) {
    const p = await this.db.payrollRecord.findUnique({ where: { id }, include: { employee: { include: { position: true, level: true } }, school: true } });
    if (!p) throw new NotFoundException();
    if (p.employeeId === me.employeeId ? !['APPROVED', 'PAID'].includes(p.status) : !me.permissions.includes('payroll.view')) throw new NotFoundException();
    if (p.employeeId !== me.employeeId) assertSchool(me, p.schoolId);
    const s = p.snapshot as unknown as Snap;
    const lines = (l: PayLine[]): [string, string][] => (l.length ? l.map((x) => [x.label, rupiah(x.amount)]) : [['Tidak ada', rupiah(0)]]);
    const a = s.attendance, draft = ['APPROVED', 'PAID'].includes(p.status) ? '' : ' (DRAF, belum disetujui)';
    const f = await toSlip(`Slip Gaji ${BULAN[p.month - 1]} ${p.year}${draft}`, `${p.school.name} | ${p.employee.fullName} | ${p.employee.employeeNo} | ${p.employee.level.code} | ${p.employee.position.name}`, [
      { title: 'Kehadiran', rows: [['Total jam kerja', hours(a.workedMin)], ['Hadir / hari kerja', `${a.present} / ${a.workdays}`], ['Terlambat / sakit / izin / tanpa ket.', `${a.late} / ${a.sick} / ${a.leave} / ${a.absent}`]] },
      { title: 'Pendapatan', rows: [[s.setting.hourlyRate == null ? 'Gaji pokok' : `${hours(a.workedMin)} x ${rupiah(s.setting.hourlyRate)} per jam`, rupiah(p.base)], ...lines(s.allowances), [`Lembur disetujui (${hours(a.overtimeMin)})`, rupiah(p.overtime)]] },
      { title: 'Potongan', rows: lines(s.deductions) },
    ], ['Gaji bersih', rupiah(p.net)]);
    return sendFile(res, f, `slip-${p.employee.employeeNo}-${p.year}-${p.month}`, 'pdf');
  }
}
