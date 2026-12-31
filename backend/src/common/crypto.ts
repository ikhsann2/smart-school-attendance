import { randomInt, createCipheriv, createDecipheriv, createHash, createHmac, hkdfSync, randomBytes, timingSafeEqual } from 'crypto';

function secret(name: string): string {
  const v = process.env[name];
  if (!v || v.length < 32) throw new Error(`${name} wajib diisi, minimal 32 karakter acak`);
  return v;
}
const derive = (name: string, purpose: string) => Buffer.from(hkdfSync('sha256', secret(name), 'smart-school', purpose, 32));

/** AES-256-GCM: [iv 12][tag 16][ciphertext] */
export function encrypt(data: Buffer): Buffer {
  const iv = randomBytes(12);
  const c = createCipheriv('aes-256-gcm', derive('DATA_KEY', 'data'), iv, { authTagLength: 16 });
  const body = Buffer.concat([c.update(data), c.final()]);
  return Buffer.concat([iv, c.getAuthTag(), body]);
}
export function decrypt(blob: Uint8Array): Buffer {
  const b = Buffer.from(blob);
  const d = createDecipheriv('aes-256-gcm', derive('DATA_KEY', 'data'), b.subarray(0, 12), { authTagLength: 16 });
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

/**
 * Token QR: 16 byte nomor acak + 16 byte tanda tangan HMAC-SHA256 (dipotong 128 bit).
 * Sengaja pendek agar QR mudah dipindai. Sekolah, lokasi, jenis, dan masa berlaku dibaca dari database.
 */
const qrMac = (id: Buffer) => createHmac('sha256', derive('JWT_SECRET', 'qr')).update(id).digest().subarray(0, 16);
export function signQr(jti: string): string {
  const id = Buffer.from(jti.replace(/-/g, ''), 'hex');
  return Buffer.concat([id, qrMac(id)]).toString('base64url');
}
export function verifyQr(token: string): string | null {
  if (!/^[A-Za-z0-9_-]{43}$/.test(token)) return null;
  const b = Buffer.from(token, 'base64url');
  if (b.length !== 32 || !timingSafeEqual(b.subarray(16), qrMac(b.subarray(0, 16)))) return null;
  return b.toString('hex', 0, 16).replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, '$1-$2-$3-$4-$5');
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

/** 8 karakter tanpa huruf dan angka yang mirip (0/O, 1/I/L), agar mudah dibacakan. */
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export const newSchoolCode = () => Array.from({ length: 8 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');
