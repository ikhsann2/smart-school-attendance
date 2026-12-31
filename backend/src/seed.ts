import './secrets';
import { PrismaPg } from '@prisma/adapter-pg';
import { PrismaClient, PositionKind, Role } from '@prisma/client';
import { newSchoolCode, randomToken } from './common/crypto';
import { LEVELS } from './common/levels';
import { DEFAULT_PERMISSIONS } from './common/permissions';
import { hashPassword } from './modules/auth/auth';

/** Data awal yang aman dijalankan berulang: tidak menimpa yang sudah ada. */
export async function seed(db: PrismaClient) {
  for (const [code, name] of LEVELS) {
    await db.schoolLevel.upsert({ where: { code }, update: {}, create: { code, name } });
  }
  if (!(await db.school.count({ where: { deletedAt: null } }))) {
    await db.school.create({ data: { name: 'Sekolah Saya', registrationCode: newSchoolCode(), methods: { create: { mode: 'EITHER' } } } });
  }
  const positions: [string, PositionKind][] = [
    ['Kepala Sekolah', 'PRINCIPAL'], ['Guru', 'TEACHER'], ['Wali Kelas', 'HOMEROOM'], ['Tata Usaha', 'STAFF'], ['Operator Sekolah', 'STAFF'], ['Bendahara', 'STAFF'],
    ['Administrasi', 'STAFF'], ['Petugas Kebersihan', 'STAFF'], ['Petugas Keamanan', 'STAFF'], ['Staff Lainnya', 'STAFF'],
  ];
  for (const [name, kind] of positions) await db.position.upsert({ where: { name }, update: {}, create: { name, kind } });
  for (const name of ['Akademik', 'Administrasi', 'Operasional']) await db.department.upsert({ where: { name }, update: {}, create: { name } });
  if (!(await db.rolePermission.count())) {
    await db.rolePermission.createMany({ data: Object.entries(DEFAULT_PERMISSIONS).flatMap(([role, ps]) => ps.map((permission) => ({ role: role as Role, permission }))) });
  }
  if (!(await db.user.count({ where: { role: 'SUPER_ADMIN' } }))) {
    const username = (process.env.SEED_ADMIN_USERNAME ?? 'superadmin').toLowerCase(), password = process.env.SEED_ADMIN_PASSWORD || randomToken(12);
    await db.user.create({ data: { username, role: 'SUPER_ADMIN', passwordHash: await hashPassword(password), mustChangePassword: true } });
    console.log(`Super Admin dibuat. ID: ${username}${process.env.SEED_ADMIN_PASSWORD ? ' (kata sandi dari SEED_ADMIN_PASSWORD)' : `, kata sandi sementara: ${password}`}`);
  }
}
if (require.main === module) {
  const db = new PrismaClient({ adapter: new PrismaPg({ connectionString: process.env.DATABASE_URL, options: '-c timezone=UTC' }) });
  seed(db).then(() => db.$disconnect()).catch((e) => { console.error(e); process.exit(1); });
}
