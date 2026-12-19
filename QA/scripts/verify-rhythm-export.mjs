import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const [video, fixture, offsetArgument = '0'] = process.argv.slice(2);
const offset = Number(offsetArgument);
if (!video || !fixture || !Number.isFinite(offset)) {
  throw new Error('Usage: node QA/scripts/verify-rhythm-export.mjs <export.mp4> <attacks.json> [source-offset-seconds]');
}
const palette = [
  [255, 0, 0], [0, 255, 0], [0, 0, 255], [255, 255, 0], [128, 0, 128],
  [0, 255, 255], [255, 128, 0], [255, 0, 255], [153, 102, 51]
];
const attacks = JSON.parse(readFileSync(fixture, 'utf8')).map(time => time - offset);
const decode = args => execFileSync('ffmpeg', ['-v', 'error', '-xerror', '-i', video, ...args, '-'], { maxBuffer: 8_000_000 });
const pixels = decode(['-an', '-vf', 'crop=2:2', '-pix_fmt', 'rgb24', '-f', 'rawvideo']);
const audio = decode(['-vn', '-ac', '1', '-ar', '44100', '-f', 'f32le']);
const fps = 30;
const sampleRate = 44_100;
const cuts = [];
for (let frame = 0; frame < pixels.length / 12 - 3 * fps; frame += 1) {
  const distances = palette.map(rgb => rgb.reduce((sum, value, channel) => sum + (value - pixels[frame * 12 + channel]) ** 2, 0));
  const color = distances.indexOf(Math.min(...distances));
  if (!cuts.length || cuts.at(-1).color !== color) cuts.push({ color, time: frame / fps });
}
if (cuts.map(cut => cut.color).join() !== palette.map((_, index) => index).join()) {
  throw new Error(`Unexpected color/cut order: ${JSON.stringify(cuts)}`);
}
const measurements = cuts.slice(1).map(({ color, time }) => {
  const nearest = attacks.reduce((a, b) => Math.abs(a - time) < Math.abs(b - time) ? a : b);
  const lower = Math.max(0, Math.floor((nearest - 0.07) * sampleRate));
  const upper = Math.min(audio.length / 4, Math.floor((nearest + 0.1) * sampleRate));
  let peak = 0;
  for (let i = lower; i < upper; i += 1) peak = Math.max(peak, Math.abs(audio.readFloatLE(i * 4)));
  let onset = lower;
  while (onset < upper && Math.abs(audio.readFloatLE(onset * 4)) < Math.max(0.015, peak * 0.23)) onset += 1;
  if (onset === upper) throw new Error(`Missing audio attack near ${nearest}s`);
  const decoded = onset / sampleRate;
  return { color, cut: time, authored: nearest, decoded, errorMS: Math.abs(decoded - time) * 1_000 };
});
console.table(measurements);
const maxError = Math.max(...measurements.map(row => row.errorMS));
console.log(`Max error: ${maxError.toFixed(2)} ms`);
if (maxError > 50) process.exitCode = 1;
