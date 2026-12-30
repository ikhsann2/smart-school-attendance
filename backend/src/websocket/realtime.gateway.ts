import { OnGatewayConnection, WebSocketGateway, WebSocketServer } from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';
import { SessionReader } from '../common/auth';

@WebSocketGateway({ cors: { origin: process.env.CORS_ORIGIN?.split(',') ?? false } })
export class RealtimeGateway implements OnGatewayConnection {
  @WebSocketServer() server: Server;
  constructor(private sessions: SessionReader) {}

  async handleConnection(socket: Socket) {
    try {
      const u = await this.sessions.read(String(socket.handshake.auth?.token ?? ''));
      await socket.join(`user:${u.id}`);
      if (u.permissions.includes('attendance.view')) await socket.join(u.role === 'SUPER_ADMIN' ? 'all' : `school:${u.schoolId}`);
      socket.emit('ready');
      // Token akses berumur 15 menit; klien menyambung ulang dengan token baru.
      setTimeout(() => socket.disconnect(true), 15 * 60_000).unref();
    } catch { socket.disconnect(true); }
  }
  toSchool(schoolId: string, event: string, data: unknown) { this.server?.to([`school:${schoolId}`, 'all']).emit(event, data); }
  toUser(userId: string, event: string, data: unknown) { this.server?.to(`user:${userId}`).emit(event, data); }
}
