/** Jenjang dalam satu sekolah, urut dari yang paling awal. */
export const LEVELS: [string, string][] = [
  ['TK', 'Taman Kanak-Kanak'], ['SD', 'Sekolah Dasar'], ['SMP', 'Sekolah Menengah Pertama'], ['SMA', 'Sekolah Menengah Atas'], ['SMK', 'Sekolah Menengah Kejuruan'],
];
const order = LEVELS.map(([code]) => code);
export const byLevel = (a: string, b: string) => order.indexOf(a) - order.indexOf(b);
