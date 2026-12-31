import { BadRequestException, Body, Controller, Delete, Get, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { PartialType } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsBoolean, IsEmail, IsEnum, IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, MaxLength, Min, MinLength } from 'class-validator';
import { PositionKind, Prisma } from '@prisma/client';
import { assertSchool, AuthUser, Me, Perm, scopeSchool, selfEmployee } from '../../common/auth';
import { randomToken } from '../../common/crypto';
import { SchoolQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { AuditService } from '../audit/audit';
import { hashPassword } from '../auth/auth';
import { nextEmployeeNo } from './employee-no';

export const EMPLOYMENT = ['TETAP', 'KONTRAK', 'HONORER', 'MAGANG'];
class EmployeeDto {
  @IsOptional() @IsUUID() schoolId?: string; // hanya ada satu sekolah, diisi server
  @IsUUID('all', { message: 'Pilih jenjang' }) levelId: string;
  /** Diabaikan: ID dibuat sistem. Dibiarkan agar aplikasi versi lama tidak gagal. */
  @IsOptional() @IsString() @MaxLength(30) employeeNo?: string;
  @IsString() @MinLength(3) @MaxLength(120) fullName: string;
  @IsUUID() positionId: string;
  @IsOptional() @IsUUID() departmentId?: string;
  @IsOptional() @IsString() @MaxLength(40) nip?: string;
  @IsOptional() @IsString() @MaxLength(40) className?: string;
  @IsOptional() @Matches(/^\+?[0-9 -]{8,20}$/, { message: 'Nomor telepon tidak valid' }) phone?: string;
  @IsOptional() @IsEmail({}, { message: 'Email tidak valid' }) email?: string;
  @IsOptional() @IsIn(EMPLOYMENT) employmentStatus?: string;
}
class EmployeePatch extends PartialType(EmployeeDto) { @IsOptional() @IsBoolean() active?: boolean; }
class ProfileDto {
  @IsOptional() @Matches(/^\+?[0-9 -]{8,20}$/, { message: 'Nomor telepon tidak valid' }) phone?: string;
  @IsOptional() @IsEmail({}, { message: 'Email tidak valid' }) email?: string;
}
class ListQuery extends SchoolQuery {
  @IsOptional() @IsString() @MaxLength(80) q?: string;
  @IsOptional() @IsEnum(PositionKind) kind?: PositionKind;
  @IsOptional() @IsUUID() levelId?: string;
  @Type(() => Number) @IsInt() @Min(1) page = 1;
}
const include = { position: true, department: true, level: true, face: { select: { status: true, consentAt: true, samples: true } } } as const;

export function searchWhere(q?: string): Prisma.EmployeeWhereInput {
  return q ? { OR: [{ fullName: { contains: q, mode: 'insensitive' } }, { employeeNo: { contains: q, mode: 'insensitive' } }] } : {};
}

@Controller('employees')
export class EmployeesController {
  constructor(private db: PrismaService, private audit: AuditService) {}

  @Get() @Perm('employee.view') async list(@Me() me: AuthUser, @Query() q: ListQuery) {
    const where: Prisma.EmployeeWhereInput = {
      schoolId: scopeSchool(me, q.schoolId), deletedAt: null, approval: 'APPROVED', ...searchWhere(q.q), position: q.kind ? { kind: q.kind } : undefined, levelId: q.levelId,
    };
    const [total, items] = await Promise.all([
      this.db.employee.count({ where }), this.db.employee.findMany({ where, include, orderBy: { fullName: 'asc' }, take: 50, skip: (q.page - 1) * 50 }),
    ]);
    return { total, items };
  }

  @Post() @Perm('employee.manage') async create(@Me() me: AuthUser, @Body() d: EmployeeDto) {
    const schoolId = d.schoolId ?? me.schoolId ?? (await this.db.mainSchool()).id;
    assertSchool(me, schoolId);
    const temporaryPassword = randomToken(9);
    const passwordHash = await hashPassword(temporaryPassword);
    const e = await this.db.$transaction(async (tx) => {
      const id = await nextEmployeeNo(tx, d.levelId);
      const user = await tx.user.create({ data: { username: id.username, passwordHash, role: 'EMPLOYEE', schoolId } });
      return tx.employee.create({
        data: { ...d, schoolId, seq: id.seq, employeeNo: id.employeeNo, userId: user.id, payrollSetting: { create: {} }, assignments: { create: { schoolId, positionId: d.positionId, className: d.className } } }, include,
      });
    });
    await this.audit.log(me, 'CREATE', 'employee', e.id, e.schoolId, { employeeNo: e.employeeNo });
    return { ...e, username: e.employeeNo.toLowerCase(), temporaryPassword };
  }

  @Patch('me') async profile(@Me() me: AuthUser, @Body() d: ProfileDto) {
    return this.db.employee.update({ where: { id: selfEmployee(me) }, data: d, select: { phone: true, email: true } });
  }

  @Patch(':id') @Perm('employee.manage') async update(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: EmployeePatch) {
    const old = await this.find(me, id);
    if (d.schoolId) assertSchool(me, d.schoolId);
    if (d.employeeNo && d.employeeNo !== old.employeeNo) throw new BadRequestException('ID karyawan tidak dapat diubah');
    const moved = (d.schoolId && d.schoolId !== old.schoolId) || (d.positionId && d.positionId !== old.positionId) || (d.className !== undefined && d.className !== old.className);
    const e = await this.db.$transaction(async (tx) => {
      const r = await tx.employee.update({ where: { id }, data: d, include });
      await tx.user.update({ where: { id: old.userId }, data: { schoolId: r.schoolId, active: r.active } });
      if (moved) {
        await tx.employeeAssignment.updateMany({ where: { employeeId: id, endedAt: null }, data: { endedAt: new Date() } });
        await tx.employeeAssignment.create({ data: { employeeId: id, schoolId: r.schoolId, positionId: r.positionId, className: r.className } });
      }
      return r;
    });
    await this.audit.log(me, 'UPDATE', 'employee', id, e.schoolId, d);
    return e;
  }

  @Post(':id/reset-password') @Perm('employee.manage') async reset(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const e = await this.find(me, id);
    const temporaryPassword = randomToken(9);
    await this.db.user.update({ where: { id: e.userId }, data: { passwordHash: await hashPassword(temporaryPassword), mustChangePassword: true, lockedUntil: null } });
    await this.db.userSession.updateMany({ where: { userId: e.userId, revokedAt: null }, data: { revokedAt: new Date() } });
    await this.audit.log(me, 'PASSWORD_RESET', 'employee', id, e.schoolId);
    return { username: e.employeeNo.toLowerCase(), temporaryPassword };
  }

  /** Soft delete. Template wajah langsung dihapus karena tujuannya sudah berakhir. */
  @Delete(':id') @Perm('employee.manage') async remove(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const e = await this.find(me, id);
    await this.db.$transaction([
      this.db.employee.update({ where: { id }, data: { active: false, deletedAt: new Date() } }),
      this.db.user.update({ where: { id: e.userId }, data: { active: false } }),
      this.db.employeeFace.deleteMany({ where: { employeeId: id } }),
    ]);
    await this.audit.log(me, 'DELETE', 'employee', id, e.schoolId);
    return { ok: true };
  }

  private async find(me: AuthUser, id: string) {
    const e = await this.db.employee.findFirst({ where: { id, deletedAt: null } });
    if (!e) throw new NotFoundException('Karyawan tidak ditemukan');
    assertSchool(me, e.schoolId);
    return e;
  }
}
