import { Injectable, NotFoundException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../common/prisma.service';
import { dbDate, isoDate, localDate, localTime, monthDays } from '../../common/time';
import { resolveSchedule } from '../schedules/rules';

export type DayStatus = 'PRESENT' | 'LATE' | 'SICK' | 'LEAVE' | 'ABSENT' | 'OFF' | 'PENDING';
export interface DayRow { date: string; status: DayStatus; checkIn: string | null; checkOut: string | null; workedMin: number; lateMin: number; overtimeMin: number; }
export interface Recap {
  employeeId: string; employeeNo: string; fullName: string; school: string; level: string; position: string; kind: string;
  workdays: number; present: number; late: number; sick: number; leave: number; absent: number;
  /** Hari yang sudah lewat tanpa absen pulang, sehingga jam kerjanya belum terhitung. */ noCheckout: number;
  workedMin: number; overtimeMin: number; lateMin: number; attendancePct: number | null; days: DayRow[];
}

@Injectable()
export class RecapService {
  constructor(private db: PrismaService) {}

  /** Satu sumber kebenaran untuk rekap, dashboard, payroll, dan asisten. */
  month(where: Prisma.EmployeeWhereInput, year: number, month: number, now = new Date()) { return this.days(where, monthDays(year, month), now); }
  async days(where: Prisma.EmployeeWhereInput, days: string[], now = new Date()): Promise<Recap[]> {
    const range = { gte: dbDate(days[0]), lte: dbDate(days[days.length - 1]) };
    const emps = await this.db.employee.findMany({ where: { deletedAt: null, approval: 'APPROVED', ...where }, include: { position: true, level: true, school: true }, orderBy: { fullName: 'asc' } });
    const ids = emps.map((e) => e.id), schools = [...new Set(emps.map((e) => e.schoolId))];
    const [scheds, recs, leaves] = await Promise.all([
      this.db.workSchedule.findMany({ where: { schoolId: { in: schools } } }),
      this.db.attendanceRecord.findMany({ where: { employeeId: { in: ids }, date: range } }),
      this.db.leaveRequest.findMany({ where: { employeeId: { in: ids }, status: 'APPROVED', startTime: null, startDate: { lte: range.lte }, endDate: { gte: range.gte } } }),
    ]);
    return emps.map((e) => {
      const tz = e.school.timezone, today = localDate(now, tz), own = scheds.filter((s) => s.schoolId === e.schoolId);
      const recMap = new Map(recs.filter((r) => r.employeeId === e.id).map((r) => [isoDate(r.date), r]));
      const lv = leaves.filter((l) => l.employeeId === e.id);
      const rows = days.map((date): DayRow => {
        const r = recMap.get(date), s = resolveSchedule(own, e, date), d = dbDate(date), blank = { date, checkIn: null, checkOut: null, workedMin: 0, lateMin: 0, overtimeMin: 0 };
        if (r?.checkInAt && r.review !== 'REJECTED') {
          return { date, status: r.status as DayStatus, checkIn: localTime(r.checkInAt, tz), checkOut: localTime(r.checkOutAt, tz), workedMin: r.workedMin, lateMin: r.lateMin, overtimeMin: r.overtimeApprovedMin };
        }
        if (!s || s.isHoliday || d < e.joinedOn) return { ...blank, status: 'OFF' };
        const l = lv.find((x) => x.startDate <= d && x.endDate >= d);
        if (l) return { ...blank, status: l.type };
        return { ...blank, status: date < today ? 'ABSENT' : 'PENDING' };
      });
      const n = (s: DayStatus) => rows.filter((r) => r.status === s).length, sum = (k: 'workedMin' | 'lateMin' | 'overtimeMin') => rows.reduce((a, r) => a + r[k], 0);
      const late = n('LATE'), present = n('PRESENT') + late, workdays = present + n('SICK') + n('LEAVE') + n('ABSENT');
      return {
        employeeId: e.id, employeeNo: e.employeeNo, fullName: e.fullName, school: e.school.name, level: e.level.code, position: e.position.name, kind: e.position.kind,
        workdays, present, late, sick: n('SICK'), leave: n('LEAVE'), absent: n('ABSENT'), noCheckout: rows.filter((r) => r.checkIn && !r.checkOut && r.date < today).length, workedMin: sum('workedMin'), overtimeMin: sum('overtimeMin'), lateMin: sum('lateMin'),
        attendancePct: workdays ? Math.round((present / workdays) * 1000) / 10 : null, days: rows,
      };
    });
  }
  async one(employeeId: string, year: number, month: number) {
    const [r] = await this.month({ id: employeeId }, year, month);
    if (!r) throw new NotFoundException('Karyawan tidak ditemukan');
    return r;
  }
}
