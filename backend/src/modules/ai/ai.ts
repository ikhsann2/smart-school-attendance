import { Body, Controller, Get, HttpCode, Injectable, Logger, Post, Query } from '@nestjs/common';
import { Cron } from '@nestjs/schedule';
import { Throttle } from '@nestjs/throttler';
import { Prisma } from '@prisma/client';
import { IsOptional, IsString, IsUUID, MaxLength, MinLength } from 'class-validator';
import { AuthUser, Me, Perm, scopeSchool } from '../../common/auth';
import { MonthQuery, SchoolQuery } from '../../common/dto';
import { byLevel } from '../../common/levels';
import { PrismaService } from '../../common/prisma.service';
import { BULAN, dbDate, localDate } from '../../common/time';
import { NotificationService } from '../notifications/notifications';
import { rupiah } from '../reports/files';
import { Recap, RecapService } from '../reports/recap';
import { bounds, resolveSchedule } from '../schedules/rules';
import { detectAnomalies, parseQuestion } from './logic';

class AskDto { @IsString() @MinLength(3) @MaxLength(300) question: string; @IsOptional() @IsUUID() schoolId?: string; }
const HELP = 'Saya bisa menjawab tentang keterlambatan, ketidakhadiran, sakit, izin, rekap bulanan, total gaji, dan siapa yang belum absen. Contoh: "Berapa guru SD yang terlambat bulan ini?"';

@Controller('ai')
export class AiController {
  constructor(private db: PrismaService, private recap: RecapService) {}
  private log(me: AuthUser, kind: string, input: object, output: object) {
    return this.db.aiAnalysisLog.create({ data: { userId: me.id, kind, input: input as Prisma.InputJsonValue, output: JSON.parse(JSON.stringify(output)) } });
  }

  @Post('ask') @HttpCode(200) @Perm('ai.use') @Throttle({ default: { limit: 20, ttl: 60_000 } }) async ask(@Me() me: AuthUser, @Body() d: AskDto) {
    const schoolId = scopeSchool(me, d.schoolId), today = localDate(new Date(), 'Asia/Jakarta'), p = parseQuestion(d.question, today);
    const period = `${BULAN[p.month - 1]} ${p.year}`, who = [p.kind === 'TEACHER' ? 'guru' : p.kind === 'STAFF' ? 'staff' : 'karyawan', p.level].filter(Boolean).join(' ');
    const where: Prisma.EmployeeWhereInput = {
      schoolId, active: true, level: p.level ? { code: p.level } : undefined,
      position: p.kind ? { kind: p.kind === 'TEACHER' ? { in: ['TEACHER', 'HOMEROOM'] } : 'STAFF' } : undefined,
    };
    let answer = HELP, rows: { label: string; value: string }[] = [], source = '';
    if (p.intent === 'PAYROLL') {
      if (!me.permissions.includes('payroll.view')) answer = 'Anda tidak memiliki akses ke data gaji.';
      else {
        const pr = await this.db.payrollRecord.findMany({ where: { year: p.year, month: p.month, employee: where }, include: { employee: true }, orderBy: { net: 'desc' } });
        answer = pr.length ? `Total gaji bersih ${who} ${period}: ${rupiah(pr.reduce((a, x) => a + x.net, 0))} untuk ${pr.length} orang.` : `Payroll ${period} belum dibuat.`;
        rows = pr.map((x) => ({ label: x.employee.fullName, value: `${rupiah(x.net)} (${x.status})` })); source = `payroll_records, ${period}`;
      }
    } else if (p.intent !== 'UNKNOWN') {
      const all = await this.recap.month(where, p.year, p.month), list = (r: Recap[], v: (x: Recap) => string) => r.map((x) => ({ label: `${x.fullName} (${x.level})`, value: v(x) }));
      source = `attendance_records, leave_requests, work_schedules, ${period}`;
      const day = (r: Recap) => r.days.find((x) => x.date === today);
      const pick = (key: 'late' | 'absent' | 'sick' | 'leave', st: string, word: string) => {
        if (p.today) { const r = all.filter((x) => day(x)?.status === st); answer = `${r.length} ${who} ${word} hari ini.`; rows = list(r, (x) => day(x)?.checkIn ?? word); return; }
        const r = all.filter((x) => x[key]).sort((a, b) => b[key] - a[key]);
        answer = !r.length ? `Tidak ada ${who} yang ${word} pada ${period}.` : p.ranking ? `${r[0].fullName} paling sering ${word}: ${r[0][key]} kali pada ${period}.` : `${r.length} ${who} ${word} pada ${period}, total ${r.reduce((a, x) => a + x[key], 0)} kali.`;
        rows = list(r, (x) => `${x[key]} kali`);
      };
      if (p.intent === 'LATE') pick('late', 'LATE', 'terlambat');
      if (p.intent === 'ABSENT') pick('absent', 'ABSENT', 'tidak hadir tanpa keterangan');
      if (p.intent === 'SICK') pick('sick', 'SICK', 'sakit');
      if (p.intent === 'LEAVE') pick('leave', 'LEAVE', 'izin');
      if (p.intent === 'NO_CHECKOUT') { const r = all.filter((x) => day(x)?.checkIn && !day(x)?.checkOut); answer = `${r.length} ${who} belum absen pulang hari ini.`; rows = list(r, (x) => `masuk ${day(x)!.checkIn}`); }
      if (p.intent === 'NOT_YET') { const r = all.filter((x) => day(x)?.status === 'PENDING'); answer = `${r.length} ${who} belum absen masuk hari ini.`; rows = list(r, () => 'belum absen'); }
      if (p.intent === 'PRESENT_TODAY') { const r = all.filter((x) => day(x)?.checkIn); answer = `${r.length} ${who} hadir hari ini.`; rows = list(r, (x) => day(x)!.checkIn!); }
      if (p.intent === 'RECAP') { answer = summarize(all, `${who} ${period}`); rows = list(all, (x) => `hadir ${x.present}/${x.workdays}, telat ${x.late}, sakit ${x.sick}, izin ${x.leave}, tanpa ket. ${x.absent}`); }
    }
    const out = { answer, rows: rows.slice(0, 100), source, understood: p };
    await this.log(me, 'ASK', { question: d.question, schoolId: schoolId ?? null }, { answer, source, intent: p.intent });
    return out;
  }

  @Get('anomalies') @Perm('ai.use') async anomalies(@Me() me: AuthUser, @Query() q: MonthQuery) {
    const where = { schoolId: scopeSchool(me, q.schoolId), active: true }, py = q.month === 1 ? q.year - 1 : q.year, pm = q.month === 1 ? 12 : q.month - 1;
    const [cur, prev] = [await this.recap.month(where, q.year, q.month), await this.recap.month(where, py, pm)];
    const f = await this.db.attendanceSession.groupBy({ by: ['employeeId'], where: { failReason: { not: null }, employee: where, createdAt: { gte: new Date(Date.UTC(q.year, q.month - 1, 1)), lt: new Date(Date.UTC(q.year, q.month, 1)) } }, _count: true });
    const items = detectAnomalies(cur, prev, new Map(f.map((x) => [x.employeeId, x._count])));
    await this.log(me, 'ANOMALY', { ...q }, { count: items.length });
    return { note: 'Indikator untuk diperiksa, bukan bukti pelanggaran. Tidak memengaruhi gaji.', items };
  }

  @Get('report') @Perm('ai.use') async report(@Me() me: AuthUser, @Query() q: MonthQuery) {
    const rows = await this.recap.month({ schoolId: scopeSchool(me, q.schoolId), active: true }, q.year, q.month), period = `${BULAN[q.month - 1]} ${q.year}`;
    const paragraphs = [summarize(rows, period)];
    for (const l of [...new Set(rows.map((r) => r.level))].sort(byLevel)) paragraphs.push(summarize(rows.filter((r) => r.level === l), `Jenjang ${l}`));
    const top = rows.filter((r) => r.late).sort((a, b) => b.lateMin - a.lateMin).slice(0, 5);
    if (top.length) paragraphs.push(`Total keterlambatan terbesar: ${top.map((r) => `${r.fullName} (${r.late} kali, ${r.lateMin} menit)`).join('; ')}.`);
    const out = { period, paragraphs, source: `attendance_records, leave_requests, work_schedules: ${rows.length} karyawan` };
    await this.log(me, 'REPORT', { ...q }, out);
    return out;
  }

  /** Rekomendasi tindak lanjut; tidak ada keputusan yang dijalankan otomatis. */
  @Get('recommendations') @Perm('ai.use') async recommendations(@Me() me: AuthUser, @Query() q: SchoolQuery) {
    const schoolId = scopeSchool(me, q.schoolId);
    const [sick, leave, review, corr, face, reg] = await Promise.all([
      this.db.leaveRequest.count({ where: { schoolId, status: 'PENDING', type: 'SICK' } }), this.db.leaveRequest.count({ where: { schoolId, status: 'PENDING', type: 'LEAVE' } }),
      this.db.attendanceRecord.count({ where: { schoolId, review: 'NEEDS_REVIEW' } }), this.db.attendanceCorrection.count({ where: { schoolId, status: 'PENDING' } }),
      this.db.employeeFace.count({ where: { status: 'PENDING', employee: { schoolId, approval: 'APPROVED' } } }), this.db.employee.count({ where: { schoolId, approval: 'PENDING', deletedAt: null } }),
    ]);
    return [[sick, 'pengajuan sakit belum diperiksa', 'sick'], [leave, 'pengajuan izin belum diperiksa', 'leave'], [review, 'absensi perlu diverifikasi', 'review'], [corr, 'koreksi absensi menunggu', 'correction'], [face, 'pendaftaran wajah menunggu', 'face'], [reg, 'pendaftaran akun menunggu', 'face']]
      .filter(([n]) => n).map(([n, text, target]) => ({ text: `${n} ${text}`, target }));
  }
}

function summarize(r: Recap[], label: string): string {
  const s = (k: 'present' | 'workdays' | 'late' | 'sick' | 'leave' | 'absent') => r.reduce((a, x) => a + x[k], 0), w = s('workdays');
  if (!w) return `${label}: belum ada hari kerja yang tercatat.`;
  return `${label}: ${r.length} karyawan, kehadiran ${((s('present') / w) * 100).toFixed(1)}% (${s('present')} dari ${w} hari kerja). Terlambat ${s('late')}, sakit ${s('sick')}, izin ${s('leave')}, tanpa keterangan ${s('absent')}.`;
}

@Injectable()
export class ReminderJob {
  private log = new Logger('ReminderJob');
  constructor(private db: PrismaService, private notif: NotificationService) {}
  /** Pengingat masuk (5 menit setelah jadwal) dan pulang (saat jadwal selesai). Aman dijalankan berulang. */
  @Cron('*/5 * * * *') async run(now = new Date()) {
    try {
      for (const school of await this.db.school.findMany({ where: { active: true, deletedAt: null } })) {
        const date = localDate(now, school.timezone), scheds = await this.db.workSchedule.findMany({ where: { schoolId: school.id } });
        const emps = await this.db.employee.findMany({ where: { schoolId: school.id, active: true, deletedAt: null, approval: 'APPROVED' }, include: { records: { where: { date: dbDate(date) } }, leaves: { where: { status: { in: ['PENDING', 'APPROVED'] }, startTime: null, startDate: { lte: dbDate(date) }, endDate: { gte: dbDate(date) } } } } });
        for (const e of emps) {
          const s = resolveSchedule(scheds, e, date);
          if (!s || s.isHoliday || e.leaves.length) continue;
          const b = bounds(s, date, school.timezone), t = now.getTime(), r = e.records[0];
          if (!r?.checkInAt && t > b.start.getTime() + 5 * 60_000 && t < b.start.getTime() + 60 * 60_000) await this.notif.send([e.userId], { title: 'Belum absen masuk', body: `Jadwal Anda mulai ${s.startTime}`, kind: 'REMINDER', dedupe: `in:${e.id}:${date}` });
          if (r?.checkInAt && !r.checkOutAt && t > b.end.getTime() && t < b.end.getTime() + 3 * 3600_000) await this.notif.send([e.userId], { title: 'Waktunya absen pulang', body: `Jadwal selesai ${s.endTime}. Jangan lupa absen pulang`, kind: 'REMINDER', dedupe: `out:${e.id}:${date}` });
        }
      }
      await this.db.qrToken.deleteMany({ where: { expiresAt: { lt: new Date(now.getTime() - 86400_000) } } });
      await this.db.attendanceSession.deleteMany({ where: { createdAt: { lt: new Date(now.getTime() - 90 * 86400_000) } } });
    } catch (e) { this.log.error(e); }
  }
}
