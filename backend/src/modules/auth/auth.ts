import {
  BadRequestException, Body, ConflictException, Controller, ForbiddenException, Get, HttpCode, Injectable, Post, UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Throttle } from '@nestjs/throttler';
import { hash, verify } from '@node-rs/argon2';
import { Role, User } from '@prisma/client';
import { IsOptional, IsString, Matches, MaxLength, MinLength } from 'class-validator';
import { AllowUnready, AuthUser, Me, Public } from '../../common/auth';
import { checkTotp, decryptText, encryptText, newTotpSecret, randomToken, safeEqual, sha256 } from '../../common/crypto';
import { DAY } from '../../common/time';
import { PrismaService } from '../../common/prisma.service';
import { AuditService } from '../audit/audit';

/** Argon2id (bawaan @node-rs/argon2), parameter sesuai rekomendasi OWASP. */
export const hashPassword = (p: string) => hash(p, { memoryCost: 19456, timeCost: 2, parallelism: 1 });

/** Masa sesi dihitung dari pemakaian terakhir. Akun admin lebih pendek karena bisa melihat data semua orang. */
const sessionEnd = (role: Role) => new Date(Date.now() + (role === 'EMPLOYEE' ? 90 : 14) * DAY);

class LoginDto {
  @IsString() @MaxLength(100) username: string;
  @IsString() @MaxLength(200) password: string;
  @IsOptional() @Matches(/^\d{6}$/) code?: string;
}
class RefreshDto { @IsString() @MaxLength(200) refreshToken: string; }
class PasswordDto {
  @IsString() @MaxLength(200) currentPassword: string;
  @IsString() @MinLength(10, { message: 'Kata sandi baru minimal 10 karakter' }) @MaxLength(200) newPassword: string;
}
class CodeDto { @Matches(/^\d{6}$/, { message: 'Kode harus 6 angka' }) code: string; }

@Injectable()
export class AuthService {
  private dummy = hashPassword(randomToken());
  constructor(private db: PrismaService, private jwt: JwtService, private audit: AuditService) {}

  async login(d: LoginDto) {
    const u = await this.db.user.findUnique({ where: { username: d.username.trim().toLowerCase() } });
    const ok = await verify(u?.passwordHash ?? (await this.dummy), d.password);
    if (u?.lockedUntil && u.lockedUntil > new Date()) throw new ForbiddenException('Terlalu banyak percobaan. Coba lagi dalam 15 menit');
    if (!u || !ok || !u.active) {
      if (u) await this.fail(u);
      throw new UnauthorizedException('ID atau kata sandi salah');
    }
    if (u.mfaEnabled) {
      if (!d.code) return { mfaRequired: true };
      const step = checkTotp(decryptText(u.mfaSecret!), d.code, u.mfaLastStep);
      if (!step) { await this.fail(u); throw new UnauthorizedException('Kode verifikasi salah'); }
      const used = await this.db.user.updateMany({ where: { id: u.id, mfaLastStep: { lt: step } }, data: { mfaLastStep: step } });
      if (!used.count) throw new UnauthorizedException('Kode verifikasi sudah dipakai');
    }
    await this.db.user.update({ where: { id: u.id }, data: { failedLogins: 0, lockedUntil: null } });
    return this.open(u);
  }
  /** Membuka sesi baru untuk akun yang identitasnya sudah dipastikan. */
  async open(u: Pick<User, 'id' | 'username' | 'schoolId' | 'role'>) {
    const secret = randomToken();
    const s = await this.db.userSession.create({ data: { userId: u.id, tokenHash: sha256(secret), expiresAt: sessionEnd(u.role) } });
    await this.audit.log(u, 'LOGIN', 'user', u.id, u.schoolId);
    return this.tokens(u.id, s.id, secret);
  }
  private async fail(u: User) {
    const r = await this.db.user.update({ where: { id: u.id }, data: { failedLogins: { increment: 1 } } });
    if (r.failedLogins >= 5) {
      await this.db.user.update({ where: { id: u.id }, data: { failedLogins: 0, lockedUntil: new Date(Date.now() + 15 * 60_000) } });
      await this.audit.log(u, 'ACCOUNT_LOCKED', 'user', u.id, u.schoolId);
    }
  }
  private async tokens(userId: string, sid: string, secret: string) {
    return { accessToken: await this.jwt.signAsync({ sub: userId, sid }, { expiresIn: '15m' }), refreshToken: `${sid}.${secret}` };
  }
  private async session(token: string) {
    const [sid, secret] = token.split('.');
    const s = /^[0-9a-f-]{36}$/.test(sid) ? await this.db.userSession.findUnique({ where: { id: sid }, include: { user: true } }) : null;
    return s && secret && !s.revokedAt && s.expiresAt > new Date() && s.user.active ? { s, h: sha256(secret) } : null;
  }
  /**
   * Rotasi: tiap refresh menghasilkan token baru. Token tepat sebelumnya tetap diterima selama token baru belum pernah dipakai,
   * supaya sinyal yang putus di tengah jalan tidak mengeluarkan pemiliknya. Token yang lebih lama berarti salinan curian: sesi dicabut.
   */
  async refresh(token: string) {
    const f = await this.session(token);
    if (!f) throw new UnauthorizedException('Silakan masuk kembali');
    const { s, h } = f, next = randomToken(), current = safeEqual(h, s.tokenHash);
    const swapped = current || (s.prevHash && safeEqual(h, s.prevHash))
      ? await this.db.userSession.updateMany({ where: { id: s.id, tokenHash: s.tokenHash, revokedAt: null }, data: { tokenHash: sha256(next), prevHash: h, expiresAt: sessionEnd(s.user.role) } })
      : null;
    if (!swapped) {
      await this.db.userSession.update({ where: { id: s.id }, data: { revokedAt: new Date() } });
      await this.audit.log(s.user, 'REFRESH_REUSE', 'session', s.id, s.user.schoolId);
      throw new UnauthorizedException('Silakan masuk kembali');
    }
    if (!swapped.count) throw new ConflictException('Sesi sedang diperbarui. Coba lagi');
    return this.tokens(s.userId, s.id, next);
  }
  /** Menghapus akun yang diingat dari ponsel. Selalu berhasil, supaya tidak memberi tahu token mana yang sah. */
  async forget(token: string) {
    const f = await this.session(token);
    if (f && (safeEqual(f.h, f.s.tokenHash) || (f.s.prevHash && safeEqual(f.h, f.s.prevHash)))) await this.db.userSession.update({ where: { id: f.s.id }, data: { revokedAt: new Date() } });
    return { ok: true };
  }
  async changePassword(me: AuthUser, d: PasswordDto) {
    const u = await this.db.user.findUniqueOrThrow({ where: { id: me.id } });
    if (!(await verify(u.passwordHash, d.currentPassword))) throw new BadRequestException('Kata sandi lama salah');
    if (d.currentPassword === d.newPassword) throw new BadRequestException('Kata sandi baru harus berbeda');
    await this.db.user.update({ where: { id: me.id }, data: { passwordHash: await hashPassword(d.newPassword), mustChangePassword: false } });
    await this.db.userSession.updateMany({ where: { userId: me.id, id: { not: me.sessionId }, revokedAt: null }, data: { revokedAt: new Date() } });
    await this.audit.log(me, 'PASSWORD_CHANGED', 'user', me.id, me.schoolId);
    return { ok: true };
  }
}

@Controller('auth')
export class AuthController {
  constructor(private auth: AuthService, private db: PrismaService, private audit: AuditService) {}

  @Public() @Throttle({ default: { limit: 60, ttl: 60_000 } }) @HttpCode(200) @Post('login') login(@Body() d: LoginDto) { return this.auth.login(d); }
  @Public() @Throttle({ default: { limit: 120, ttl: 60_000 } }) @HttpCode(200) @Post('refresh') refresh(@Body() d: RefreshDto) { return this.auth.refresh(d.refreshToken); }
  @Public() @Throttle({ default: { limit: 60, ttl: 60_000 } }) @HttpCode(200) @Post('forget') forget(@Body() d: RefreshDto) { return this.auth.forget(d.refreshToken); }
  @AllowUnready() @HttpCode(200) @Post('logout') async logout(@Me() me: AuthUser) {
    await this.db.userSession.update({ where: { id: me.sessionId }, data: { revokedAt: new Date() } });
    return { ok: true };
  }
  @AllowUnready() @Throttle({ default: { limit: 10, ttl: 60_000 } }) @HttpCode(200) @Post('password') password(@Me() me: AuthUser, @Body() d: PasswordDto) { return this.auth.changePassword(me, d); }

  @AllowUnready() @Get('me') async me(@Me() me: AuthUser) {
    const u = await this.db.user.findUniqueOrThrow({
      where: { id: me.id },
      include: { school: true, employee: { include: { position: true, level: true, face: { select: { status: true } } } } },
    });
    const school = u.school ?? (u.role === 'SUPER_ADMIN' ? await this.db.mainSchool() : null);
    return {
      id: u.id, username: u.username, role: u.role, permissions: me.permissions, mustChangePassword: u.mustChangePassword, mfaEnabled: u.mfaEnabled,
      school: school && { id: school.id, name: school.name, timezone: school.timezone },
      employee: u.employee && {
        id: u.employee.id, employeeNo: u.employee.employeeNo, fullName: u.employee.fullName, position: u.employee.position.name, level: u.employee.level.code,
        className: u.employee.className, phone: u.employee.phone, email: u.employee.email, faceStatus: u.employee.face?.status ?? null, approval: u.employee.approval,
      },
    };
  }

  @HttpCode(200) @Post('mfa/setup') async mfaSetup(@Me() me: AuthUser) {
    const u = await this.db.user.findUniqueOrThrow({ where: { id: me.id } });
    if (u.mfaEnabled) throw new BadRequestException('Verifikasi dua langkah sudah aktif');
    const secret = newTotpSecret();
    await this.db.user.update({ where: { id: me.id }, data: { mfaSecret: encryptText(secret) } });
    const label = encodeURIComponent(`NexaPresensi:${me.username}`);
    return { secret, uri: `otpauth://totp/${label}?secret=${secret}&issuer=NexaPresensi` };
  }
  @Throttle({ default: { limit: 10, ttl: 60_000 } }) @HttpCode(200) @Post('mfa/enable') async mfaEnable(@Me() me: AuthUser, @Body() d: CodeDto) {
    const u = await this.db.user.findUniqueOrThrow({ where: { id: me.id } });
    if (u.mfaEnabled || !u.mfaSecret) throw new BadRequestException('Mulai penyiapan terlebih dahulu');
    const step = checkTotp(decryptText(u.mfaSecret), d.code);
    if (!step) throw new BadRequestException('Kode salah');
    await this.db.user.update({ where: { id: me.id }, data: { mfaEnabled: true, mfaLastStep: step } });
    await this.audit.log(me, 'MFA_ENABLED', 'user', me.id, me.schoolId);
    return { ok: true };
  }
}
