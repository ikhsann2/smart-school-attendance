import { BadRequestException, Body, ConflictException, Controller, Delete, Get, HttpCode, NotFoundException, Param, ParseUUIDPipe, Post, Query, UploadedFiles, UseInterceptors } from '@nestjs/common';
import { FilesInterceptor } from '@nestjs/platform-express';
import { Throttle } from '@nestjs/throttler';
import { ApiConsumes } from '@nestjs/swagger';
import { Equals, IsBoolean } from 'class-validator';
import { assertSchool, AuthUser, Me, Perm, scopeSchool, selfEmployee } from '../../common/auth';
import { decryptText, encryptText, sha256 } from '../../common/crypto';
import { SchoolQuery } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { AuditService } from '../audit/audit';
import { NotificationService } from '../notifications/notifications';
import { bestDistance, Challenge, checkChallenges, distance, FaceEngine, FaceReading, matchThreshold, MODEL_VERSION } from './face-engine';

export const CONSENT_VERSION = '2026-12';
export const frameUpload = FilesInterceptor('frames', 5, { limits: { fileSize: 5 * 1024 * 1024, files: 5 } });
const ENROLL: Challenge[] = ['TURN_LEFT', 'TURN_RIGHT', 'SMILE'];

class EnrollDto { @Equals('true', { message: 'Persetujuan pemrosesan data wajah wajib diberikan' }) consent: string; }
class ReviewDto { @IsBoolean() approve: boolean; }

export async function readFrames(engine: FaceEngine, files: Express.Multer.File[] | undefined, count: number): Promise<FaceReading[]> {
  if (files?.length !== count) throw new BadRequestException(`Dibutuhkan ${count} foto`);
  if (new Set(files.map((f) => sha256(f.buffer))).size !== count) throw new BadRequestException('Setiap foto harus diambil langsung, tidak boleh sama');
  const out: FaceReading[] = [];
  for (const f of files) out.push(await engine.read(f.buffer));
  return out;
}

@Controller('faces')
export class FaceController {
  constructor(private db: PrismaService, private engine: FaceEngine, private audit: AuditService, private notif: NotificationService) {}

  /** Urutan foto: lurus, toleh kiri, toleh kanan, senyum. Foto hanya diproses di memori dan tidak disimpan. */
  @Post('enroll') @Throttle({ default: { limit: 6, ttl: 60_000 } }) @ApiConsumes('multipart/form-data') @UseInterceptors(frameUpload)
  async enroll(@Me() me: AuthUser, @Body() _d: EnrollDto, @UploadedFiles() files: Express.Multer.File[]) {
    const employeeId = selfEmployee(me, true);
    const cur = await this.db.employeeFace.findUnique({ where: { employeeId } });
    if (cur?.status === 'APPROVED') throw new ConflictException('Wajah sudah terdaftar. Minta admin mengatur ulang bila perlu');
    const [front, ...rest] = await readFrames(this.engine, files, 4);
    const bad = checkChallenges(front, rest, ENROLL);
    if (bad) throw new BadRequestException(bad);
    if (rest.some((r) => distance(front.descriptor, r.descriptor) > 0.55)) throw new BadRequestException('Foto tidak konsisten. Ulangi oleh orang yang sama');

    const others = await this.db.employeeFace.findMany({ where: { employeeId: { not: employeeId }, status: { not: 'REJECTED' } } });
    if (others.some((o) => bestDistance(front.descriptor, JSON.parse(decryptText(o.template))) < matchThreshold() - 0.05)) {
      await this.audit.log(me, 'FACE_DUPLICATE', 'employee_face', employeeId, me.schoolId);
      throw new ConflictException('Wajah ini mirip dengan akun lain. Hubungi admin untuk pemeriksaan');
    }
    const data = {
      template: encryptText(JSON.stringify([front, rest[2]].map((r) => r.descriptor))), modelVersion: MODEL_VERSION, samples: 4,
      status: 'PENDING' as const, consentAt: new Date(), consentVersion: CONSENT_VERSION, reviewedBy: null,
    };
    await this.db.employeeFace.upsert({ where: { employeeId }, create: { employeeId, ...data }, update: data });
    await this.audit.log(me, 'FACE_ENROLLED', 'employee_face', employeeId, me.schoolId);
    if (me.schoolId) await this.notif.send(await this.notif.holders(me.schoolId, 'employee.manage'), { title: 'Pendaftaran wajah', body: `${me.username} menunggu verifikasi`, kind: 'FACE' });
    return { status: 'PENDING' };
  }

  /** Hak hapus: karyawan dapat menarik persetujuan kapan saja. */
  @Delete('me') async withdraw(@Me() me: AuthUser) {
    const employeeId = selfEmployee(me, true);
    await this.db.employeeFace.deleteMany({ where: { employeeId } });
    await this.audit.log(me, 'FACE_WITHDRAWN', 'employee_face', employeeId, me.schoolId);
    return { ok: true };
  }

  @Get('pending') @Perm('employee.manage') pending(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    return this.db.employeeFace.findMany({
      where: { status: 'PENDING', employee: { schoolId: scopeSchool(me, q.schoolId), approval: 'APPROVED' } },
      select: { employeeId: true, createdAt: true, samples: true, employee: { select: { fullName: true, employeeNo: true } } },
    });
  }
  @Post(':employeeId/review') @HttpCode(200) @Perm('employee.manage') async review(@Me() me: AuthUser, @Param('employeeId', ParseUUIDPipe) id: string, @Body() d: ReviewDto) {
    const e = await this.owned(me, id);
    const status = d.approve ? 'APPROVED' : 'REJECTED';
    await this.db.employeeFace.update({ where: { employeeId: id }, data: { status, reviewedBy: me.id } });
    await this.audit.log(me, `FACE_${status}`, 'employee_face', id, e.schoolId);
    await this.notif.send([e.userId], { title: 'Pendaftaran wajah', body: d.approve ? 'Wajah Anda disetujui. Absensi sudah bisa digunakan' : 'Pendaftaran wajah ditolak. Silakan daftar ulang', kind: 'FACE' });
    return { status };
  }
  @Delete(':employeeId') @Perm('employee.manage') async reset(@Me() me: AuthUser, @Param('employeeId', ParseUUIDPipe) id: string) {
    const e = await this.owned(me, id);
    await this.db.employeeFace.delete({ where: { employeeId: id } });
    await this.audit.log(me, 'FACE_RESET', 'employee_face', id, e.schoolId);
    return { ok: true };
  }
  private async owned(me: AuthUser, id: string) {
    const e = await this.db.employee.findFirst({ where: { id, face: { isNot: null } } });
    if (!e) throw new NotFoundException('Belum ada pendaftaran wajah');
    assertSchool(me, e.schoolId);
    if (e.approval !== 'APPROVED') throw new BadRequestException('Setujui pendaftaran akunnya terlebih dahulu');
    if (e.userId === me.id) throw new BadRequestException('Tidak dapat memverifikasi wajah sendiri');
    return e;
  }
}
