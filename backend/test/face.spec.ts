import * as path from 'path';
import sharp, { type Sharp } from 'sharp';
import { bestDistance, FaceEngine, matchThreshold } from '../src/modules/face/face-engine';

/** Uji asap model asli memakai foto contoh bawaan pustaka. Ini BUKAN pengukuran akurasi (FAR/FRR). */
const demo = path.join(path.dirname(require.resolve('@vladmandic/face-api/package.json')), 'demo');
const engine = new FaceEngine();
const crop = (file: string, left: number, top: number, s: number, f: (x: Sharp) => Sharp = (x) => x) =>
  f(sharp(path.join(demo, file)).extract({ left, top, width: s, height: s }).resize(600, 600)).jpeg().toBuffer();

it('orang yang sama cocok, orang berbeda ditolak', async () => {
  const A = ['sample3.jpg', 485, 270, 400] as const, B = ['sample2.jpg', 1340, 80, 400] as const;
  const a = await engine.read(await crop(...A));
  const a2 = await engine.read(await crop(...A, (x) => x.modulate({ brightness: 1.15 }).blur(1.2)));
  const b = await engine.read(await crop(...B));
  expect(bestDistance(a2.descriptor, [a.descriptor])).toBeLessThan(matchThreshold());
  expect(bestDistance(b.descriptor, [a.descriptor])).toBeGreaterThan(matchThreshold());
});
it('wajah yang dekat dan memenuhi foto tetap terbaca', async () => {
  const far = await engine.read(await crop('sample3.jpg', 485, 270, 400));
  const near = await engine.read(await crop('sample3.jpg', 555, 330, 260));
  expect(bestDistance(near.descriptor, [far.descriptor])).toBeLessThan(matchThreshold());
});
it('foto gelap dan foto tanpa wajah ditolak', async () => {
  const solid = (v: number) => sharp({ create: { width: 400, height: 400, channels: 3, background: { r: v, g: v, b: v } } }).jpeg().toBuffer();
  await expect(engine.read(await solid(5))).rejects.toThrow('gelap');
  await expect(engine.read(await solid(128))).rejects.toThrow('tidak terdeteksi');
  await expect(engine.read(Buffer.from('bukan gambar'))).rejects.toThrow('tidak dapat dibaca');
});
