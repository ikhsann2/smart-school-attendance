// Membuat semua berkas ikon dari satu bentuk logo. Jalankan dari akar proyek: node mobile/tool/ikon/buat.js
// Bentuk yang sama digambar di lib/widgets/logo.dart.
const path = require('path'), fs = require('fs'), sharp = require(path.resolve('backend/node_modules/sharp'));
const N = 'M168 362V158L344 362V248', dir = __dirname;
const mark = (stem, dot) => `<path d="${N}" fill="none" stroke="${stem}" stroke-width="60" stroke-linecap="round" stroke-linejoin="round"/><circle cx="344" cy="158" r="38" fill="${dot}"/>`;
const svg = (inner, box = '0 0 512 512') => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}">${inner}</svg>`;
const icon = svg(`<rect width="512" height="512" rx="116" fill="#1769AA"/>${mark('#fff', '#FFC83D')}`);
const full = svg(`<rect width="512" height="512" fill="#1769AA"/><g transform="translate(256 256) scale(.86) translate(-260 -256)">${mark('#fff', '#FFC83D')}</g>`);
const png = (s, size, name) => sharp(Buffer.from(s), { density: 300 }).resize(size, size).png().toFile(path.join(dir, name));
(async () => {
  for (const [d, s] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) await png(icon, s, `mipmap-${d}.png`);
  await png(icon, 192, 'web-192.png'); await png(icon, 512, 'web-512.png'); await png(full, 192, 'web-maskable-192.png'); await png(full, 512, 'web-maskable-512.png'); await png(icon, 48, 'favicon.png');
  fs.writeFileSync('docs/gambar/logo.svg', icon);
})();
