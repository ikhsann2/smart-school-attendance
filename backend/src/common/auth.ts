import {
  applyDecorators, CanActivate, createParamDecorator, ExecutionContext, ForbiddenException, Injectable, SetMetadata, UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { ApiBearerAuth } from '@nestjs/swagger';
import { Role } from '@prisma/client';
import { PrismaService } from './prisma.service';
import { Permission } from './permissions';

export interface AuthUser {
  id: string; username: string; role: Role; schoolId: string | null; employeeId: string | null;
  sessionId: string; pending: boolean; mustChangePassword: boolean; permissions: string[];
}
export const Public = () => SetMetadata('public', true);
export const Perm = (...p: Permission[]) => applyDecorators(SetMetadata('perm', p), ApiBearerAuth());
export const AllowUnready = () => SetMetadata('unready', true);
export const Me = createParamDecorator((_: unknown, c: ExecutionContext) => c.switchToHttp().getRequest().user as AuthUser);

@Injectable()
export class SessionReader {
  constructor(private jwt: JwtService, private db: PrismaService) {}
  /** Memeriksa token, sesi, dan akun langsung ke database agar pencabutan akses berlaku seketika. */
  async read(token: string): Promise<AuthUser> {
    let p: { sub: string; sid: string };
    try { p = await this.jwt.verifyAsync(token, { algorithms: ['HS256'] }); } catch { throw new UnauthorizedException('Sesi berakhir'); }
    const s = await this.db.userSession.findUnique({ where: { id: p.sid ?? '' }, include: { user: { include: { employee: true } } } });
    if (!s || s.userId !== p.sub || s.revokedAt || s.expiresAt < new Date() || !s.user.active) throw new UnauthorizedException('Sesi berakhir');
    const perms = await this.db.rolePermission.findMany({ where: { role: s.user.role } });
    const u = s.user;
    return {
      id: u.id, username: u.username, role: u.role, schoolId: u.schoolId, employeeId: u.employee?.active ? u.employee.id : null,
      sessionId: s.id, pending: u.employee?.approval === 'PENDING', mustChangePassword: u.mustChangePassword, permissions: perms.map((x) => x.permission),
    };
  }
}

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private reflector: Reflector, private sessions: SessionReader) {}
  async canActivate(ctx: ExecutionContext) {
    const get = <T>(k: string) => this.reflector.getAllAndOverride<T>(k, [ctx.getHandler(), ctx.getClass()]);
    if (get('public')) return true;
    const req = ctx.switchToHttp().getRequest();
    const [kind, token] = (req.headers.authorization ?? '').split(' ');
    if (kind !== 'Bearer' || !token) throw new UnauthorizedException('Silakan masuk');
    const user = await this.sessions.read(token);
    req.user = user;
    if (user.mustChangePassword && !get('unready')) throw new ForbiddenException('Ganti kata sandi awal terlebih dahulu');
    const need = get<string[]>('perm');
    if (need && !need.every((p) => user.permissions.includes(p))) throw new ForbiddenException('Anda tidak memiliki hak akses');
    return true;
  }
}

/** Isolasi data: selain Super Admin selalu terkunci pada sekolahnya sendiri. */
export function scopeSchool(user: AuthUser, requested?: string | null): string | undefined {
  if (user.role === 'SUPER_ADMIN') return requested || undefined;
  if (!user.schoolId) throw new ForbiddenException('Akun belum terhubung ke sekolah');
  if (requested && requested !== user.schoolId) throw new ForbiddenException('Data sekolah lain tidak dapat diakses');
  return user.schoolId;
}
export function assertSchool(user: AuthUser, schoolId: string) { scopeSchool(user, schoolId); }
/** allowPending hanya untuk langkah pendaftaran sendiri, sebelum admin menyetujui akun. */
export function selfEmployee(user: AuthUser, allowPending = false): string {
  if (!user.employeeId) throw new ForbiddenException('Akun ini bukan akun karyawan aktif');
  if (user.pending && !allowPending) throw new ForbiddenException('Akun Anda masih menunggu persetujuan admin');
  return user.employeeId;
}
