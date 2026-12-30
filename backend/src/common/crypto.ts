import { createCipheriv, createDecipheriv, createHash, createHmac, hkdfSync, randomBytes, timingSafeEqual } from 'crypto';

function secret(name: string): string {
  const v = process.env[name];
  if (!v || v.length < 32) throw new Error(`${name} wajib diisi, minimal 32 karakter acak`);
  return v;
}
const derive = (name: string, purpose: string) => Buffer.from(hkdfSync('sha256', secret(name), 'smart-school', purpose, 32));

/** AES-256-GCM: [iv 12][tag 16][ciphertext] */
export function encrypt(data: Buffer): Buffer {
  const iv = randomBytes(12);
  const c = createCipheriv('aes-256-gcm', derive('DATA_KEY', 'data'), iv);
  const body = Buffer.concat([c.update(data), c.final()]);
  return Buffer.concat([iv, c.getAuthTag(), body]);
}
export function decrypt(blob: Uint8Array): Buffer {
  const b = Buffer.from(blob);
  const d = createDecipheriv('aes-256-gcm', derive('DATA_KEY', 'data'), b.subarray(0, 12));
  d.setAuthTag(b.subarray(12, 28));
  return Buffer.concat([d.update(b.subarray(28)), d.final()]);
}
export const encryptText = (s: string) => encrypt(Buffer.from(s)).toString('base64');
export const decryptText = (s: string) => decrypt(Buffer.from(s, 'base64')).toString();
export const sha256 = (s: string | Buffer) => createHash('sha256').update(s).digest('hex');
export const randomToken = (n = 32) => randomBytes(n).toString('base64url');
export const safeEqual = (a: string, b: string) => {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
};

/** Token QR: payload base64url + tanda tangan HMAC-SHA256. Tidak memuat data pribadi. */
export function signQr(payload: object): string {
  const p = Buffer.from(JSON.stringify(payload)).toString('base64url');
  return `${p}.${createHmac('sha256', derive('JWT_SECRET', 'qr')).update(p).digest('base64url')}`;
}
export function verifyQr<T>(token: string): T | null {
  const [p, s, extra] = token.split('.');
  if (!p || !s || extra) return null;
  const good = createHmac('sha256', derive('JWT_SECRET', 'qr')).update(p).digest('base64url');
  if (!safeEqual(s, good)) return null;
  try { return JSON.parse(Buffer.from(p, 'base64url').toString()) as T; } catch { return null; }
}

// ---- TOTP (RFC 6238, SHA-1, 30 detik, 6 digit) ----
const B32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
export function newTotpSecret(): string {
  return [...randomBytes(32)].map((b) => B32[b & 31]).join('');
}
export function totpAt(secretB32: string, step: number): string {
  const bits = [...secretB32].map((c) => B32.indexOf(c).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from((bits.match(/.{8}/g) ?? []).map((x) => parseInt(x, 2)));
  const msg = Buffer.alloc(8);
  msg.writeBigUInt64BE(BigInt(step));
  const h = createHmac('sha1', key).update(msg).digest();
  const o = h[19] & 15;
  return ((h.readUInt32BE(o) & 0x7fffffff) % 1_000_000).toString().padStart(6, '0');
}
/** Mengembalikan step yang cocok (untuk mencegah pemakaian ulang) atau null. */
export function checkTotp(secretB32: string, code: string, lastStep = 0, now = Date.now()): number | null {
  const cur = Math.floor(now / 30000);
  for (const s of [cur - 1, cur, cur + 1]) if (s > lastStep && safeEqual(totpAt(secretB32, s), code)) return s;
  return null;
}
