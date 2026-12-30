import { randomBytes } from 'crypto';
import * as fs from 'fs';
import * as path from 'path';

/**
 * Bila kunci tidak diisi lewat environment dan ada penyimpanan tetap (volume), kunci dibuat sekali lalu disimpan di sana.
 * Sengaja di luar database, supaya bocornya database saja tidak membuka data wajah dan lampiran.
 */
const dir = process.env.SECRETS_DIR ?? process.env.RAILWAY_VOLUME_MOUNT_PATH;
const names = ['JWT_SECRET', 'DATA_KEY'];
if (dir && names.some((n) => !process.env[n])) {
  const file = path.join(dir, 'smart-school-secrets.json');
  if (!fs.existsSync(file)) {
    const made = Object.fromEntries(names.map((n) => [n, randomBytes(48).toString('base64url')]));
    fs.writeFileSync(file, JSON.stringify(made), { mode: 0o600, flag: 'wx' });
  }
  const saved = JSON.parse(fs.readFileSync(file, 'utf8')) as Record<string, string>;
  for (const n of names) process.env[n] ||= saved[n];
}
