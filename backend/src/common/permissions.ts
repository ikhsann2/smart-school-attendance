import { Role } from '@prisma/client';

export const PERMISSIONS = [
  'school.manage', 'admin.manage', 'permission.manage', 'policy.manage', 'employee.view', 'employee.manage', 'schedule.manage',
  'attendance.view', 'attendance.review', 'qr.issue', 'leave.decide', 'report.view',
  'payroll.view', 'payroll.manage', 'payroll.approve', 'ai.use', 'audit.view',
] as const;
export type Permission = (typeof PERMISSIONS)[number];

export const DEFAULT_PERMISSIONS: Record<Role, Permission[]> = {
  SUPER_ADMIN: [...PERMISSIONS],
  ADMIN: ['policy.manage', 'employee.view', 'employee.manage', 'schedule.manage', 'attendance.view', 'attendance.review', 'qr.issue',
    'leave.decide', 'report.view', 'payroll.view', 'payroll.manage', 'ai.use', 'audit.view'],
  PRINCIPAL: ['employee.view', 'attendance.view', 'leave.decide', 'report.view', 'payroll.view', 'payroll.approve', 'ai.use'],
  EMPLOYEE: [],
};
