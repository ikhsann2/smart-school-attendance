import { Injectable, OnModuleDestroy } from '@nestjs/common';
import { PrismaPg } from '@prisma/adapter-pg';
import { PrismaClient } from '@prisma/client';

@Injectable()
export class PrismaService extends PrismaClient implements OnModuleDestroy {
  constructor() {
    // Sesi database selalu UTC, apa pun zona waktu bawaan servernya.
    super({ adapter: new PrismaPg({ connectionString: process.env.DATABASE_URL, options: '-c timezone=UTC' }) });
  }
  /** Satu-satunya sekolah di aplikasi ini; dibuat oleh seed. */
  mainSchool() { return this.school.findFirstOrThrow({ where: { deletedAt: null }, orderBy: { createdAt: 'asc' } }); }
  async onModuleDestroy() { await this.$disconnect(); }
}
