import { BadRequestException, Body, Controller, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Post, Query, UploadedFiles, UseInterceptors } from '@nestjs/common';
import { ApiConsumes } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { AttType, Prisma } from '@prisma/client';
import { Type } from 'class-transformer';
import { IsBoolean, IsEnum, IsIn, IsInt, IsLatitude, IsLongitude, IsNumber, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength } from 'class-validator';
import { assertSchool, AuthUser, Me, Perm, scopeSchool, selfEmployee } from '../../common/auth';
import { HHMM, NoteDto, SchoolQuery, YMD } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { addDays, atLocal, dbDate, isoDate, localDate, localTime } from '../../common/time';
import { AuditService } from '../audit/audit';
import { frameUpload } from '../face/face';
import { NotificationService } from '../notifications/notifications';
import { bounds, computeTimes, resolveSchedule } from '../schedules/rules';
import { AttendanceService, StartInput } from './attendance.service';

class StartDto implements StartInput {
  @IsEnum(AttType) type: AttType;
  @IsOptional() @IsNumber() @IsLatitude() latitude?: number;
  @IsOptional() @IsNumber() @IsLongitude() longitude?: number;
  @IsOptional() @IsNumber() @Min(0) accuracyM?: number;
  @IsOptional() @IsBoolean() isMocked?: boolean;
  @IsOptional() @IsString() @MaxLength(1000) qrToken?: string;
}
class QrDto { @IsUUID() schoolId: string; @IsUUID() locationId: string; @IsEnum(AttType) type: AttType; }
class HistoryQuery { @Type(() => Number) @IsInt() @Min(1) page = 1; }
class OvertimeDto extends NoteDto { @IsInt() @Min(0) @Max(720) minutes: number; }
class ReviewDto extends NoteDto { @IsBoolean() approve: boolean; }
class CorrectionDto {
  @IsOptional() @IsUUID() employeeId?: string;
  @Matches(YMD) date: string;
  @IsOptional() @Matches(HHMM) checkIn?: string;
  @IsOptional() @Matches(HHMM) checkOut?: string;
  @IsString() @MinLength(5, { message: 'Alasan minimal 5 karakter' }) @MaxLength(500) reason: string;
}
class DecideDto extends NoteDto { @IsIn(['APPROVED', 'REJECTED']) status: 'APPROVED' | 'REJECTED'; }

@Controller('attendance')
export class AttendanceController {
  constructor(private svc: AttendanceService, private db: PrismaService, private audit: AuditService, private notif: NotificationService) {}

  @Get('today') today(@Me() me: AuthUser) { return this.svc.today(me); }
  @Get('history') history(@Me() me: AuthUser, @Query() q: HistoryQuery) { return this.svc.history(me, q.page); }
  @Post('start') @Throttle({ default: { limit: 20, ttl: 60_000 } }) start(@Me() me: AuthUser, @Body() d: StartDto) { return this.svc.start(me, d); }
  @Post('sessions/:id/complete') @Throttle({ default: { limit: 10, ttl: 60_000 } }) @ApiConsumes('multipart/form-data') @UseInterceptors(frameUpload)
  complete(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @UploadedFiles() files: Express.Multer.File[]) { return this.svc.complete(me, id, files); }

  @Post('qr') @Perm('qr.issue') qr(@Me() me: AuthUser, @Body() d: QrDto) {
    assertSchool(me, d.schoolId);
    return this.svc.issueQr(me, d.schoolId, d.locationId, d.type);
  }

  // ---------- Pemeriksaan, lembur ----------
  @Get('reviews') @Perm('attendance.review') async reviews(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    const rows = await this.db.attendanceRecord.findMany({
      where: { schoolId: scopeSchool(me, q.schoolId), OR: [{ review: 'NEEDS_REVIEW' }, { extraMin: { gte: 30 }, overtimeApprovedMin: 0, date: { gte: new Date(Date.now() - 45 * 86400_000) } }] },
      include: { employee: { select: { fullName: true, employeeNo: true } }, school: { select: { timezone: true } } }, orderBy: { date: 'desc' }, take: 100,
    });
    return rows.map((r) => ({
      id: r.id, date: isoDate(r.date), fullName: r.employee.fullName, employeeNo: r.employee.employeeNo, review: r.review, flags: r.flags, extraMin: r.extraMin,
      checkIn: localTime(r.checkInAt, r.school.timezone), checkOut: localTime(r.checkOutAt, r.school.timezone), scheduledEnd: localTime(r.scheduledEnd, r.school.timezone),
    }));
  }
  private async record(me: AuthUser, id: string) {
    const r = await this.db.attendanceRecord.findUnique({ where: { id }, include: { employee: true } });
    if (!r) throw new NotFoundException();
    assertSchool(me, r.schoolId);
    if (r.employee.userId === me.id) throw new BadRequestException('Tidak dapat memutuskan absensi sendiri');
    return r;
  }
  @Post('records/:id/review') @HttpCode(200) @Perm('attendance.review') async review(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: ReviewDto) {
    const r = await this.record(me, id), review = d.approve ? 'APPROVED' : 'REJECTED';
    await this.db.attendanceRecord.update({ where: { id }, data: { review, note: d.note ?? r.note } });
    await this.audit.log(me, `REVIEW_${review}`, 'attendance_record', id, r.schoolId, { flags: r.flags, note: d.note });
    return { review };
  }
  @Post('records/:id/overtime') @HttpCode(200) @Perm('attendance.review') async overtime(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: OvertimeDto) {
    const r = await this.record(me, id);
    if (d.minutes > r.extraMin) throw new BadRequestException(`Lembur maksimal ${r.extraMin} menit sesuai waktu pulang aktual`);
    await this.db.attendanceRecord.update({ where: { id }, data: { overtimeApprovedMin: d.minutes } });
    await this.audit.log(me, 'OVERTIME_APPROVED', 'attendance_record', id, r.schoolId, { from: r.overtimeApprovedMin, to: d.minutes, note: d.note });
    return { overtimeApprovedMin: d.minutes };
  }

  // ---------- Koreksi (juga jalur verifikasi alternatif yang diawasi) ----------
  @Get('corrections') async corrections(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    const admin = me.permissions.includes('attendance.review');
    const where: Prisma.AttendanceCorrectionWhereInput = admin ? { schoolId: scopeSchool(me, q.schoolId) } : { employeeId: selfEmployee(me) };
    const rows = await this.db.attendanceCorrection.findMany({ where, orderBy: [{ status: 'asc' }, { createdAt: 'desc' }], take: 100 });
    const emps = await this.db.employee.findMany({ where: { id: { in: rows.map((r) => r.employeeId) } }, select: { id: true, fullName: true, employeeNo: true } });
    return rows.map((r) => ({ ...r, date: isoDate(r.date), employee: emps.find((e) => e.id === r.employeeId) }));
  }
  @Post('corrections') async correct(@Me() me: AuthUser, @Body() d: CorrectionDto) {
    if (!d.checkIn && !d.checkOut) throw new BadRequestException('Isi jam masuk atau jam pulang');
    const forOther = !!d.employeeId && d.employeeId !== me.employeeId;
    if (forOther && !me.permissions.includes('attendance.review')) throw new BadRequestException('Koreksi hanya untuk diri sendiri');
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: forOther ? d.employeeId : selfEmployee(me) }, include: { school: true } });
    if (forOther) assertSchool(me, e.schoolId);
    const today = localDate(new Date(), e.school.timezone);
    if (d.date > today || d.date < addDays(today, -45)) throw new BadRequestException('Koreksi hanya untuk 45 hari terakhir');
    if (!forOther && (await this.svc.leaveOn(e.id, d.date)) && !(await this.db.attendanceRecord.findFirst({ where: { employeeId: e.id, date: dbDate(d.date), checkInAt: { not: null } } }))) {
      throw new BadRequestException('Tanggal itu tercatat sakit atau izin, jadi absennya ditutup');
    }
    const c = await this.db.attendanceCorrection.create({ data: { employeeId: e.id, schoolId: e.schoolId, date: dbDate(d.date), checkIn: d.checkIn, checkOut: d.checkOut, reason: d.reason } });
    await this.audit.log(me, 'CREATE', 'attendance_correction', c.id, e.schoolId, d);
    await this.notif.send(await this.notif.holders(e.schoolId, 'attendance.review'), { title: 'Koreksi absensi', body: `${e.fullName}, ${d.date}`, kind: 'CORRECTION' });
    return c;
  }
  @Post('corrections/:id/decide') @HttpCode(200) @Perm('attendance.review') async decide(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: DecideDto) {
    const c = await this.db.attendanceCorrection.findUnique({ where: { id } });
    if (!c) throw new NotFoundException();
    assertSchool(me, c.schoolId);
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: c.employeeId }, include: { school: true } });
    if (e.userId === me.id) throw new BadRequestException('Tidak dapat memutuskan koreksi sendiri');
    await this.db.$transaction(async (tx) => {
      const key = { employeeId_date: { employeeId: e.id, date: c.date } }, old = await tx.attendanceRecord.findUnique({ where: key });
      const r = await tx.attendanceCorrection.updateMany({
        where: { id, status: 'PENDING' }, data: { status: d.status, decidedBy: me.id, decisionNote: d.note, before: old ? JSON.parse(JSON.stringify(old)) : undefined },
      });
      if (!r.count) throw new BadRequestException('Koreksi sudah diputuskan');
      if (d.status !== 'APPROVED') return;
      const tz = e.school.timezone, date = isoDate(c.date);
      let base;
      if (old) base = { scheduledStart: old.scheduledStart, scheduledEnd: old.scheduledEnd, breakMin: old.breakMin, toleranceMin: old.toleranceMin };
      else {
        const s = resolveSchedule(await tx.workSchedule.findMany({ where: { schoolId: e.schoolId } }), e, date);
        if (!s || s.isHoliday) throw new BadRequestException('Tidak ada jadwal kerja pada tanggal itu');
        const b = bounds(s, date, tz);
        base = { scheduledStart: b.start, scheduledEnd: b.end, breakMin: s.breakMin, toleranceMin: s.lateToleranceMin };
      }
      const checkInAt = c.checkIn ? atLocal(date, c.checkIn, tz) : old?.checkInAt ?? null;
      let checkOutAt = c.checkOut ? atLocal(date, c.checkOut, tz) : old?.checkOutAt ?? null;
      if (!checkInAt) throw new BadRequestException('Jam masuk belum ada');
      const overnight = base.scheduledEnd && localDate(base.scheduledEnd, tz) > date;
      if (checkOutAt && checkOutAt <= checkInAt && c.checkOut && overnight) checkOutAt = atLocal(addDays(date, 1), c.checkOut, tz);
      if (checkOutAt && checkOutAt <= checkInAt) throw new BadRequestException('Jam pulang harus setelah jam masuk');
      const calc = computeTimes({ ...base, checkInAt, checkOutAt });
      const data = {
        ...base, ...calc, checkInAt, checkOutAt, review: 'APPROVED' as const, note: `Koreksi: ${c.reason}`, overtimeApprovedMin: Math.min(old?.overtimeApprovedMin ?? 0, calc.extraMin),
        flags: [...new Set([...(old?.flags ?? []), 'CORRECTED'])], methodIn: c.checkIn ? 'KOREKSI' : old?.methodIn, methodOut: c.checkOut ? 'KOREKSI' : old?.methodOut,
      };
      await tx.attendanceRecord.upsert({ where: key, create: { employeeId: e.id, schoolId: e.schoolId, date: c.date, ...data }, update: data });
    });
    await this.audit.log(me, `CORRECTION_${d.status}`, 'attendance_correction', id, c.schoolId, { date: isoDate(c.date), checkIn: c.checkIn, checkOut: c.checkOut, note: d.note });
    await this.notif.send([e.userId], { title: 'Koreksi absensi', body: `${isoDate(c.date)} ${d.status === 'APPROVED' ? 'disetujui' : 'ditolak'}${d.note ? ': ' + d.note : ''}`, kind: 'CORRECTION' });
    return { status: d.status };
  }
}
