import { Controller, Get, Injectable, Query } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { AuthUser, Me, Perm, scopeSchool } from '../../common/auth';
import { PageQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';

@Injectable()
export class AuditService {
  constructor(private db: PrismaService) {}
  log(user: { id: string; username: string } | null, action: string, entity: string, entityId?: string | null, schoolId?: string | null, detail?: object) {
    return this.db.auditLog.create({
      data: { userId: user?.id, username: user?.username, action, entity, entityId, schoolId, detail: detail as Prisma.InputJsonValue },
    });
  }
}

@Controller('audit-logs')
export class AuditController {
  constructor(private db: PrismaService) {}
  @Get() @Perm('audit.view')
  list(@Me() me: AuthUser, @Query() q: PageQuery) {
    return this.db.auditLog.findMany({ where: { schoolId: scopeSchool(me, q.schoolId) }, orderBy: { at: 'desc' }, take: 50, skip: (q.page - 1) * 50 });
  }
}
