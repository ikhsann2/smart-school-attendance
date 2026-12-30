import { ArgumentsHost, BadRequestException, Catch, HttpException, ValidationPipe } from '@nestjs/common';
import { BaseExceptionFilter, HttpAdapterHost } from '@nestjs/core';
import { NestExpressApplication } from '@nestjs/platform-express';
import helmet from 'helmet';

/** Kesalahan database yang wajar diterjemahkan menjadi respons HTTP yang jelas. */
@Catch()
class DbErrorFilter extends BaseExceptionFilter {
  catch(e: unknown, host: ArgumentsHost) {
    const code = (e as { code?: string })?.code;
    const map: Record<string, [string, number]> = { P2025: ['Data tidak ditemukan', 404], P2002: ['Data sudah ada', 409], P2003: ['Data terkait tidak valid', 400] };
    super.catch(!(e instanceof HttpException) && code && map[code] ? new HttpException(...map[code]) : e, host);
  }
}

export function configure(app: NestExpressApplication) {
  app.set('trust proxy', 1);
  app.use(helmet({ contentSecurityPolicy: false, crossOriginEmbedderPolicy: false }));
  app.setGlobalPrefix('api');
  if (process.env.CORS_ORIGIN) app.enableCors({ origin: process.env.CORS_ORIGIN.split(',') });
  app.useGlobalPipes(new ValidationPipe({
    whitelist: true, forbidNonWhitelisted: true, transform: true,
    exceptionFactory: (errs) => {
      const first = (x: typeof errs): string => (x[0]?.constraints ? Object.values(x[0].constraints)[0] : x[0]?.children?.length ? first(x[0].children) : 'Data tidak valid');
      return new BadRequestException(first(errs));
    },
  }));
  app.useGlobalFilters(new DbErrorFilter(app.get(HttpAdapterHost).httpAdapter));
  app.enableShutdownHooks();
}
