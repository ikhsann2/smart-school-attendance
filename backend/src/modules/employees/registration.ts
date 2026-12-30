import { BadRequestException, Body, Controller, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { randomInt } from 'crypto';
import { IsBoolean, IsOptional, IsString, IsUUID, Matches, MaxLength, MinLength } from 'class-validator';
import { assertSchool, AuthUser, Me, Perm, Public, scopeSchool } from '../../common/auth';
import { SchoolQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { AuditService } from '../audit/audit';
import { AuthService, hashPassword } from '../auth/auth';
import { NotificationService } from '../notifications/notifications';

/** 8 karakter tanpa huruf dan angka yang mirip (0/O, 1/I/L), agar mudah dibacakan. */
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export const newSchoolCode = () => Array.from({ length: 8 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');

class CodeQuery { @IsString() @MaxLength(20) code: string; }
class RegisterDto {
  @IsString() @MaxLength(20) code: string;
  @Matches(/^[A-Za-z0-9.-]{3,30}$/, { message: 'ID karyawan: 3-30 huruf, angka, titik, atau strip' }) employeeNo: string;
  @IsString() @MinLength(3, { message: 'Nama minimal 3 huruf' }) @MaxLength(120) fullName: string;
  @IsUUID() positionId: string;
  @IsOptional() @IsString() @MaxLength(40) className?: string;
  @Matches(/^\+?[0-9 -]{8,20}$/, { message: 'Nomor telepon tidak valid' }) phone: string;
  @IsString() @MinLength(10, { message: 'Kata sandi minimal 10 karakter' }) @MaxLength(200) password: string;
}
class ToggleDto { @IsBoolean() enabled: boolean; }
class DecideDto { @IsBoolean() approve: boolean; }

/** Pendaftaran mandiri dari aplikasi. Akun baru belum bisa absen sebelum admin menyetujui. */
@Controller('auth/register')
export class RegisterController {
  constructor(private db: PrismaService, private auth: AuthService, private audit: AuditService, private notif: NotificationService) {}

  private async school(code: string) {
    const s = await this.db.school.findFirst({ where: { registrationCode: code.replace(/[\s-]/g, '').toUpperCase() || '-', active: true, deletedAt: null }, include: { level: true } });
    if (!s) throw new NotFoundException('Kode sekolah salah atau pendaftaran sedang ditutup');
    return s;
  }
  @Public() @Throttle({ default: { limit: 20, ttl: 60_000 } }) @Get() async info(@Query() q: CodeQuery) {
    const s = await this.school(q.code);
    return { school: s.name, level: s.level.code, positions: await this.db.position.findMany({ where: { kind: { not: 'PRINCIPAL' } }, orderBy: { name: 'asc' }, select: { id: true, name: true } }) };
  }
  @Public() @Throttle({ default: { limit: 10, ttl: 60_000 } }) @Post() async register(@Body() d: RegisterDto) {
    const s = await this.school(d.code), username = d.employeeNo.toLowerCase();
    if (await this.db.user.findUnique({ where: { username } })) throw new BadRequestException('ID karyawan ini sudah terdaftar. Silakan masuk atau hubungi admin');
    if ((await this.db.employee.count({ where: { schoolId: s.id, approval: 'PENDING', deletedAt: null } })) >= 100) throw new BadRequestException('Terlalu banyak pendaftaran menunggu. Hubungi admin sekolah');
    const passwordHash = await hashPassword(d.password);
    const user = await this.db.$transaction(async (tx) => {
      const u = await tx.user.create({ data: { username, passwordHash, role: 'EMPLOYEE', schoolId: s.id, mustChangePassword: false } });
      await tx.employee.create({
        data: {
          userId: u.id, schoolId: s.id, employeeNo: d.employeeNo, fullName: d.fullName.trim(), positionId: d.positionId, className: d.className, phone: d.phone, approval: 'PENDING',
          payrollSetting: { create: {} }, assignments: { create: { schoolId: s.id, positionId: d.positionId, className: d.className } },
        },
      });
      return u;
    });
    await this.audit.log(user, 'REGISTER', 'employee', null, s.id, { employeeNo: d.employeeNo });
    await this.notif.send(await this.notif.holders(s.id, 'employee.manage'), { title: 'Pendaftaran akun baru', body: `${d.fullName} (${d.employeeNo})`, kind: 'REGISTER' });
    return this.auth.open(user);
  }
}

@Controller()
export class RegistrationController {
  constructor(private db: PrismaService, private audit: AuditService, private notif: NotificationService) {}

  @Post('schools/:id/registration-code') @HttpCode(200) @Perm('employee.manage') async code(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: ToggleDto) {
    assertSchool(me, id);
    const registrationCode = d.enabled ? newSchoolCode() : null;
    await this.db.school.update({ where: { id }, data: { registrationCode } });
    await this.audit.log(me, d.enabled ? 'REGISTRATION_CODE_NEW' : 'REGISTRATION_CLOSED', 'school', id, id);
    return { registrationCode };
  }
  @Get('registrations') @Perm('employee.manage') async list(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    return this.db.employee.findMany({
      where: { schoolId: scopeSchool(me, q.schoolId), approval: 'PENDING', deletedAt: null }, orderBy: { createdAt: 'asc' }, take: 100,
      select: { id: true, fullName: true, employeeNo: true, phone: true, className: true, createdAt: true, position: { select: { name: true } }, school: { select: { name: true } }, face: { select: { status: true } } },
    });
  }
  /** Setuju: akun dan wajah aktif sekaligus. Tolak: seluruh data pendaftaran, termasuk wajah, dihapus. */
  @Post('registrations/:id/decide') @HttpCode(200) @Perm('employee.manage') async decide(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: DecideDto) {
    const e = await this.db.employee.findFirst({ where: { id, approval: 'PENDING', deletedAt: null }, include: { face: true } });
    if (!e) throw new NotFoundException('Pendaftaran tidak ditemukan atau sudah diputuskan');
    assertSchool(me, e.schoolId);
    if (d.approve && !e.face) throw new BadRequestException('Karyawan ini belum merekam wajah');
    await this.db.$transaction(async (tx) => {
      if (d.approve) {
        await tx.employee.update({ where: { id }, data: { approval: 'APPROVED', joinedOn: new Date() } });
        await tx.employeeFace.update({ where: { employeeId: id }, data: { status: 'APPROVED', reviewedBy: me.id } });
        return;
      }
      await tx.employeeFace.deleteMany({ where: { employeeId: id } });
      await tx.employeeAssignment.deleteMany({ where: { employeeId: id } });
      await tx.payrollSetting.deleteMany({ where: { employeeId: id } });
      await tx.employee.delete({ where: { id } });
      await tx.user.delete({ where: { id: e.userId } });
    });
    await this.audit.log(me, d.approve ? 'REGISTRATION_APPROVED' : 'REGISTRATION_REJECTED', 'employee', id, e.schoolId, { employeeNo: e.employeeNo });
    if (d.approve) await this.notif.send([e.userId], { title: 'Akun disetujui', body: 'Akun dan wajah Anda sudah aktif. Absensi sudah bisa digunakan', kind: 'REGISTER' });
    return { ok: true };
  }
}
