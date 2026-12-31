import { BadRequestException, ConflictException, ForbiddenException, HttpException, HttpStatus, Injectable, NotFoundException } from '@nestjs/common';
import { AttType, MethodMode } from '@prisma/client';
import { randomInt, randomUUID } from 'crypto';
import { AuthUser, selfEmployee } from '../../common/auth';
import { decryptText, signQr, verifyQr } from '../../common/crypto';
import { PrismaService } from '../../common/prisma.service';
import { addDays, dbDate, haversineM, isoDate, localDate, localTime } from '../../common/time';
import { RealtimeGateway } from '../../websocket/realtime.gateway';
import { bestDistance, Challenge, checkChallenges, FaceEngine, matchThreshold } from '../face/face-engine';
import { readFrames } from '../face/face';
import { NotificationService } from '../notifications/notifications';
import { bounds, computeTimes, resolveSchedule, windowError } from '../schedules/rules';

export const QR_ROTATE_MS = 5000;
/** Toleransi pengiriman jaringan setelah QR berganti. */
export const QR_GRACE_MS = 3000;
export interface StartInput { type: AttType; latitude?: number; longitude?: number; accuracyM?: number; isMocked?: boolean; qrToken?: string; }

@Injectable()
export class AttendanceService {
  constructor(private db: PrismaService, private engine: FaceEngine, private rt: RealtimeGateway, private notif: NotificationService) {}
  now() { return new Date(); }

  // ---------- QR dinamis ----------
  async issueQr(me: AuthUser, schoolId: string, locationId: string, type: AttType) {
    if (!(await this.db.attendanceLocation.findFirst({ where: { id: locationId, schoolId, active: true } }))) throw new NotFoundException('Lokasi tidak ditemukan');
    const jti = randomUUID(), exp = this.now().getTime() + QR_ROTATE_MS;
    await this.db.qrToken.create({ data: { jti, schoolId, locationId, type, issuedBy: me.id, expiresAt: new Date(exp + QR_GRACE_MS) } });
    return { token: signQr(jti), expiresAt: new Date(exp), rotateMs: QR_ROTATE_MS };
  }
  private async redeemQr(token: string, type: AttType, employeeId: string, schoolId: string) {
    const jti = verifyQr(token);
    if (!jti) throw new BadRequestException('QR Code tidak sah');
    const row = await this.db.qrToken.findUnique({ where: { jti } });
    if (row && row.schoolId !== schoolId) throw new ForbiddenException('QR Code milik sekolah lain');
    if (row && row.type !== type) throw new BadRequestException(`QR Code ini untuk absen ${row.type === 'CHECK_IN' ? 'masuk' : 'pulang'}`);
    if (!row || row.expiresAt < this.now()) throw new BadRequestException('QR Code sudah kedaluwarsa. Pindai yang terbaru');
    const r = await this.db.qrRedemption.createMany({ data: [{ jti, employeeId }], skipDuplicates: true });
    if (!r.count) throw new ConflictException('QR Code sudah Anda pakai. Pindai yang terbaru');
  }

  // ---------- Langkah 1: jadwal, lokasi/QR ----------
  private async context(employeeId: string) {
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: employeeId }, include: { school: true, position: true, face: true, user: true } });
    if (!e.active || !e.school.active) throw new ForbiddenException('Akun tidak aktif');
    const schedules = await this.db.workSchedule.findMany({ where: { schoolId: e.schoolId } });
    return { e, schedules, tz: e.school.timezone };
  }
  async methodFor(schoolId: string, positionId: string): Promise<MethodMode> {
    const m = await this.db.attendanceMethod.findMany({ where: { schoolId, OR: [{ positionId }, { positionId: null }] } });
    return (m.find((x) => x.positionId) ?? m[0])?.mode ?? 'EITHER';
  }

  /** Tanggal kerja yang dimaksud; untuk pulang, shift yang melewati tengah malam ikut diperiksa. */
  private async target(ctx: Awaited<ReturnType<AttendanceService['context']>>, type: AttType) {
    const { e, schedules, tz } = ctx, now = this.now(), today = localDate(now, tz);
    const rec = (d: string) => this.db.attendanceRecord.findUnique({ where: { employeeId_date: { employeeId: e.id, date: dbDate(d) } } });
    if (type === 'CHECK_OUT') {
      const y = addDays(today, -1), ys = resolveSchedule(schedules, e, y), yr = await rec(y);
      if (yr?.checkInAt && !yr.checkOutAt && ys && ys.endTime <= ys.startTime && !windowError(ys, y, tz, type, now)) return { date: y, sched: ys, record: yr };
    }
    const sched = resolveSchedule(schedules, e, today), record = await rec(today);
    if (type === 'CHECK_IN' && !record?.checkInAt) {
      const l = await this.leaveOn(e.id, today);
      if (l) throw new ForbiddenException(`Anda ${l.type === 'SICK' ? 'sakit' : 'izin'} hari ini, jadi absen ditutup`);
    }
    if (!sched || sched.isHoliday) throw new BadRequestException('Tidak ada jadwal kerja hari ini');
    const err = windowError(sched, today, tz, type, now);
    if (err) throw new BadRequestException(err);
    if (type === 'CHECK_IN' && record?.checkInAt) throw new ConflictException('Anda sudah absen masuk hari ini');
    if (type === 'CHECK_OUT') {
      if (!record?.checkInAt) throw new BadRequestException('Anda belum absen masuk hari ini');
      if (record.checkOutAt) throw new ConflictException('Anda sudah absen pulang hari ini');
    }
    return { date: today, sched, record };
  }

  /** Sakit atau izin sehari penuh pada tanggal itu, termasuk yang masih menunggu keputusan. Izin per jam tidak menutup absen. */
  leaveOn(employeeId: string, date: string) {
    return this.db.leaveRequest.findFirst({
      where: { employeeId, status: { in: ['PENDING', 'APPROVED'] }, startTime: null, startDate: { lte: dbDate(date) }, endDate: { gte: dbDate(date) } }, orderBy: { status: 'desc' },
    });
  }

  async start(me: AuthUser, d: StartInput) {
    const ctx = await this.context(selfEmployee(me)), { e } = ctx;
    if (e.face?.status !== 'APPROVED') throw new ForbiddenException(e.face ? 'Pendaftaran wajah belum disetujui admin' : 'Daftarkan wajah terlebih dahulu');
    await this.target(ctx, d.type);

    const mode = await this.methodFor(e.schoolId, e.positionId);
    const hasGps = d.latitude != null && d.longitude != null;
    if (mode === 'GPS' && !hasGps) throw new BadRequestException('Sekolah mewajibkan absensi GPS');
    if (mode === 'QR' && !d.qrToken) throw new BadRequestException('Sekolah mewajibkan absensi QR Code');
    if (mode === 'BOTH' && !(hasGps && d.qrToken)) throw new BadRequestException('Sekolah mewajibkan GPS dan QR Code');
    if (!hasGps && !d.qrToken) throw new BadRequestException('Pilih GPS atau QR Code');

    const flags: string[] = [];
    let distanceM: number | null = null;
    if (hasGps && (mode !== 'QR')) {
      const locs = await this.db.attendanceLocation.findMany({ where: { schoolId: e.schoolId, active: true } });
      if (!locs.length) throw new BadRequestException('Lokasi absensi belum diatur admin');
      if ((d.accuracyM ?? 999) > 100) throw new BadRequestException('Sinyal GPS lemah. Pindah ke tempat terbuka lalu coba lagi');
      const near = locs.map((l) => ({ l, m: haversineM(d.latitude!, d.longitude!, l.latitude, l.longitude) })).sort((a, b) => a.m - a.l.radiusM - (b.m - b.l.radiusM))[0];
      distanceM = Math.round(near.m);
      if (near.m > near.l.radiusM) throw new ForbiddenException(`Anda berada ${distanceM} m dari ${near.l.name}. Batasnya ${near.l.radiusM} m`);
      if (d.isMocked) flags.push('MOCK_LOCATION');
    }
    const since = new Date(this.now().getTime() - 12 * 3600_000);
    if ((await this.db.attendanceSession.count({ where: { employeeId: e.id, failReason: { not: null }, createdAt: { gte: since } } })) >= 5) flags.push('REPEATED_ATTEMPTS');
    if (d.qrToken) await this.redeemQr(d.qrToken, d.type, e.id, e.schoolId);

    const pool: Challenge[] = ['TURN_LEFT', 'TURN_RIGHT', 'SMILE'];
    pool.splice(randomInt(3), 1);
    if (randomInt(2)) pool.reverse();
    const s = await this.db.attendanceSession.create({
      data: {
        employeeId: e.id, type: d.type, method: [hasGps && mode !== 'QR' && 'GPS', d.qrToken && 'QR'].filter(Boolean).join('+'), challenges: pool,
        latitude: hasGps ? d.latitude : null, longitude: hasGps ? d.longitude : null, accuracyM: d.accuracyM, distanceM, flags,
        expiresAt: new Date(this.now().getTime() + 3 * 60_000),
      },
    });
    return { sessionId: s.id, challenges: pool, expiresAt: s.expiresAt, distanceM };
  }

  // ---------- Langkah 2: wajah + liveness, lalu simpan ----------
  async complete(me: AuthUser, sessionId: string, files: Express.Multer.File[]) {
    const ctx = await this.context(selfEmployee(me)), { e, tz } = ctx;
    const s = await this.db.attendanceSession.findFirst({ where: { id: sessionId, employeeId: e.id } });
    if (!s || s.usedAt || s.expiresAt < this.now()) throw new BadRequestException('Sesi absensi berakhir. Mulai lagi');
    const claimed = await this.db.attendanceSession.updateMany({ where: { id: s.id, usedAt: null, attempts: { lt: 3 } }, data: { attempts: { increment: 1 } } });
    if (!claimed.count) throw new HttpException('Terlalu banyak percobaan. Mulai lagi', HttpStatus.TOO_MANY_REQUESTS);
    const reject = async (reason: string, msg: string): Promise<never> => {
      await this.db.attendanceSession.update({ where: { id: s.id }, data: { failReason: reason } });
      throw new BadRequestException(msg);
    };
    if (e.face?.status !== 'APPROVED') throw new ForbiddenException('Wajah belum terdaftar');
    const [front, ...rest] = await readFrames(this.engine, files, 1 + s.challenges.length);
    const live = checkChallenges(front, rest, s.challenges as Challenge[]);
    if (live) await reject('LIVENESS', live);
    const templates: number[][] = JSON.parse(decryptText(e.face.template));
    const dist = bestDistance(front.descriptor, templates), max = matchThreshold();
    if (dist > max || rest.some((r) => bestDistance(r.descriptor, templates) > max + 0.13)) await reject('FACE_MISMATCH', 'Wajah tidak cocok dengan data terdaftar');

    const now = this.now(), { date, sched } = await this.target(ctx, s.type), b = bounds(sched, date, tz);
    const score = Math.round((1 - dist) * 1000) / 1000;
    const record = await this.db.$transaction(async (tx) => {
      const used = await tx.attendanceSession.updateMany({ where: { id: s.id, usedAt: null }, data: { usedAt: now } });
      if (!used.count) throw new ConflictException('Sesi absensi sudah dipakai');
      const review = s.flags.length ? { review: 'NEEDS_REVIEW' as const } : {};
      if (s.type === 'CHECK_IN') {
        const base = { checkInAt: now, checkOutAt: null, scheduledStart: b.start, scheduledEnd: b.end, breakMin: sched.breakMin, toleranceMin: sched.lateToleranceMin };
        return tx.attendanceRecord.create({
          data: { employeeId: e.id, schoolId: e.schoolId, date: dbDate(date), ...base, ...computeTimes(base), methodIn: s.method, distanceInM: s.distanceM, faceScoreIn: score, flags: s.flags, ...review },
        });
      }
      const old = await tx.attendanceRecord.findUniqueOrThrow({ where: { employeeId_date: { employeeId: e.id, date: dbDate(date) } } });
      const c = computeTimes({ ...old, checkOutAt: now });
      const flags = [...new Set([...old.flags, ...s.flags, ...(c.extraMin >= 120 ? ['UNUSUAL_CHECKOUT'] : [])])];
      const done = await tx.attendanceRecord.updateMany({
        where: { id: old.id, checkOutAt: null },
        data: { checkOutAt: now, workedMin: c.workedMin, extraMin: c.extraMin, methodOut: s.method, distanceOutM: s.distanceM, faceScoreOut: score, flags, ...review },
      });
      if (!done.count) throw new ConflictException('Anda sudah absen pulang hari ini');
      return tx.attendanceRecord.findUniqueOrThrow({ where: { id: old.id } });
    }).catch((err) => { throw err?.code === 'P2002' ? new ConflictException('Anda sudah absen masuk hari ini') : err; });

    this.rt.toSchool(e.schoolId, 'attendance', {
      employeeId: e.id, fullName: e.fullName, employeeNo: e.employeeNo, position: e.position.name, schoolId: e.schoolId,
      type: s.type, status: record.status, time: localTime(now, tz), review: record.review,
    });
    if (record.review === 'NEEDS_REVIEW' || record.flags.includes('UNUSUAL_CHECKOUT')) {
      await this.notif.send(await this.notif.holders(e.schoolId, 'attendance.review'), { title: 'Absensi perlu diperiksa', body: `${e.fullName}: ${record.flags.join(', ')}`, kind: 'REVIEW', dedupe: `review:${record.id}:${s.type}` });
    }
    return { type: s.type, status: record.status, time: localTime(now, tz), lateMin: record.lateMin, review: record.review };
  }

  async today(me: AuthUser) {
    const { e, schedules, tz } = await this.context(selfEmployee(me, true));
    const date = localDate(this.now(), tz), s = resolveSchedule(schedules, e, date);
    const [r, l] = await Promise.all([this.db.attendanceRecord.findUnique({ where: { employeeId_date: { employeeId: e.id, date: dbDate(date) } } }), this.leaveOn(e.id, date)]);
    return {
      leave: l && { type: l.type, status: l.status, endDate: isoDate(l.endDate) },
      date, serverTime: this.now(), schedule: s && !s.isHoliday ? { name: s.name, startTime: s.startTime, endTime: s.endTime } : null,
      method: await this.methodFor(e.schoolId, e.positionId), faceStatus: e.face?.status ?? null, approval: e.approval,
      record: r && { status: r.status, checkIn: localTime(r.checkInAt, tz), checkOut: localTime(r.checkOutAt, tz), review: r.review, lateMin: r.lateMin },
    };
  }
  async history(me: AuthUser, page: number) {
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: selfEmployee(me) }, include: { school: true } });
    const rows = await this.db.attendanceRecord.findMany({ where: { employeeId: e.id }, orderBy: { date: 'desc' }, take: 31, skip: (page - 1) * 31 });
    return rows.map((r) => ({
      date: isoDate(r.date), status: r.status, checkIn: localTime(r.checkInAt, e.school.timezone), checkOut: localTime(r.checkOutAt, e.school.timezone),
      workedMin: r.workedMin, lateMin: r.lateMin, overtimeApprovedMin: r.overtimeApprovedMin, review: r.review, note: r.note,
    }));
  }
}
