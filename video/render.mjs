// Photographs film.html frame by frame and joins the frames with the
// soundtrack: node render.mjs [--stills 3.9,6.5,...] (needs playwright-core,
// Google Chrome and ffmpeg). Frames go to build/frames, the film to
// build/helma.mp4.
import { chromium } from 'playwright-core';
import { execFileSync } from 'node:child_process';
import { mkdirSync, rmSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.join(here, 'build');
const frames = path.join(out, 'frames');
const stillsAt = process.argv.includes('--stills') ? process.argv[process.argv.indexOf('--stills') + 1].split(',').map(Number) : null;
const WORKERS = 4;

mkdirSync(frames, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
const open = async () => {
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  page.on('pageerror', (e) => { console.error(String(e)); process.exit(1); });
  await page.goto(pathToFileURL(path.join(here, 'film.html')).href);
  await page.evaluate(() => window.ready);
  return page;
};
const shoot = async (page, t, file) => {
  await page.evaluate((s) => new Promise((done) => { window.seek(s); requestAnimationFrame(() => requestAnimationFrame(done)); }), t);
  await page.screenshot({ path: file, type: 'jpeg', quality: 96 });
};

if (stillsAt) {
  const page = await open();
  for (const t of stillsAt) await shoot(page, t, path.join(out, `still-${t.toFixed(2)}.jpg`));
  await browser.close();
  process.exit(0);
}

const { fps, length } = await (await open()).evaluate(() => window.TIMELINE);
const total = Math.round(fps * length);
rmSync(frames, { recursive: true, force: true }); mkdirSync(frames, { recursive: true });
let next = 0;
await Promise.all(Array.from({ length: WORKERS }, async () => {
  const page = await open();
  while (next < total) {
    const f = next++;
    await shoot(page, f / fps, path.join(frames, `f${String(f).padStart(5, '0')}.jpg`));
    if (f % 150 === 0) console.log(`frame ${f}/${total}`);
  }
}));
await browser.close();
execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-framerate', String(fps), '-i', path.join(frames, 'f%05d.jpg'),
  '-i', path.join(out, 'soundtrack.wav'), '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p',
  '-c:a', 'aac', '-b:a', '256k', '-shortest', '-movflags', '+faststart', path.join(out, 'helma.mp4')], { stdio: 'inherit' });
console.log('build/helma.mp4');
