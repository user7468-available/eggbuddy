// Every part of a session is a "step" with start(), update(), draw() and
// skip(). Steps talk to the app only through `app` (see app.js): its clock
// (which stops while paused), the on-screen HUD, speech, sound and vision.
import {
  framingCheck, ReachCalibrator, RaiseCounter, HoldTimer, mathQuestion, totalFingers,
  assignHands, handShape, bpmForLevel, expectedOnBeat, judgeBeat, shoppingRound,
  reachTarget, simonCommands, doingAction, anyAction, shoulderWidth, P, dist, clamp,
} from './logic.js';
import { drawHand, drawGlowDot, drawHoldRing, drawBubble, drawFrameGuide } from './draw.js';

const SHAPE_EMOJI = { fist: '✊', open: '🖐️' };
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** Shared bits: hands/pose overlays and the finish call. */
class Step {
  constructor(app) {
    this.app = app;
    this.done = false;
  }
  get t() {
    return this.app.time();
  }
  finish(result = {}) {
    if (this.done) return;
    this.done = true;
    this.app.stepDone(this, result);
  }
  skip() {
    this.finish({ skipped: true });
  }
  drawHands(g, colorFor = () => '#7CF7E3') {
    const { hands, pose } = this.app.vision;
    const sides = assignHands(hands, pose);
    for (const side of ['left', 'right']) {
      const h = sides[side];
      if (h) drawHand(g, this.app.map, h.landmarks, colorFor(side, h));
    }
    return sides;
  }
  drawWrists(g, color = '#7CF7E3') {
    const pose = this.app.vision.pose;
    if (!pose) return;
    for (const i of [P.leftWrist, P.rightWrist]) {
      if ((pose[i].visibility ?? 1) > 0.4) drawGlowDot(g, this.app.map.pt(pose[i]), 34, color);
    }
  }
}

// ======================================================= setup: framing

export class SetupStep extends Step {
  title = 'ก่อนเริ่ม';
  start() {
    this.app.vision.need = { pose: true, hands: false };
    this.okSince = null;
    this.render(framingCheck(null));
    this.app.say('ขยับให้เห็นศีรษะ ไหล่ และมือทั้งสองข้างในภาพนะคะ');
  }
  render(check) {
    const ui = this.app.ui;
    ui.title(this.title);
    ui.pills([]);
    ui.bubble(null);
    ui.panel(`
      <div class="check">✅ นั่งบนเก้าอี้ที่มั่นคง</div>
      <div class="check">✅ เปิดกล้องแล้ว</div>
      <div class="check">${check.ok ? '✅' : '⏳'} ${esc(check.hint)}</div>
      <p class="muted" style="font-size:18px;margin:0">ให้เห็นศีรษะ ไหล่ และมือทั้งสองข้าง</p>
      ${check.ok ? '<button class="btn primary" style="margin:14px 0 0" data-act="go">เริ่มเลย ▶</button>' : ''}`);
    ui.footer(check.ok ? 'ดีมากค่ะ! อีกสักครู่จะเริ่มเองนะคะ' : 'กรอบจะเป็นสีเขียวเมื่อระยะพอดี');
    ui.onPanel((act) => act === 'go' && this.finish());
  }
  update() {
    const check = framingCheck(this.app.vision.pose);
    if (check.ok !== this.lastOk || check.hint !== this.lastHint) {
      this.lastOk = check.ok;
      this.lastHint = check.hint;
      this.render(check);
      if (check.ok) this.app.say('ระยะพอดีแล้วค่ะ');
    }
    if (check.ok) {
      this.okSince ??= this.t;
      if (this.t - this.okSince > 2500) this.finish();
    } else {
      this.okSince = null;
    }
  }
  draw(g) {
    drawFrameGuide(g, this.app.map, !!this.lastOk);
    this.drawWrists(g);
  }
}

// ==================================================== calibration (30 s)

const CAL_STEPS = [
  { side: 'left', text: 'กางแขนซ้ายออกด้านข้าง ให้สุดเท่าที่สบาย', label: 'แขนซ้ายด้านข้าง' },
  { side: 'left', text: 'ยกแขนซ้ายไปข้างหน้า แล้วยกขึ้นให้สูงเท่าที่สบาย', label: 'แขนซ้ายด้านหน้า' },
  { side: 'right', text: 'กางแขนขวาออกด้านข้าง ให้สุดเท่าที่สบาย', label: 'แขนขวาด้านข้าง' },
  { side: 'right', text: 'ยกแขนขวาไปข้างหน้า แล้วยกขึ้นให้สูงเท่าที่สบาย', label: 'แขนขวาด้านหน้า' },
];
const CAL_MS = 7000;

export class CalibrateStep extends Step {
  title = 'วัดระยะเอื้อม';
  start() {
    this.app.vision.need = { pose: true, hands: false };
    this.cal = new ReachCalibrator();
    this.t0 = this.t + 2000; // two seconds to read the first line
    this.index = -1;
    this.app.ui.title(this.title);
    this.app.ui.panel(null);
    this.app.ui.bubble('วัดระยะเอื้อมของคุณ 30 วินาที<small>ขยับช้า ๆ ไม่ต้องฝืนนะคะ</small>');
    this.app.say('มาวัดระยะเอื้อมกันค่ะ ขยับช้า ๆ ไม่ต้องฝืนนะคะ');
  }
  update() {
    if (this.t < this.t0) return;
    const i = Math.floor((this.t - this.t0) / CAL_MS);
    if (i >= CAL_STEPS.length) {
      this.app.store.setReach(this.cal.result());
      this.app.say('เรียบร้อยค่ะ วางแขนลงได้เลย');
      this.finish({ reach: this.cal.result() });
      return;
    }
    if (i !== this.index) {
      this.index = i;
      this.app.ui.bubble(esc(CAL_STEPS[i].text));
      this.app.say(CAL_STEPS[i].text);
      this.app.ui.footer(CAL_STEPS.map((s, k) => `${k < i ? '✓' : k === i ? '▶' : '·'} ${s.label}`).join('  '));
    }
    const left = Math.ceil((this.t0 + CAL_STEPS.length * CAL_MS - this.t) / 1000);
    this.app.ui.pills([`${left} วิ`]);
    this.cal.add(this.app.vision.pose);
  }
  draw(g) {
    const pose = this.app.vision.pose;
    if (!pose || this.index < 0) return;
    const s = CAL_STEPS[this.index];
    const wrist = s.side === 'left' ? P.leftWrist : P.rightWrist;
    drawGlowDot(g, this.app.map.pt(pose[wrist]), 44, '#FFB300');
  }
  skip() {
    this.app.store.setReach(this.cal.result());
    this.finish({ skipped: true });
  }
}

// ========================================================= warm-up (3x)

export class WarmupStep extends Step {
  title = 'อบอุ่นร่างกาย';
  start() {
    this.app.vision.need = { pose: true, hands: false };
    this.counter = new RaiseCounter();
    this.t0 = this.t;
    this.phase = null;
    this.app.ui.title(this.title);
    this.app.ui.panel(null);
    this.app.ui.footer('ช้า ๆ สบาย ๆ ไม่ต้องรีบนะคะ');
  }
  update() {
    const n = this.counter.add(this.app.vision.pose);
    this.app.ui.pills([`ครั้งที่ ${Math.min(n + 1, 3)} / 3`]);
    if (n >= 3 || this.t - this.t0 > 75000) {
      this.app.say('เยี่ยมเลยค่ะ ร่างกายพร้อมแล้ว');
      this.finish({ raises: n });
      return;
    }
    const phase = this.counter.up ? 'down' : 'up';
    if (phase !== this.phase) {
      this.phase = phase;
      const text = phase === 'up'
        ? 'ค่อย ๆ ยกแขนทั้งสองข้างขึ้น… หายใจเข้า'
        : 'ค่อย ๆ วางแขนลง… หายใจออก';
      this.app.ui.bubble(esc(text));
      this.app.say(text);
    }
  }
  draw(g) {
    this.drawWrists(g);
  }
}

// ============================================ intro card before a game

export class IntroStep extends Step {
  constructor(app, game) {
    super(app);
    this.game = game;
  }
  start() {
    const { game } = this;
    this.app.vision.need = { pose: true, hands: false };
    this.app.ui.title(game.title);
    this.app.ui.pills([`ด่าน ${game.level}`]);
    this.app.ui.bubble(`${game.emoji} ${esc(game.title)}<small>${esc(game.how)}</small>`);
    this.app.ui.panel(null);
    this.app.say(`${game.title}. ${game.how}`);
    this.until = this.t + 9000;
  }
  update() {
    const left = Math.ceil((this.until - this.t) / 1000);
    this.app.ui.footer(`เริ่มใน ${Math.max(0, left)} วินาที · กด "ข้าม" เพื่อเริ่มเลย`);
    if (this.t >= this.until) this.finish();
  }
  draw() {}
  skip() {
    this.finish();
  }
}

// =================================================== short rest

export class RestStep extends Step {
  start() {
    this.app.vision.need = { pose: true, hands: false };
    this.app.ui.title('พักสักครู่');
    this.app.ui.pills([]);
    this.app.ui.panel(null);
    this.app.ui.bubble('☕ พักหายใจสักครู่<small>ดื่มน้ำได้นะคะ</small>');
    this.app.say('พักหายใจสักครู่นะคะ');
    this.until = this.t + 8000;
  }
  update() {
    this.app.ui.footer(`เกมต่อไปใน ${Math.max(0, Math.ceil((this.until - this.t) / 1000))} วินาที`);
    if (this.t >= this.until) this.finish();
  }
  draw() {}
  skip() {
    this.finish();
  }
}

// ======================================================================
//                               GAMES
// ======================================================================

class Game extends Step {
  constructor(app, level) {
    super(app);
    this.level = level;
    this.correct = 0;
    this.total = 0;
  }
  get timeUp() {
    return this.t - this.t0 >= this.app.gameMs;
  }
  end(extra = {}) {
    const accuracy = this.total ? this.correct / this.total : 0;
    this.finish({ id: this.id, level: this.level, correct: this.correct, total: this.total, accuracy, ...extra });
  }
  skip() {
    this.end({ skipped: true });
  }
}

// ---------------------------------------------------- A: ชูนิ้วตอบ

export class FingerMathGame extends Game {
  id = 'finger';
  title = 'ชูนิ้วตอบ';
  emoji = '✋';
  how = 'ชูนิ้วตอบคำถาม ใช้ได้ทั้งสองมือ ค้างไว้จนวงกลมเต็ม';
  questions = 8;

  start() {
    this.app.vision.need = { pose: true, hands: true };
    this.t0 = this.t;
    this.hold = new HoldTimer(1500);
    this.app.ui.panel(null);
    this.app.ui.footer('ชูนิ้วค้างไว้ วงกลมเต็มแล้วจะตอบเอง');
    this.ask();
  }
  ask() {
    if (this.total >= this.questions || this.timeUp) return this.end();
    this.q = mathQuestion(this.level, this.app.rng);
    this.state = 'ask';
    this.readyAt = this.t + 1200; // time to read before fingers count
    this.hold.reset();
    this.h = null;
    this.app.ui.bubble(esc(this.q.text));
    this.app.say(this.q.say);
    this.pills();
  }
  pills() {
    this.app.ui.pills([`ข้อ ${Math.min(this.total + 1, this.questions)}/${this.questions}`, `⭐ ${this.correct}`]);
  }
  update() {
    if (this.state === 'ask') {
      if (this.t < this.readyAt) return;
      this.h = this.hold.update(totalFingers(this.app.vision.hands), this.t);
      if (this.h.locked) {
        this.total++;
        const ok = this.h.value === this.q.answer;
        if (ok) {
          this.correct++;
          this.app.good('ถูกต้องค่ะ! 🎉');
        } else {
          this.app.soft(`คำตอบคือ ${this.q.answer} ค่ะ`, `ไม่เป็นไรค่ะ คำตอบคือ ${this.q.answer}`);
        }
        this.state = 'shown';
        this.until = this.t + 2400;
        this.pills();
      }
    } else if (this.t >= this.until) {
      this.ask();
    }
  }
  draw(g) {
    const sides = this.drawHands(g);
    if (this.state !== 'ask' || !this.h || this.h.value === null) return;
    const map = this.app.map;
    // Ring between the hands, or in the middle.
    const pts = Object.values(sides).map((h) => map.pt(h.landmarks[9]));
    const x = pts.length ? pts.reduce((s, p) => s + p.x, 0) / pts.length : map.W / 2;
    const y = clamp(pts.length ? Math.min(...pts.map((p) => p.y)) - 90 : map.H / 2, 200, map.H - 120);
    drawHoldRing(g, x, y, Math.min(70, map.H * 0.09), this.h.progress, this.h.value);
  }
}

// ------------------------------------------------ B: กำ-แบ สลับมือ

export class FistPalmGame extends Game {
  id = 'fistpalm';
  title = 'กำ-แบ สลับมือ';
  emoji = '✊';
  how = 'มือหนึ่งกำ อีกมือแบ เมื่อกลองดังให้สลับมือ';

  start() {
    this.app.vision.need = { pose: true, hands: true };
    this.t0 = this.t;
    this.bpm = bpmForLevel(this.level);
    this.maxBpm = Math.min(70, this.bpm + 10);
    this.beat = 0;
    this.nextBeat = this.t + 3500;
    this.samples = [];
    this.pending = [];
    this.run = 0;
    this.shapes = {};
    this.app.ui.panel(null);
    this.app.ui.bubble(`เตรียมตัว… มือขวากำ ${SHAPE_EMOJI.fist} มือซ้ายแบ ${SHAPE_EMOJI.open}`);
    this.app.say('เตรียมตัวค่ะ มือขวากำ มือซ้ายแบ');
    this.app.ui.footer('มือหนึ่งกำ อีกมือแบ · สลับทุกครั้งที่กลองดัง');
    this.pills();
  }
  get interval() {
    return 60000 / this.bpm;
  }
  pills() {
    this.app.ui.pills([`🥁 ${this.bpm} ครั้ง/นาที`, `ถูก ${this.correct}`]);
  }
  update() {
    const { hands, pose } = this.app.vision;
    const sides = assignHands(hands, pose);
    this.shapes = {
      left: sides.left ? handShape(sides.left.landmarks, sides.left.gesture) : null,
      right: sides.right ? handShape(sides.right.landmarks, sides.right.gesture) : null,
    };
    this.samples.push({ t: this.t, ...this.shapes });
    while (this.samples.length && this.samples[0].t < this.t - 6000) this.samples.shift();

    if (this.t >= this.nextBeat && !this.timeUp) {
      const exp = expectedOnBeat(this.beat);
      this.app.sound.drum();
      this.pending.push({ t: this.nextBeat, n: this.beat, exp, interval: this.interval });
      this.expected = exp;
      this.beatFlash = this.t;
      this.app.ui.bubble(this.beat < 2 ? 'ตุ้ม! สลับมือ (ลองก่อน)' : 'ตุ้ม! สลับมือ');
      this.beat++;
      this.nextBeat += this.interval;
    }
    for (const b of this.pending.slice()) {
      if (this.t < b.t + b.interval * 0.7) continue;
      this.pending.shift();
      if (b.n < 2) continue; // two practice beats
      this.total++;
      if (judgeBeat(this.samples, b.t, b.interval, b.exp)) {
        this.correct++;
        this.run++;
        this.app.sound.pop();
        if (this.run % 6 === 0 && this.bpm < this.maxBpm) {
          this.bpm = Math.min(this.maxBpm, this.bpm + 2);
          this.app.say('เก่งมาก เร็วขึ้นอีกนิดนะคะ');
        }
      } else {
        this.run = 0;
      }
      this.pills();
    }
    if (this.timeUp && !this.pending.length) this.end({ bpm: this.bpm });
  }
  draw(g) {
    const map = this.app.map;
    const exp = this.expected;
    this.drawHands(g, (side) =>
      exp && this.shapes[side] === exp[side] ? '#66E07A' : '#7CF7E3');
    if (!exp) return;
    // Mirrored picture: the person's right hand is on the screen's right.
    const r = Math.min(64, map.H * 0.09);
    const y = map.H * 0.42;
    drawBubble(g, map.W - r * 1.8, y, r, SHAPE_EMOJI[exp.right], { ring: this.shapes.right === exp.right ? '#43A047' : null });
    drawBubble(g, r * 1.8, y, r, SHAPE_EMOJI[exp.left], { ring: this.shapes.left === exp.left ? '#43A047' : null });
    g.save();
    g.font = `700 ${Math.round(r * 0.42)}px ${getComputedStyle(document.body).fontFamily}`;
    g.fillStyle = '#fff';
    g.textAlign = 'center';
    g.shadowColor = '#000';
    g.shadowBlur = 6;
    g.fillText('มือขวา', map.W - r * 1.8, y + r * 1.6);
    g.fillText('มือซ้าย', r * 1.8, y + r * 1.6);
    g.restore();
    // Beat light.
    const since = this.t - (this.beatFlash ?? -1e9);
    if (since < 300) drawGlowDot(g, { x: map.W / 2, y: map.H * 0.3 }, 60 * (1 - since / 300) + 20, '#FFB300');
  }
}

// ---------------------------------------------- C: ตลาดลอยฟ้า

const STUDY_MS = 8000;
const FLY_IN = 2600;
const WAIT = 8000;
const FLY_OUT = 2200;

export class MarketGame extends Game {
  id = 'market';
  title = 'ตลาดลอยฟ้า';
  emoji = '🧺';
  how = 'จำรายการของ แล้วเอื้อมมือไปกำหยิบเฉพาะของในรายการ';

  start() {
    this.app.vision.need = { pose: true, hands: true };
    this.t0 = this.t;
    this.round = 0;
    this.hits = 0;
    this.wrongs = 0;
    this.listTotal = 0;
    this.bySide = { left: { hit: 0, tried: 0 }, right: { hit: 0, tried: 0 } };
    this.lastOpen = { left: -1e9, right: -1e9 };
    this.newRound();
  }
  newRound() {
    this.round++;
    const r = shoppingRound(this.level, this.app.rng);
    this.list = r.list;
    this.listNames = new Set(r.list.map((i) => i.name));
    this.queue = r.queue.map((item) => ({ item, retried: false }));
    this.listTotal += r.list.length;
    this.got = 0;
    this.active = [];
    this.nextSide = 'left';
    this.phase = 'study';
    this.studyEnd = this.t + STUDY_MS;
    this.app.ui.bubble(null);
    this.app.ui.panel(`<div style="font-size:26px;font-weight:800;text-align:center">จำรายการนี้ไว้นะคะ</div>
      <div class="list-cards">${r.list.map((i) => `<div><span>${i.emoji}</span>${esc(i.name)}</div>`).join('')}</div>`);
    this.app.say(`จำรายการนี้นะคะ ${r.list.map((i) => i.name).join(' ')}`);
    this.app.ui.footer('อีกสักครู่ของจะลอยมา เอื้อมมือไปแล้วกำมือเพื่อหยิบ');
    this.pills();
  }
  pills() {
    this.app.ui.pills([`รอบ ${this.round}`, `🧺 ${this.got} / ${this.list.length}`]);
  }
  update() {
    const t = this.t;
    if (this.phase === 'study') {
      this.app.ui.pills([`จำ ${this.list.length} อย่าง`, `${Math.ceil((this.studyEnd - t) / 1000)} วิ`]);
      if (t >= this.studyEnd) {
        this.phase = 'play';
        this.app.ui.panel(null);
        this.app.ui.bubble('หยิบเฉพาะของในรายการนะคะ');
        this.app.say('หยิบเฉพาะของในรายการนะคะ');
        this.nextSpawn = t + 800;
        this.pills();
      }
      return;
    }
    const pose = this.app.vision.pose;
    // Spawn: at most two items at once, one per side.
    if (pose && this.queue.length && this.active.length < 2 && t >= this.nextSpawn) {
      const side = this.active.some((a) => a.side === this.nextSide)
        ? (this.nextSide === 'left' ? 'right' : 'left')
        : this.nextSide;
      this.nextSide = side === 'left' ? 'right' : 'left';
      const entry = this.queue.shift();
      const target = reachTarget(pose, this.app.store.reach(), side, this.app.rng);
      // Person's left is the image's right (larger raw x).
      const from = { x: side === 'left' ? 1.12 : -0.12, y: target.y };
      this.active.push({ ...entry, side, target, from, pos: { ...from }, born: t, state: 'in' });
      this.nextSpawn = t + 1600;
    }
    this.grabCheck();
    for (const a of this.active) this.move(a, t);
    this.active = this.active.filter((a) => !a.gone);
    if (!this.active.length && !this.queue.length) {
      if (this.timeUp || this.round >= 2) this.end(this.extra());
      else this.newRound();
    } else if (this.timeUp && !this.active.some((a) => a.state === 'grabbed' || a.state === 'reject')) {
      this.end(this.extra());
    }
  }
  extra() {
    // A wrong grab costs half a right one; never below zero.
    this.total = this.listTotal;
    this.correct = clamp(this.hits - this.wrongs * 0.5, 0, this.listTotal);
    return { hits: this.hits, wrongs: this.wrongs, bySide: this.bySide };
  }
  move(a, t) {
    const ease = (k) => 1 - Math.pow(1 - clamp(k, 0, 1), 3);
    const age = t - a.born;
    if (a.state === 'in') {
      const k = ease(age / FLY_IN);
      a.pos = { x: a.from.x + (a.target.x - a.from.x) * k, y: a.target.y };
      if (age >= FLY_IN) {
        a.state = 'wait';
        a.waitStart = t;
      }
    } else if (a.state === 'wait') {
      a.pos = { x: a.target.x, y: a.target.y + Math.sin((t - a.waitStart) / 500) * 0.01 };
      if (t - a.waitStart >= WAIT) {
        a.state = 'out';
        a.outStart = t;
        if (this.listNames.has(a.item.name)) {
          this.bySide[a.side].tried++;
          if (!a.retried) this.queue.push({ item: a.item, retried: true }); // one more chance
        }
      }
    } else if (a.state === 'out') {
      const k = clamp((t - a.outStart) / FLY_OUT, 0, 1);
      a.pos = { x: a.target.x + (a.from.x - a.target.x) * k * k, y: a.target.y };
      if (k >= 1) a.gone = true;
    } else if (a.state === 'grabbed' || a.state === 'reject') {
      if (t - a.endStart > 900) a.gone = true;
    }
  }
  grabCheck() {
    const { hands, pose } = this.app.vision;
    const sides = assignHands(hands, pose);
    const map = this.app.map;
    const r = this.radius();
    this.hover = new Set();
    for (const side of ['left', 'right']) {
      const h = sides[side];
      if (!h) continue;
      const shape = handShape(h.landmarks, h.gesture);
      if (shape === 'open' || shape === null) this.lastOpen[side] = this.t;
      const hp = map.pt(h.landmarks[9]);
      for (const a of this.active) {
        if (a.state !== 'in' && a.state !== 'wait') continue;
        const ap = map.pt(a.pos);
        if (Math.hypot(ap.x - hp.x, ap.y - hp.y) > r * 1.35) continue;
        this.hover.add(a);
        // A grab = the hand closes while over the item (not a fist held all along).
        if (shape === 'fist' && this.t - this.lastOpen[side] < 1500) this.grab(a);
      }
    }
  }
  grab(a) {
    a.endStart = this.t;
    if (this.listNames.has(a.item.name)) {
      a.state = 'grabbed';
      this.hits++;
      this.got++;
      this.bySide[a.side].hit++;
      this.bySide[a.side].tried++;
      // Already collected? Drop any second copy still waiting in the queue.
      this.queue = this.queue.filter((q) => q.item.name !== a.item.name);
      this.app.good(`ได้${a.item.name}แล้ว! ✓`);
    } else {
      a.state = 'reject';
      this.wrongs++;
      this.app.soft(`${a.item.name} ไม่มีในรายการนะคะ`);
    }
    this.pills();
  }
  radius() {
    const m = this.app.map;
    return clamp(Math.min(m.W, m.H) * 0.08, 40, 80);
  }
  draw(g) {
    const map = this.app.map;
    const r = this.radius();
    this.drawHands(g, (side, h) => {
      const hp = map.pt(h.landmarks[9]);
      const near = this.active?.some((a) => {
        const ap = map.pt(a.pos);
        return Math.hypot(ap.x - hp.x, ap.y - hp.y) < r * 1.35;
      });
      return near ? '#FFB300' : '#7CF7E3';
    });
    if (this.phase !== 'play') return;
    for (const a of this.active) {
      const p = map.pt(a.pos);
      if (a.state === 'grabbed') {
        const k = clamp((this.t - a.endStart) / 900, 0, 1);
        const basket = { x: map.W - 90, y: map.H - 90 };
        drawBubble(g, p.x + (basket.x - p.x) * k, p.y + (basket.y - p.y) * k, r * (1 - 0.5 * k), a.item.emoji, { ring: '#43A047' });
      } else if (a.state === 'reject') {
        const k = clamp((this.t - a.endStart) / 900, 0, 1);
        drawBubble(g, p.x, p.y - k * 120, r, a.item.emoji, { alpha: 1 - k });
      } else {
        drawBubble(g, p.x, p.y, r, a.item.emoji, { ring: this.hover?.has(a) ? '#FFB300' : null });
      }
    }
    drawBubble(g, map.W - 90, map.H - 90, 46, '🧺');
  }
}

// ------------------------------------------------ D: แม่ค้าบอกว่า

export class SimonGame extends Game {
  id = 'simon';
  title = 'แม่ค้าบอกว่า';
  emoji = '🗣️';
  how = 'ทำตามเฉพาะเมื่อได้ยินคำว่า แม่ค้าบอกว่า ถ้าไม่มี ให้อยู่นิ่ง ๆ';
  count = 10;

  start() {
    this.app.vision.need = { pose: true, hands: false };
    this.t0 = this.t;
    this.commands = simonCommands(this.level, this.count, this.app.rng);
    this.i = -1;
    this.app.ui.panel(null);
    this.app.ui.footer('ถ้าไม่มีคำว่า “แม่ค้าบอกว่า” ให้อยู่นิ่ง ๆ');
    this.restStart = this.t;
    this.state = 'rest';
  }
  update() {
    const pose = this.app.vision.pose;
    const t = this.t;
    if (this.state === 'rest') {
      // Wait for hands back down (or 3 s) before the next command.
      if (t - this.restStart > 900 && (!anyAction(pose) || t - this.restStart > 3000)) this.next();
      return;
    }
    if (this.state === 'fb') {
      if (t >= this.until) {
        this.state = 'rest';
        this.restStart = t;
        this.app.ui.bubble('วางมือลงก่อนนะคะ');
      }
      return;
    }
    const c = this.cmd;
    const limit = c.says ? 6000 : 4000;
    if (doingAction(pose, c.action)) {
      this.holdStart ??= t;
      if (t - this.holdStart >= 500) {
        this.total++;
        if (c.says) {
          this.correct++;
          this.app.good('ถูกต้องค่ะ! 👏');
        } else {
          this.app.soft('อุ๊ย แม่ค้าไม่ได้บอกนะคะ', 'อุ๊ย แม่ค้าไม่ได้บอกนะคะ ไม่เป็นไรค่ะ');
        }
        return this.toFeedback();
      }
    } else {
      this.holdStart = null;
    }
    if (t - this.cmdStart >= limit) {
      this.total++;
      if (c.says) {
        this.app.soft('ไม่เป็นไรค่ะ ข้อต่อไปนะคะ');
      } else {
        this.correct++;
        this.app.good('เก่งมาก! อยู่นิ่งได้ถูกต้อง');
      }
      this.toFeedback();
    }
  }
  next() {
    this.i++;
    if (this.i >= this.commands.length || this.timeUp) return this.end();
    this.cmd = this.commands[this.i];
    this.state = 'cmd';
    this.cmdStart = this.t;
    this.holdStart = null;
    this.app.ui.bubble(`“${esc(this.cmd.text)}”`);
    this.app.say(this.cmd.text);
    this.app.ui.pills(['🔊', `ข้อ ${this.i + 1}/${this.commands.length}`, `⭐ ${this.correct}`]);
  }
  toFeedback() {
    this.state = 'fb';
    this.until = this.t + 1800;
    this.app.ui.pills(['🔊', `ข้อ ${this.i + 1}/${this.commands.length}`, `⭐ ${this.correct}`]);
  }
  draw(g) {
    const pose = this.app.vision.pose;
    this.drawWrists(g);
    if (!pose || this.state !== 'cmd' || !this.cmd.says) return;
    // Show where to touch.
    const target = { touchNose: P.nose, rightToLeftEar: P.leftEar, leftToRightEar: P.rightEar }[this.cmd.action];
    if (target !== undefined) drawGlowDot(g, this.app.map.pt(pose[target]), 26, '#FFB300');
  }
}

export const GAME_CLASSES = [FingerMathGame, FistPalmGame, MarketGame, SimonGame];
export { shoulderWidth, dist };
