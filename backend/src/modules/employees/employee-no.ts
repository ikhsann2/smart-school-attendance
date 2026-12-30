import { Prisma } from '@prisma/client';

/**
 * ID karyawan dibuat sistem: jenjang + nomor urut, misalnya SD-0007. Nomor diambil dari sequence PostgreSQL,
 * jadi dua pendaftaran bersamaan tidak mungkin mendapat nomor yang sama dan nomor lama tidak dipakai ulang.
 */
export async function nextEmployeeNo(tx: Prisma.TransactionClient, schoolId: string) {
  const { level } = await tx.school.findUniqueOrThrow({ where: { id: schoolId }, include: { level: true } });
  for (;;) {
    const [{ n }] = await tx.$queryRaw<{ n: number }[]>`SELECT nextval(pg_get_serial_sequence('employees', 'seq'))::int AS n`;
    const employeeNo = `${level.code}-${String(n).padStart(4, '0')}`;
    // ID lama yang dulu diketik manual bisa kebetulan sama; lewati.
    if (!(await tx.user.findUnique({ where: { username: employeeNo.toLowerCase() } }))) return { seq: n, employeeNo, username: employeeNo.toLowerCase() };
  }
}
