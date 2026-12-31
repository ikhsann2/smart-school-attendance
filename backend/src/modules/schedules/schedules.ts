import { BadRequestException, Body, Controller, Get, NotFoundException, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { ArrayNotEmpty, ArrayUnique, IsArray, IsBoolean, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator';
import { assertSchool, AuthUser, Me, Perm, scopeSchool, selfEmployee } from '../../common/auth';
import { HHMM, SchoolQuery, YMD } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { addDays, dbDate, isoDate, localDate } from '../../common/time';
import { AuditService } from '../audit/audit';
import { resolveSchedule } from './rules';

class ScheduleDto {
  @IsUUID() schoolId: string;
  @IsString() @MaxLength(80) name: string;
  /** Jadwal massal: isi beberapa karyawan sekaligus, atau kosongkan untuk jabatan/seluruh sekolah. */
  @IsOptional() @IsArray() @ArrayUnique() @IsUUID('all', { each: true }) employeeIds?: string[];
  @IsOptional() @IsUUID() positionId?: string;
  @IsOptional() @IsUUID() levelId?: string;
  @IsOptional() @IsArray() @ArrayNotEmpty() @ArrayUnique() @IsInt({ each: true }) @Min(0, { each: true }) @Max(6, { each: true }) weekdays?: number[];
  @IsOptional() @Matches(YMD) date?: string;
  @IsOptional() @IsBoolean() isHoliday?: boolean;
  @IsOptional() @Matches(HHMM, { message: 'Jam harus berformat 07:00' }) startTime?: string;
  @IsOptional() @Matches(HHMM, { message: 'Jam harus berformat 15:00' }) endTime?: string;
  @IsOptional() @IsInt() @Min(0) @Max(120) lateToleranceMin?: number;
  @IsOptional() @IsInt() @Min(0) @Max(720) openBeforeMin?: number;
  @IsOptional() @IsInt() @Min(0) @Max(1440) closeAfterStartMin?: number;
  @IsOptional() @IsInt() @Min(0) @Max(720) checkOutUntilMin?: number;
  @IsOptional() @IsInt() @Min(0) @Max(240) breakMin?: number;
}

@Controller('schedules')
export class SchedulesController {
  constructor(private db: PrismaService, private audit: AuditService) {}

  @Get() @Perm('attendance.view') list(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    return this.db.workSchedule.findMany({
      where: { schoolId: scopeSchool(me, q.schoolId) }, take: 300, orderBy: [{ effectiveTo: { sort: 'desc', nulls: 'first' } }, { createdAt: 'desc' }],
      include: { employee: { select: { fullName: true, employeeNo: true } }, position: { select: { name: true } }, level: { select: { code: true } } },
    });
  }

  @Get('mine') async mine(@Me() me: AuthUser) {
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: selfEmployee(me, true) }, include: { school: true } });
    const all = await this.db.workSchedule.findMany({ where: { schoolId: e.schoolId } });
    const today = localDate(new Date(), e.school.timezone);
    return Array.from({ length: 14 }, (_, i) => addDays(today, i)).map((date) => {
      const s = resolveSchedule(all, e, date);
      return { date, name: s?.name ?? null, isWorkday: !!s && !s.isHoliday, startTime: s?.isHoliday ? null : s?.startTime ?? null, endTime: s?.isHoliday ? null : s?.endTime ?? null };
    });
  }

  /** Jadwal mingguan baru berlaku mulai hari ini. Versi lama ditutup, bukan ditimpa, sehingga laporan lama tidak berubah. */
  @Post() @Perm('schedule.manage') async create(@Me() me: AuthUser, @Body() d: ScheduleDto) {
    assertSchool(me, d.schoolId);
    if (!!d.date === !!d.weekdays) throw new BadRequestException('Pilih hari kerja mingguan atau satu tanggal khusus');
    if (d.employeeIds?.length && (d.positionId || d.levelId)) throw new BadRequestException('Pilih karyawan tertentu, atau jabatan dan jenjang');
    if (d.startTime && d.startTime === d.endTime) throw new BadRequestException('Jam masuk dan pulang tidak boleh sama');
    const ids = d.employeeIds?.length ? d.employeeIds : [null];
    if (d.employeeIds?.length && (await this.db.employee.count({ where: { id: { in: d.employeeIds }, schoolId: d.schoolId } })) !== d.employeeIds.length) {
      throw new BadRequestException('Ada karyawan di luar sekolah ini');
    }
    const school = await this.db.school.findUniqueOrThrow({ where: { id: d.schoolId } });
    const today = localDate(new Date(), school.timezone);
    if (d.date && d.date < today) throw new BadRequestException('Jadwal tanggal yang sudah lewat tidak dapat diubah');
    const { employeeIds: _e, weekdays, date, ...rest } = d;
    const count = await this.db.$transaction(async (tx) => {
      let n = 0;
      for (const employeeId of ids) for (const wd of date ? [null] : weekdays!) {
        const same = { schoolId: d.schoolId, employeeId, positionId: d.positionId ?? null, levelId: d.levelId ?? null, weekday: wd, date: date ? dbDate(date) : null, effectiveTo: null };
        await tx.workSchedule.deleteMany({ where: { ...same, effectiveFrom: { gte: dbDate(today) } } });
        await tx.workSchedule.updateMany({ where: same, data: { effectiveTo: dbDate(addDays(today, -1)) } });
        await tx.workSchedule.create({ data: { ...rest, employeeId, weekday: wd, date: date ? dbDate(date) : null, effectiveFrom: dbDate(date ?? today), createdBy: me.id } });
        n++;
      }
      return n;
    });
    await this.audit.log(me, 'CREATE', 'work_schedule', null, d.schoolId, d);
    return { created: count };
  }

  @Post(':id/end') @Perm('schedule.manage') async end(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const s = await this.db.workSchedule.findUnique({ where: { id }, include: { school: true } });
    if (!s) throw new NotFoundException();
    assertSchool(me, s.schoolId);
    const today = localDate(new Date(), s.school.timezone);
    if (isoDate(s.effectiveFrom) >= today) await this.db.workSchedule.delete({ where: { id } });
    else await this.db.workSchedule.update({ where: { id }, data: { effectiveTo: dbDate(addDays(today, -1)) } });
    await this.audit.log(me, 'END', 'work_schedule', id, s.schoolId, { name: s.name });
    return { ok: true };
  }
}
