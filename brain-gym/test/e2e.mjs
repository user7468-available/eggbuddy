// Browser check for ยิมสมอง (run: npm run e2e, after npm run vendor).
//
// 1. Real camera path: Chromium's fake webcam, real MediaPipe models.
//    Checks the camera opens, both models load (GPU or CPU) and frames run.
// 2. Whole session with made-up body positions (?test) and a fake clock:
//    setup → calibration → warm-up → all 4 games → results → caregiver.
//
// Screenshots go to SHOTS_DIR (default: test/shots).
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { extname, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const shots = process.env.SHOTS_DIR || join(root, 'test/shots');
await mkdir(shots, { recursive: true });

const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css',
  '.wasm': 'application/wasm', '.task': 'application/octet-stream', '.jpg': 'image/jpeg', '.png': 'image/png' };
const server = createServer(async (req, res) => {
  const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  try {
    // Optional backdrop photo for screenshots (never part of the app).
    const file = path === '/test/backdrop.jpg' && process.env.BG_IMAGE ? process.env.BG_IMAGE
      : join(root, path === '/' ? 'index.html' : path);
    const body = await readFile(file);
    res.writeHead(200, { 'content-type': types[extname(file)] || 'application/octet-stream' });
    res.end(body);
  } catch {
    res.writeHead(404);
    res.end();
  }
}).listen(0);
const base = `http://localhost:${server.address().port}`;
const browser = await chromium.launch({
  args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', '--autoplay-policy=no-user-gesture-required'],
});
const errors = [];
const watch = (page) => {
  page.on('pageerror', (e) => errors.push(`pageerror: ${e.message}`));
  page.on('console', (m) => m.type() === 'error' && errors.push(`console: ${m.text()}`));
};
const step = (s) => console.log(`• ${s}`);

try {
  // ------------------------------------------------------ 1. real camera
  {
    const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, permissions: ['camera'] });
    const page = await ctx.newPage();
    watch(page);
    await page.goto(`${base}/?debug`);
    await page.click('#go-play');
    await page.click('#ready');
    await page.waitForFunction(() => window.__brainGym?.app.vision.poseModel && window.__brainGym.app.step, null, { timeout: 120000 });
    const info = await page.evaluate(async () => {
      const v = window.__brainGym.app.vision;
      const f0 = v._frame;
      await new Promise((r) => setTimeout(r, 3000));
      return { delegate: v.delegate, frames: v._frame - f0, slow: v.slow, title: document.querySelector('#hud-title').textContent };
    });
    step(`real models loaded on ${info.delegate}, ${info.frames} frames in 3 s, slow mode ${info.slow}, screen "${info.title}"`);
    assert.ok(info.frames > 5, 'detection loop runs');
    assert.equal(info.title, 'ก่อนเริ่ม');
    await page.screenshot({ path: join(shots, '00-real-camera-setup.png') });
    await ctx.close();
  }

  // ------------------------------------------- 2. full session, fake body
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  watch(page);
  await page.clock.install();
  await page.addInitScript(() => {
    // Made-up landmarks (raw camera coordinates; person's right = image left).
    const P = { nose: 0, lEar: 7, rEar: 8, lSh: 11, rSh: 12, lWr: 15, rWr: 16, lIdx: 19, rIdx: 20 };
    const sw = 0.2, cx = 0.5, sy = 0.55;
    const rest = { l: { x: cx + sw / 2 + 0.02, y: sy + 0.3 }, r: { x: cx - sw / 2 - 0.02, y: sy + 0.3 } };
    function pose({ l = rest.l, r = rest.r } = {}) {
      const lm = Array.from({ length: 33 }, () => ({ x: 0.5, y: 0.5, visibility: 0.2 }));
      const set = (i, x, y) => (lm[i] = { x, y, visibility: 0.99 });
      set(P.nose, cx, sy - 0.17); set(P.lEar, cx + 0.05, sy - 0.19); set(P.rEar, cx - 0.05, sy - 0.19);
      set(P.lSh, cx + sw / 2, sy); set(P.rSh, cx - sw / 2, sy);
      set(P.lWr, l.x, l.y); set(P.lIdx, l.x, l.y - 0.03); set(P.rWr, r.x, r.y); set(P.rIdx, r.x, r.y - 0.03);
      return lm;
    }
    function hand(x, y, n) {
      const raised = [n >= 5, n >= 1, n >= 2, n >= 3, n >= 4];
      const lm = Array.from({ length: 21 }, () => ({ x, y, z: 0 }));
      const at = (i, dx, dy) => (lm[i] = { x: x + dx, y: y + dy, z: 0 });
      at(1, -0.02, -0.02); at(2, -0.035, -0.04); at(3, -0.045, -0.055);
      if (raised[0]) at(4, -0.075, -0.07); else at(4, 0, -0.06);
      [-0.02, 0, 0.02, 0.04].forEach((dx, f) => {
        const b = 5 + f * 4;
        at(b, dx, -0.08); at(b + 1, dx, -0.11);
        if (raised[f + 1]) { at(b + 2, dx, -0.14); at(b + 3, dx, -0.17); } else { at(b + 2, dx, -0.09); at(b + 3, dx, -0.07); }
      });
      return lm;
    }
    const g = (shape) => ({ categoryName: shape === 'fist' ? 'Closed_Fist' : 'Open_Palm', score: 0.9 });
    /** Both hands, held up in front of the chest, with n fingers in total or given shapes. */
    function hands({ total = null, left = null, right = null, lPos, rPos } = {}) {
      const L = lPos || { x: 0.62, y: 0.55 }, R = rPos || { x: 0.38, y: 0.55 };
      let ln = 0, rn = 0;
      if (total !== null) { rn = Math.min(5, total); ln = total - rn; }
      if (left) ln = left === 'fist' ? 0 : 5;
      if (right) rn = right === 'fist' ? 0 : 5;
      return {
        pose: pose({ l: { x: L.x, y: L.y + 0.04 }, r: { x: R.x, y: R.y + 0.04 } }),
        hands: [
          { landmarks: hand(L.x, L.y + 0.04, ln), handedness: 'Right', gesture: left ? g(left) : null },
          { landmarks: hand(R.x, R.y + 0.04, rn), handedness: 'Left', gesture: right ? g(right) : null },
        ],
      };
    }
    window.__fake = { pose, hand, hands, sw, cx, sy, rest };
  });
  await page.goto(`${base}/?test`);
  await page.evaluate(() => {
    localStorage.clear();
    window.__brainGym.store.load();
    window.__brainGym.store.data.settings.minutes = 2;
    document.querySelector('#stage').style.background = '#5a5148 url(/test/backdrop.jpg) center/cover';
  });
  const app = (fn, arg) => page.evaluate(fn, arg);
  const inject = (expr) => page.evaluate(`window.__brainGym.app.vision.inject(${expr})`);
  const run = (ms) => page.clock.runFor(ms);
  const title = () => page.textContent('#hud-title');

  await page.screenshot({ path: join(shots, '01-home.png') });
  await page.click('#go-play');
  await page.screenshot({ path: join(shots, '02-safety.png') });
  await page.click('#ready');
  await run(500);

  step('setup: too close, then framed right');
  await inject('{ pose: (() => { const p = __fake.pose(); p[11].x = 0.8; p[12].x = 0.2; return p; })() }');
  await run(600);
  assert.match(await page.textContent('#panel'), /ใกล้/);
  await inject('{ pose: __fake.pose() }');
  await run(800);
  await page.screenshot({ path: join(shots, '03-setup.png') });
  await run(3000);
  assert.equal(await title(), 'วัดระยะเอื้อม');

  step('calibration: arms out to the sides and up');
  const { sw, cx, sy } = await app(() => __fake);
  const calPoses = [
    `{ pose: __fake.pose({ l: { x: ${cx + sw / 2 + 0.26}, y: ${sy} } }) }`,
    `{ pose: __fake.pose({ l: { x: ${cx + sw / 2}, y: ${sy - 0.16} } }) }`,
    `{ pose: __fake.pose({ r: { x: ${cx - sw / 2 - 0.24}, y: ${sy} } }) }`,
    `{ pose: __fake.pose({ r: { x: ${cx - sw / 2}, y: ${sy - 0.14} } }) }`,
  ];
  await run(2100);
  for (const [i, p] of calPoses.entries()) {
    await inject(p);
    await run(3000);
    if (i === 0) await page.screenshot({ path: join(shots, '04-calibration.png') });
    await run(4000);
  }
  await inject('{ pose: __fake.pose() }');
  await run(500);
  const reach = await app(() => window.__brainGym.store.data.reach);
  step(`reach saved: left ${reach.left.side.toFixed(2)}/${reach.left.up.toFixed(2)}, right ${reach.right.side.toFixed(2)}/${reach.right.up.toFixed(2)} shoulder widths`);
  assert.ok(Math.abs(reach.left.side - 0.26 / sw) < 0.05);
  assert.equal(await title(), 'อบอุ่นร่างกาย');

  step('warm-up: three slow raises');
  const up = `{ pose: __fake.pose({ l: { x: ${cx + 0.15}, y: ${sy - 0.15} }, r: { x: ${cx - 0.15}, y: ${sy - 0.15} } }) }`;
  for (let i = 0; i < 3; i++) {
    await inject(up);
    await run(1200);
    if (i === 1) await page.screenshot({ path: join(shots, '05-warmup.png') });
    await inject('{ pose: __fake.pose() }');
    await run(1200);
  }
  assert.equal(await title(), 'ชูนิ้วตอบ');
  await page.screenshot({ path: join(shots, '06-intro.png') });
  await page.click('#btn-skip');

  step('A ชูนิ้วตอบ: 7 right, 1 wrong');
  for (let i = 0; i < 8; i++) {
    await inject('{ pose: __fake.pose(), hands: [] }');
    await run(1300);
    const answer = await app(() => window.__brainGym.app.step.q.answer);
    const shown = i === 3 ? (answer + 1) % 11 : answer;
    await inject(`__fake.hands({ total: ${shown} })`);
    await run(900);
    if (i === 0) await page.screenshot({ path: join(shots, '07-finger-math.png') });
    await run(800);
    if (i === 0) await page.screenshot({ path: join(shots, '08-finger-right.png') });
    await run(2500);
  }
  let r = await app(() => window.__brainGym.app.results.at(-1));
  step(`   → ${r.correct}/${r.total}`);
  assert.equal(r.id, 'finger');
  assert.equal(r.correct, 7);
  assert.equal(r.total, 8);
  assert.equal(await title(), 'พักสักครู่');
  await page.click('#btn-skip');
  await page.click('#btn-skip'); // intro

  step('B กำ-แบ: follow the drum for 2 minutes (miss a few on purpose)');
  let beats = 0;
  for (let t = 0; t < 125000; t += 250) {
    const exp = await app(() => window.__brainGym.app.step.expected);
    const n = await app(() => window.__brainGym.app.step.beat);
    if (n !== beats) beats = n;
    if (exp && !(n >= 10 && n <= 12)) {
      await inject(`__fake.hands({ left: '${exp.left}', right: '${exp.right}' })`);
    } else {
      await inject(`__fake.hands({ left: 'open', right: 'open' })`);
    }
    await run(250);
    if (t === 20000) await page.screenshot({ path: join(shots, '09-fist-palm.png') });
    if ((await title()) !== 'กำ-แบ สลับมือ') break;
  }
  r = await app(() => window.__brainGym.app.results.at(-1));
  step(`   → ${r.correct}/${r.total} beats, ended at ${r.bpm} bpm`);
  assert.equal(r.id, 'fistpalm');
  assert.ok(r.total > 50 && r.correct >= r.total - 4, 'only the missed beats are wrong');
  await page.click('#btn-skip');
  await page.click('#btn-skip');

  step('C ตลาดลอยฟ้า: grab the list items, one wrong grab');
  await inject('{ pose: __fake.pose(), hands: [] }');
  await run(3000);
  await page.screenshot({ path: join(shots, '10-market-list.png') });
  await run(5500);
  let wrongDone = false;
  let shotTaken = false;
  for (let t = 0; t < 130000; t += 300) {
    const s = await app(() => {
      const st = window.__brainGym.app.step;
      if (!st || st.id !== 'market') return null;
      const a = (st.active || []).find((x) => x.state === 'wait' && (st.listNames.has(x.item.name) || !x.tried));
      return a ? { x: a.pos.x, y: a.pos.y, want: st.listNames.has(a.item.name), name: a.item.name } : { none: true, phase: st.phase };
    });
    if (!s) break;
    if (s.none) {
      await inject('{ pose: __fake.pose(), hands: [] }');
      await run(300);
      continue;
    }
    if (!s.want && wrongDone) {
      await app((name) => { window.__brainGym.app.step.active.forEach((x) => { if (x.item.name === name) x.tried = true; }); }, s.name);
      continue;
    }
    if (!s.want) wrongDone = true;
    const pos = `{ x: ${s.x}, y: ${s.y + 0.08} }`;
    const sideKey = s.x > 0.5 ? 'l' : 'r';
    const handsExpr = (shape) => sideKey === 'l'
      ? `__fake.hands({ left: '${shape}', right: 'open', lPos: ${pos}, rPos: { x: 0.3, y: 0.8 } })`
      : `__fake.hands({ right: '${shape}', left: 'open', rPos: ${pos}, lPos: { x: 0.7, y: 0.8 } })`;
    await inject(handsExpr('open'));
    await run(300);
    if (!shotTaken) { await page.screenshot({ path: join(shots, '11-market-reach.png') }); shotTaken = true; }
    await inject(handsExpr('fist'));
    await run(300);
    await inject('{ pose: __fake.pose(), hands: [] }');
    await run(300);
  }
  r = await app(() => window.__brainGym.app.results.at(-1));
  step(`   → got ${r.hits}, wrong grabs ${r.wrongs}, accuracy ${Math.round(r.accuracy * 100)}%`);
  assert.equal(r.id, 'market');
  assert.equal(r.wrongs, 1);
  assert.ok(r.hits >= 6);
  await page.click('#btn-skip');
  await page.click('#btn-skip');

  step('D แม่ค้าบอกว่า: act only on "แม่ค้าบอกว่า", one slip');
  const act = {
    raiseRight: `{ r: { x: ${cx - sw / 2}, y: ${sy - 0.12} } }`,
    raiseLeft: `{ l: { x: ${cx + sw / 2}, y: ${sy - 0.12} } }`,
    raiseBoth: `{ l: { x: ${cx + sw / 2}, y: ${sy - 0.12} }, r: { x: ${cx - sw / 2}, y: ${sy - 0.12} } }`,
    touchNose: `{ r: { x: ${cx}, y: ${sy - 0.12} } }`,
    rightToLeftEar: `{ r: { x: ${cx + 0.05}, y: ${sy - 0.16} } }`,
    leftToRightEar: `{ l: { x: ${cx - 0.05}, y: ${sy - 0.16} } }`,
  };
  let slipped = false;
  let simonShot = false;
  for (let t = 0; t < 140000; t += 250) {
    const s = await app(() => {
      const st = window.__brainGym.app.step;
      return st && st.id === 'simon' ? { state: st.state, cmd: st.cmd } : null;
    });
    if (!s) break;
    if (s.state === 'cmd' && (s.cmd.says || !slipped)) {
      if (!s.cmd.says) slipped = true;
      await inject(`{ pose: __fake.pose(${act[s.cmd.action]}) }`);
      await run(300);
      if (!simonShot && s.cmd.says) { await page.screenshot({ path: join(shots, '12-simon.png') }); simonShot = true; }
      await run(500);
    } else {
      await inject('{ pose: __fake.pose() }');
      await run(250);
    }
  }
  r = await app(() => window.__brainGym.app.results.at(-1));
  step(`   → ${r.correct}/${r.total}`);
  assert.equal(r.id, 'simon');
  assert.equal(r.total, 10);
  assert.equal(r.correct, slipped ? 9 : 10);

  step('results and saved progress');
  await page.waitForSelector('#done');
  await page.screenshot({ path: join(shots, '13-results.png') });
  const saved = await app(() => window.__brainGym.store.data);
  assert.equal(saved.sessions.length, 1);
  assert.equal(saved.days.length, 1);
  step(`   levels now ${JSON.stringify(saved.levels)}`);
  assert.equal(saved.levels.finger, 2, '7/8 = 88% → up a level');

  step('auto-pause when the person leaves the picture');
  await page.click('#done');
  await page.evaluate(() => window.__brainGym.startSession());
  await inject('{ pose: __fake.pose() }');
  await run(4000);
  await page.evaluate(() => { const a = window.__brainGym.app; a.steps = a.steps.filter((s) => s.id === 'simon'); a.runNext(); });
  await inject('{ pose: null }');
  await run(5000);
  assert.equal(await page.isVisible('#paused'), true);
  await page.screenshot({ path: join(shots, '14-auto-pause.png') });
  await page.click('#btn-quit');

  step('caregiver page');
  await page.click('#go-care');
  await page.screenshot({ path: join(shots, '15-caregiver.png'), fullPage: true });
  assert.match(await page.textContent('#page'), /สรุป 7 วันล่าสุด/);

  step('phone-size home has no sideways scroll');
  await page.setViewportSize({ width: 390, height: 844 });
  await page.click('#back');
  const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  assert.ok(overflow <= 0, `sideways scroll ${overflow}px`);
  await page.screenshot({ path: join(shots, '16-home-phone.png'), fullPage: true });

  const real = errors.filter((e) => !/favicon|404/.test(e));
  assert.deepEqual(real, [], 'no page errors');
  console.log('\nALL CHECKS PASSED');
} catch (e) {
  console.error('\nFAILED:', e.message);
  if (errors.length) console.error(errors.join('\n'));
  process.exitCode = 1;
} finally {
  await browser.close();
  server.close();
}
