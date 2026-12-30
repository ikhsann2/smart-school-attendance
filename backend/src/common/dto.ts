import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsString, IsUUID, Max, MaxLength, Min } from 'class-validator';

export class SchoolQuery { @IsOptional() @IsUUID() schoolId?: string; }
export class PageQuery extends SchoolQuery { @Type(() => Number) @IsInt() @Min(1) page = 1; }
export class MonthQuery extends SchoolQuery {
  @Type(() => Number) @IsInt() @Min(2020) @Max(2100) year: number;
  @Type(() => Number) @IsInt() @Min(1) @Max(12) month: number;
}
export class NoteDto { @IsOptional() @IsString() @MaxLength(500) note?: string; }
export const HHMM = /^([01]\d|2[0-3]):[0-5]\d$/;
export const YMD = /^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/;
