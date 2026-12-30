import { BadRequestException, Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import * as path from 'path';
import sharp, { type OutputInfo, type Stats } from 'sharp';

/* eslint-disable @typescript-eslint/no-require-imports */
export const MODEL_VERSION = 'face-api-resnet34-128d';
export type Challenge = 'TURN_LEFT' | 'TURN_RIGHT' | 'SMILE';

export interface FaceReading { descriptor: number[]; yaw: number; smile: number; }

/** Jarak Euclidean antar-embedding; makin kecil makin mirip. Nilai awal, WAJIB dikalibrasi dengan data sekolah. */
export const matchThreshold = () => Number(process.env.FACE_MATCH_THRESHOLD ?? 0.42);
export const distance = (a: number[], b: number[]) => Math.sqrt(a.reduce((s, x, i) => s + (x - b[i]) ** 2, 0));
export const bestDistance = (probe: number[], templates: number[][]) => Math.min(...templates.map((t) => distance(probe, t)));

/** Mengecek urutan gerakan. Arah kiri/kanan dinilai relatif karena sebagian kamera depan mencerminkan gambar. */
export function checkChallenges(front: FaceReading, frames: FaceReading[], challenges: Challenge[]): string | null {
  if (Math.abs(front.yaw) > 0.13) return 'Foto pertama harus menghadap lurus ke kamera';
  let sign = 0;
  for (let i = 0; i < challenges.length; i++) {
    const f = frames[i];
    if (challenges[i] === 'SMILE') {
      if (f.smile < 0.5 || f.smile - front.smile < 0.25) return 'Senyum tidak terdeteksi. Mulai dengan wajah netral, lalu tersenyum';
      continue;
    }
    const d = f.yaw - front.yaw;
    if (Math.abs(d) < 0.12) return 'Gerakan menoleh tidak terdeteksi. Toleh sedikit lebih jauh';
    const dir = Math.sign(d) * (challenges[i] === 'TURN_LEFT' ? 1 : -1);
    if (sign && dir !== sign) return 'Arah menoleh tidak sesuai instruksi';
    sign = dir;
  }
  return null;
}

@Injectable()
export class FaceEngine implements OnApplicationBootstrap {
  private log = new Logger('FaceEngine');
  private ready?: Promise<any>;
  private queue: Promise<unknown> = Promise.resolve();

  /** Model dimuat dan dipanaskan saat server menyala, supaya orang pertama yang absen tidak menunggu. */
  onApplicationBootstrap() {
    this.queue = this.load().then(async ({ tf, api }) => {
      const t = tf.zeros([320, 320, 3], 'int32');
      try {
        await api.detectAllFaces(t, new api.TinyFaceDetectorOptions({ inputSize: 320 })).withFaceLandmarks().withFaceExpressions().withFaceDescriptors();
        await api.nets.faceRecognitionNet.computeFaceDescriptor(t);
        await api.nets.faceExpressionNet.predictExpressions(t);
        await api.nets.faceLandmark68Net.detectLandmarks(t);
      } finally { t.dispose(); }
    }).catch((e) => this.log.error(e));
  }

  private load() {
    return (this.ready ??= (async () => {
      const tf = require('@tensorflow/tfjs');
      const wasm = require('@tensorflow/tfjs-backend-wasm');
      wasm.setWasmPaths(path.dirname(require.resolve('@tensorflow/tfjs-backend-wasm/package.json')) + '/dist/');
      await tf.setBackend('wasm');
      await tf.ready();
      const root = path.dirname(require.resolve('@vladmandic/face-api/package.json'));
      const api = require(path.join(root, 'dist/face-api.node-wasm.js'));
      const m = path.join(root, 'model');
      await api.nets.tinyFaceDetector.loadFromDisk(m);
      await api.nets.faceLandmark68Net.loadFromDisk(m);
      await api.nets.faceRecognitionNet.loadFromDisk(m);
      await api.nets.faceExpressionNet.loadFromDisk(m);
      this.log.log('Model wajah siap');
      return { tf, api };
    })().catch((e) => { this.ready = undefined; throw e; }));
  }

  /** Satu per satu, agar memori server kecil tetap stabil. */
  read(image: Buffer): Promise<FaceReading> {
    const job = this.queue.then(() => this.analyze(image));
    this.queue = job.catch(() => undefined);
    return job;
  }

  private padded(raw: { data: Buffer; info: OutputInfo }, pad: number) {
    const { width, height } = raw.info, p = Math.round(Math.min(width, height) * pad);
    return sharp(raw.data, { raw: { width, height, channels: 3 } }).extend({ top: p, bottom: p, left: p, right: p, extendWith: 'copy' }).raw().toBuffer({ resolveWithObject: true });
  }

  protected async analyze(image: Buffer): Promise<FaceReading> {
    let raw: { data: Buffer; info: OutputInfo };
    let stats: Stats;
    try {
      const img = sharp(image, { limitInputPixels: 40_000_000 }).rotate().resize({ width: 640, height: 640, fit: 'inside', withoutEnlargement: true }).removeAlpha().toColourspace('srgb');
      raw = await img.raw().toBuffer({ resolveWithObject: true });
      stats = await sharp(raw.data, { raw: { width: raw.info.width, height: raw.info.height, channels: 3 } }).greyscale().stats();
    } catch { throw new BadRequestException('Foto tidak dapat dibaca'); }
    const light = stats.channels[0].mean;
    if (light < 45) throw new BadRequestException('Foto terlalu gelap. Cari tempat yang lebih terang');
    if (light > 225) throw new BadRequestException('Foto terlalu terang. Hindari cahaya langsung');

    const { tf, api } = await this.load();
    let faces: any[] = [];
    // Detektor ini peka terhadap ukuran wajah dan jaraknya ke tepi. Bila belum ketemu, dicoba lagi pada gambar
    // yang lebih kecil dan dengan ruang tambahan di tepi (wajah dekat atau dagu mepet bingkai).
    for (const [pad, inputSize, scoreThreshold] of [[0, 320, 0.5], [0, 224, 0.4], [0.25, 224, 0.4], [0.25, 160, 0.35]]) {
      const { data, info } = pad ? await this.padded(raw, pad) : raw;
      const t = tf.tensor3d(new Uint8Array(data), [info.height, info.width, 3], 'int32');
      try {
        faces = await api.detectAllFaces(t, new api.TinyFaceDetectorOptions({ inputSize, scoreThreshold })).withFaceLandmarks().withFaceExpressions().withFaceDescriptors();
      } finally { t.dispose(); }
      if (faces.length) break;
    }
    if (!faces.length) throw new BadRequestException('Wajah tidak terdeteksi');
    if (faces.length > 1) throw new BadRequestException('Pastikan hanya ada satu wajah di kamera');
    const f = faces[0];
    if (f.detection.box.width < 110) throw new BadRequestException('Wajah terlalu jauh. Dekatkan ponsel');
    const p = f.landmarks.positions;
    return { descriptor: Array.from(f.descriptor as Float32Array), yaw: (p[30].x - p[0].x) / (p[16].x - p[0].x) - 0.5, smile: f.expressions.happy };
  }
}
