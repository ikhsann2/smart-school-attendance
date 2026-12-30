import { BadRequestException, Body, Controller, Get, Header, HttpCode, NotFoundException, Param, ParseUUIDPipe, Post, Query, Res, StreamableFile, UploadedFile, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiConsumes } from '@nestjs/swagger';
import { LeaveType, RequestStatus } from '@prisma/client';
import { IsEnum, IsIn, IsOptional, IsString, Matches, MaxLength, MinLength } from 'class-validator';
import type { Response } from 'express';
import { assertSchool, AuthUser, Me, Perm, scopeSchool, selfEmployee } from '../../common/auth';
import { decrypt, encrypt } from '../../common/crypto';
import { HHMM, NoteDto, SchoolQuery, YMD } from '../../common/dto';
import { PrismaService } from '../../common/prisma.service';
import { DAY, dbDate, isoDate } from '../../common/time';
import { AuditService } from '../audit/audit';
import { NotificationService } from '../notifications/notifications';

class LeaveDto {
  @IsEnum(LeaveType) type: LeaveType;
  @Matches(YMD) startDate: string;
  @Matches(YMD) endDate: string;
  @IsOptional() @Matches(HHMM) startTime?: string;
  @IsOptional() @Matches(HHMM) endTime?: string;
  @IsString() @MinLength(5, { message: 'Keterangan minimal 5 karakter' }) @MaxLength(500) reason: string;
  @IsOptional() @IsString() @MaxLength(500) note?: string;
}
class LeaveQuery extends SchoolQuery { @IsOptional() @IsEnum(RequestStatus) status?: RequestStatus; @IsOptional() @IsEnum(LeaveType) type?: LeaveType; }
class DecideDto extends NoteDto { @IsIn(['APPROVED', 'REJECTED', 'NEEDS_FIX']) status: 'APPROVED' | 'REJECTED' | 'NEEDS_FIX'; }

/** Jenis file ditentukan dari isinya, bukan dari nama atau header kiriman. */
export function sniff(b: Buffer): string | null {
  if (b.subarray(0, 3).equals(Buffer.from([0xff, 0xd8, 0xff]))) return 'image/jpeg';
  if (b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (b.subarray(0, 5).toString('latin1') === '%PDF-') return 'application/pdf';
  return null;
}
const LABEL = { APPROVED: 'disetujui', REJECTED: 'ditolak', NEEDS_FIX: 'perlu perbaikan' };

@Controller('leaves')
export class LeaveController {
  constructor(private db: PrismaService, private audit: AuditService, private notif: NotificationService) {}

  @Post() @ApiConsumes('multipart/form-data') @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024 } }))
  async create(@Me() me: AuthUser, @Body() d: LeaveDto, @UploadedFile() file?: Express.Multer.File) {
    const e = await this.db.employee.findUniqueOrThrow({ where: { id: selfEmployee(me) }, include: { school: true } });
    const days = (dbDate(d.endDate).getTime() - dbDate(d.startDate).getTime()) / DAY + 1;
    if (days < 1 || days > 90) throw new BadRequestException('Rentang tanggal tidak valid (maksimal 90 hari)');
    if (!!d.startTime !== !!d.endTime || (d.startTime && (days !== 1 || d.startTime >= d.endTime!))) throw new BadRequestException('Izin per jam hanya untuk satu hari, dengan jam mulai dan selesai');
    if (!file && (d.type === 'SICK' ? e.school.requireProofSick : e.school.requireProofLeave)) throw new BadRequestException('Bukti pendukung wajib dilampirkan');
    const clash = await this.db.leaveRequest.findFirst({ where: { employeeId: e.id, status: { in: ['PENDING', 'APPROVED'] }, startDate: { lte: dbDate(d.endDate) }, endDate: { gte: dbDate(d.startDate) } } });
    if (clash) throw new BadRequestException('Sudah ada pengajuan pada tanggal tersebut');
    await this.notAttended(e.id, dbDate(d.startDate), dbDate(d.endDate), 'Anda');
    const mime = file ? sniff(file.buffer) : null;
    if (file && !mime) throw new BadRequestException('Lampiran harus JPG, PNG, atau PDF');
    const r = await this.db.leaveRequest.create({
      data: {
        ...d, startDate: dbDate(d.startDate), endDate: dbDate(d.endDate), employee: { connect: { id: e.id } }, school: { connect: { id: e.schoolId } },
        document: file ? { create: { employeeId: e.id, filename: `lampiran.${mime!.split('/')[1]}`, mime: mime!, size: file.size, data: new Uint8Array(encrypt(file.buffer)) } } : undefined,
      },
    });
    await this.audit.log(me, 'CREATE', 'leave_request', r.id, e.schoolId, { type: d.type });
    await this.notif.send(await this.notif.holders(e.schoolId, 'leave.decide'), { title: d.type === 'SICK' ? 'Pengajuan sakit' : 'Pengajuan izin', body: `${e.fullName}, ${d.startDate}`, kind: 'LEAVE' });
    return this.view(r);
  }
  /** Hari yang sudah diabsen tidak bisa sekaligus menjadi hari sakit atau izin. */
  private async notAttended(employeeId: string, from: Date, to: Date, who: string) {
    const r = await this.db.attendanceRecord.findFirst({ where: { employeeId, date: { gte: from, lte: to }, checkInAt: { not: null }, review: { not: 'REJECTED' } }, orderBy: { date: 'asc' } });
    if (r) throw new BadRequestException(`${who} sudah absen pada ${isoDate(r.date)}, jadi sakit dan izin untuk tanggal itu ditutup`);
  }
  private view<T extends { startDate: Date; endDate: Date }>(r: T) { return { ...r, startDate: isoDate(r.startDate), endDate: isoDate(r.endDate) }; }

  @Get('mine') async mine(@Me() me: AuthUser) {
    return (await this.db.leaveRequest.findMany({ where: { employeeId: selfEmployee(me) }, orderBy: { createdAt: 'desc' }, take: 50 })).map((r) => this.view(r));
  }
  @Get() @Perm('leave.decide') async list(@Me() me: AuthUser, @Query() q: LeaveQuery) {
    const rows = await this.db.leaveRequest.findMany({
      where: { schoolId: scopeSchool(me, q.schoolId), status: q.status, type: q.type }, orderBy: { createdAt: 'desc' }, take: 100,
      include: { employee: { select: { fullName: true, employeeNo: true } }, document: { select: { mime: true } } },
    });
    return rows.map((r) => this.view(r));
  }
  @Post(':id/decide') @HttpCode(200) @Perm('leave.decide') async decide(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Body() d: DecideDto) {
    const r = await this.db.leaveRequest.findUnique({ where: { id }, include: { employee: true } });
    if (!r) throw new NotFoundException();
    assertSchool(me, r.schoolId);
    if (r.employee.userId === me.id) throw new BadRequestException('Tidak dapat memutuskan pengajuan sendiri');
    if (d.status !== 'APPROVED' && !d.note) throw new BadRequestException('Catatan wajib diisi');
    if (d.status === 'APPROVED' && !r.startTime) await this.notAttended(r.employeeId, r.startDate, r.endDate, 'Karyawan ini');
    const u = await this.db.leaveRequest.updateMany({ where: { id, status: 'PENDING' }, data: { status: d.status, decisionNote: d.note, decidedBy: me.id, decidedAt: new Date() } });
    if (!u.count) throw new BadRequestException('Pengajuan sudah diputuskan');
    await this.audit.log(me, `LEAVE_${d.status}`, 'leave_request', id, r.schoolId, { note: d.note });
    await this.notif.send([r.employee.userId], { title: r.type === 'SICK' ? 'Pengajuan sakit' : 'Pengajuan izin', body: `${LABEL[d.status]}${d.note ? ': ' + d.note : ''}`, kind: 'LEAVE' });
    return { status: d.status };
  }
  @Get(':id/document') @Header('Cache-Control', 'no-store') @Header('X-Content-Type-Options', 'nosniff')
  async document(@Me() me: AuthUser, @Param('id', ParseUUIDPipe) id: string, @Res({ passthrough: true }) res: Response) {
    const r = await this.db.leaveRequest.findUnique({ where: { id }, include: { document: true } });
    if (!r?.document) throw new NotFoundException();
    if (r.employeeId !== me.employeeId) {
      if (!me.permissions.includes('leave.decide')) throw new NotFoundException();
      assertSchool(me, r.schoolId);
      await this.audit.log(me, 'VIEW', 'supporting_document', r.document.id, r.schoolId);
    }
    res.set({ 'Content-Type': r.document.mime, 'Content-Disposition': `attachment; filename="${r.document.filename}"` });
    return new StreamableFile(decrypt(r.document.data));
  }
}
