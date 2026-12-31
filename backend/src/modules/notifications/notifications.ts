import { Controller, Get, Injectable, Param, ParseUUIDPipe, Post } from '@nestjs/common';
import { AuthUser, Me } from '../../common/auth';
import { PrismaService } from '../../common/prisma.service';
import { RealtimeGateway } from '../../websocket/realtime.gateway';

@Injectable()
export class NotificationService {
  constructor(private db: PrismaService, private rt: RealtimeGateway) {}
  async send(userIds: string[], n: { title: string; body: string; kind: string; dedupe?: string }) {
    for (const userId of new Set(userIds)) {
      const r = await this.db.notification.createMany({
        data: [{ userId, title: n.title, body: n.body, kind: n.kind, dedupeKey: n.dedupe ? `${n.dedupe}:${userId}` : null }], skipDuplicates: true,
      });
      if (r.count) this.rt.toUser(userId, 'notification', { title: n.title, body: n.body, kind: n.kind });
    }
  }
  /** Pengguna di sekolah ini yang memegang izin tertentu, termasuk Super Admin. */
  async holders(schoolId: string, permission: string) {
    const roles = await this.db.rolePermission.findMany({ where: { permission, role: { not: 'SUPER_ADMIN' } } });
    return (await this.db.user.findMany({ where: { active: true, OR: [{ schoolId, role: { in: roles.map((r) => r.role) } }, { role: 'SUPER_ADMIN' }] }, select: { id: true } })).map((u) => u.id);
  }
}

@Controller('notifications')
export class NotificationController {
  constructor(private db: PrismaService) {}
  @Get() list(@Me() me: AuthUser) {
    return this.db.notification.findMany({ where: { userId: me.id }, orderBy: { createdAt: 'desc' }, take: 50 });
  }
  @Post('read-all') async readAll(@Me() me: AuthUser) {
    return this.db.notification.updateMany({ where: { userId: me.id, readAt: null }, data: { readAt: new Date() } });
  }
  @Post(':id/read') async read(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string) {
    return this.db.notification.updateMany({ where: { id, userId: me.id }, data: { readAt: new Date() } });
  }
}
