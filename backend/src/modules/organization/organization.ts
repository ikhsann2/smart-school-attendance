import { BadRequestException, Body, Controller, Delete, Get, NotFoundException, Param, ParseUUIDPipe, Patch, Post, Put, Query } from '@nestjs/common';
import { MethodMode, PositionKind, Role } from '@prisma/client';
import { ArrayUnique, IsArray, IsBoolean, IsEnum, IsIn, IsInt, IsLatitude, IsLongitude, IsNumber, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength } from 'class-validator';
import { assertSchool, AuthUser, Me, Perm, scopeSchool } from '../../common/auth';
import { SchoolQuery } from '../../common/dto';
import { PERMISSIONS } from '../../common/permissions';
import { PrismaService } from '../../common/prisma.service';
import { TIMEZONES } from '../../common/time';
import { AuditService } from '../audit/audit';
import { hashPassword } from '../auth/auth';
import { newSchoolCode } from '../employees/registration';
import { randomToken } from '../../common/crypto';

class SchoolDto {
  @IsString() @MinLength(3) @MaxLength(120) name: string;
  @IsUUID() levelId: string;
  @IsOptional() @IsString() @MaxLength(300) address?: string;
  @IsOptional() @IsIn(TIMEZONES) timezone?: string;
}
class PolicyDto {
  @IsOptional() @IsBoolean() requireProofSick?: boolean;
  @IsOptional() @IsBoolean() requireProofLeave?: boolean;
}
class LocationDto {
  @IsUUID() schoolId: string;
  @IsString() @MaxLength(100) name: string;
  @IsNumber() @IsLatitude() latitude: number;
  @IsNumber() @IsLongitude() longitude: number;
  @IsInt() @Min(20) @Max(5000) radiusM: number;
}
class MethodDto { @IsUUID() schoolId: string; @IsOptional() @IsUUID() positionId?: string; @IsEnum(MethodMode) mode: MethodMode; }
class PositionDto { @IsString() @MinLength(2) @MaxLength(80) name: string; @IsEnum(PositionKind) kind: PositionKind; }
class AdminDto {
  @Matches(/^[a-z0-9._@-]{4,60}$/, { message: 'ID pengguna: 4-60 huruf kecil, angka, atau . _ @ -' }) username: string;
  @IsIn(['ADMIN', 'PRINCIPAL', 'SUPER_ADMIN']) role: Role;
  @IsOptional() @IsUUID() schoolId?: string;
}
class PermDto { @IsArray() @ArrayUnique() @IsIn(PERMISSIONS, { each: true }) permissions: string[]; }

@Controller()
export class OrganizationController {
  constructor(private db: PrismaService, private audit: AuditService) {}

  @Get('reference') async reference(@Me() me: AuthUser) {
    const school = me.role === 'SUPER_ADMIN' ? undefined : me.schoolId ?? '00000000-0000-0000-0000-000000000000';
    const [levels, positions, departments, schools] = await Promise.all([
      this.db.schoolLevel.findMany({ orderBy: { code: 'desc' } }), this.db.position.findMany({ orderBy: { name: 'asc' } }),
      this.db.department.findMany({ orderBy: { name: 'asc' } }),
      this.db.school.findMany({ where: { id: school, deletedAt: null }, include: { level: true }, orderBy: { name: 'asc' } }),
    ]);
    const manage = me.permissions.includes('employee.manage');
    return { levels, positions, departments, schools: schools.map((s) => ({ ...s, registrationCode: manage ? s.registrationCode : undefined })) };
  }

  @Post('schools') @Perm('school.manage') async createSchool(@Me() me: AuthUser, @Body() d: SchoolDto) {
    const s = await this.db.school.create({ data: { ...d, registrationCode: newSchoolCode(), methods: { create: { mode: 'EITHER' } } }, include: { level: true } });
    await this.audit.log(me, 'CREATE', 'school', s.id, s.id, { name: s.name });
    return s;
  }
  @Patch('schools/:id') @Perm('school.manage') async updateSchool(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: SchoolDto) {
    const s = await this.db.school.update({ where: { id }, data: d, include: { level: true } });
    await this.audit.log(me, 'UPDATE', 'school', id, id, d);
    return s;
  }
  @Delete('schools/:id') @Perm('school.manage') async deleteSchool(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    if (await this.db.employee.count({ where: { schoolId: id, active: true } })) throw new BadRequestException('Sekolah masih memiliki karyawan aktif');
    await this.db.school.update({ where: { id }, data: { active: false, deletedAt: new Date() } });
    await this.audit.log(me, 'DELETE', 'school', id, id);
    return { ok: true };
  }
  @Patch('schools/:id/policy') @Perm('policy.manage') async policy(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: PolicyDto) {
    assertSchool(me, id);
    const s = await this.db.school.update({ where: { id }, data: d });
    await this.audit.log(me, 'UPDATE', 'school_policy', id, id, d);
    return s;
  }

  @Post('positions') @Perm('permission.manage') position(@Body() d: PositionDto) { return this.db.position.create({ data: d }); }

  @Get('locations') @Perm('attendance.view') locations(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    return this.db.attendanceLocation.findMany({ where: { schoolId: scopeSchool(me, q.schoolId), active: true }, orderBy: { name: 'asc' } });
  }
  @Post('locations') @Perm('policy.manage') async addLocation(@Me() me: AuthUser, @Body() d: LocationDto) {
    assertSchool(me, d.schoolId);
    const l = await this.db.attendanceLocation.create({ data: d });
    await this.audit.log(me, 'CREATE', 'attendance_location', l.id, d.schoolId, d);
    return l;
  }
  @Delete('locations/:id') @Perm('policy.manage') async removeLocation(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    const l = await this.db.attendanceLocation.findUnique({ where: { id } });
    if (!l) throw new NotFoundException();
    assertSchool(me, l.schoolId);
    await this.db.attendanceLocation.update({ where: { id }, data: { active: false } });
    await this.audit.log(me, 'DELETE', 'attendance_location', id, l.schoolId);
    return { ok: true };
  }

  @Get('methods') @Perm('attendance.view') methods(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    return this.db.attendanceMethod.findMany({ where: { schoolId: scopeSchool(me, q.schoolId) }, include: { position: true } });
  }
  @Put('methods') @Perm('policy.manage') async setMethod(@Me() me: AuthUser, @Body() d: MethodDto) {
    assertSchool(me, d.schoolId);
    const positionId = d.positionId ?? null;
    const old = await this.db.attendanceMethod.findFirst({ where: { schoolId: d.schoolId, positionId } });
    const r = old
      ? await this.db.attendanceMethod.update({ where: { id: old.id }, data: { mode: d.mode } })
      : await this.db.attendanceMethod.create({ data: { schoolId: d.schoolId, positionId, mode: d.mode } });
    await this.audit.log(me, 'UPDATE', 'attendance_method', r.id, d.schoolId, { from: old?.mode, to: d.mode });
    return r;
  }

  @Get('admins') @Perm('admin.manage') admins() {
    return this.db.user.findMany({
      where: { role: { not: 'EMPLOYEE' } }, orderBy: { username: 'asc' },
      select: { id: true, username: true, role: true, active: true, mfaEnabled: true, school: { select: { id: true, name: true } } },
    });
  }
  @Post('admins') @Perm('admin.manage') async createAdmin(@Me() me: AuthUser, @Body() d: AdminDto) {
    if (d.role !== 'SUPER_ADMIN' && !d.schoolId) throw new BadRequestException('Pilih sekolah');
    if (await this.db.user.findUnique({ where: { username: d.username } })) throw new BadRequestException('ID pengguna sudah dipakai');
    const temporaryPassword = randomToken(9);
    const u = await this.db.user.create({
      data: { username: d.username, role: d.role, schoolId: d.role === 'SUPER_ADMIN' ? null : d.schoolId, passwordHash: await hashPassword(temporaryPassword) },
    });
    await this.audit.log(me, 'CREATE', 'admin', u.id, u.schoolId, { username: u.username, role: u.role });
    return { id: u.id, username: u.username, temporaryPassword };
  }
  @Post('admins/:id/toggle') @Perm('admin.manage') async toggleAdmin(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    if (id === me.id) throw new BadRequestException('Tidak dapat menonaktifkan akun sendiri');
    const u = await this.db.user.findFirst({ where: { id, role: { not: 'EMPLOYEE' } } });
    if (!u) throw new NotFoundException();
    await this.db.user.update({ where: { id }, data: { active: !u.active } });
    await this.audit.log(me, u.active ? 'DEACTIVATE' : 'ACTIVATE', 'admin', id, u.schoolId);
    return { active: !u.active };
  }

  @Get('role-permissions') @Perm('permission.manage') rolePermissions() { return this.db.rolePermission.findMany(); }
  @Put('role-permissions/:role') @Perm('permission.manage') async setPermissions(@Me() me: AuthUser, @Param('role') role: string, @Body() d: PermDto) {
    if (role !== 'ADMIN' && role !== 'PRINCIPAL') throw new BadRequestException('Hanya peran ADMIN dan PRINCIPAL yang dapat diubah');
    if (d.permissions.some((p) => ['school.manage', 'admin.manage', 'permission.manage'].includes(p))) throw new BadRequestException('Izin itu khusus Super Admin');
    await this.db.$transaction([
      this.db.rolePermission.deleteMany({ where: { role } }),
      this.db.rolePermission.createMany({ data: d.permissions.map((permission) => ({ role: role as Role, permission })) }),
    ]);
    await this.audit.log(me, 'UPDATE', 'role_permission', role, null, d);
    return { ok: true };
  }
}
