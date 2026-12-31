import { Controller, Get, Injectable, Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { JwtModule } from '@nestjs/jwt';
import { ScheduleModule } from '@nestjs/schedule';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { AuthGuard, Public, SessionReader } from './common/auth';
import { sha256 } from './common/crypto';
import { PrismaService } from './common/prisma.service';
import { AiController, ReminderJob } from './modules/ai/ai';
import { AttendanceController } from './modules/attendance/attendance';
import { AttendanceService } from './modules/attendance/attendance.service';
import { AuditController, AuditService } from './modules/audit/audit';
import { AuthController, AuthService } from './modules/auth/auth';
import { EmployeesController } from './modules/employees/employees';
import { FaceController } from './modules/face/face';
import { FaceEngine } from './modules/face/face-engine';
import { LeaveController } from './modules/leave/leave';
import { NotificationController, NotificationService } from './modules/notifications/notifications';
import { OrganizationController } from './modules/organization/organization';
import { PayReportController } from './modules/payroll/pay-report';
import { PayrollController } from './modules/payroll/payroll';
import { RecapService } from './modules/reports/recap';
import { RegistrationController, RegisterController } from './modules/employees/registration';
import { ReportsController } from './modules/reports/reports';
import { SchedulesController } from './modules/schedules/schedules';
import { RealtimeGateway } from './websocket/realtime.gateway';

/** Satu sekolah sering berbagi satu IP, jadi batas dihitung per sesi. Login dan refresh tetap per IP. */
@Injectable()
class SessionThrottlerGuard extends ThrottlerGuard {
  protected async getTracker(req: { ip: string; path: string; headers: Record<string, string | undefined> }) {
    const a = req.headers.authorization;
    return a && !/\/auth\/(login|refresh|forget|register)(\/|$)/i.test(req.path) ? sha256(a) : req.ip;
  }
}

@Controller()
class HealthController {
  constructor(private db: PrismaService) {}
  @Public() @Get('health') async health() { await this.db.$queryRaw`SELECT 1`; return { status: 'ok', app: 'smart-school-attendance' }; }
}

@Module({
  imports: [
    JwtModule.registerAsync({
      useFactory: () => {
        const secret = process.env.JWT_SECRET;
        if (!secret || secret.length < 32) throw new Error('JWT_SECRET wajib diisi, minimal 32 karakter acak');
        return { secret };
      },
    }),
    ScheduleModule.forRoot(),
    ThrottlerModule.forRoot([{ ttl: 60_000, limit: 240 }]),
  ],
  controllers: [
    HealthController, AuthController, OrganizationController, EmployeesController, RegisterController, RegistrationController, FaceController, SchedulesController, AttendanceController,
    LeaveController, ReportsController, PayReportController, PayrollController, AiController, NotificationController, AuditController,
  ],
  providers: [
    PrismaService, SessionReader, AuthService, AuditService, NotificationService, AttendanceService, FaceEngine, RecapService, RealtimeGateway, ReminderJob,
    { provide: APP_GUARD, useClass: SessionThrottlerGuard }, { provide: APP_GUARD, useClass: AuthGuard },
  ],
})
export class AppModule {}
