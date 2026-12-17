// Pure game logic for ยิมสมอง. No DOM, no camera: everything here is tested
// with `npm test` using made-up landmarks.
//
// Coordinates are MediaPipe's normalised image coordinates of the RAW camera
// frame (x 0..1 from the image's left edge, y 0..1 from the top). The screen
// shows the picture mirrored; only drawing code flips x.

// ------------------------------------------------------------------ helpers

export const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
export const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

/** Seeded random numbers so tests (and replays) are repeatable. */
export function makeRng(seed = Date.now()) {
  let s = seed >>> 0 || 1;
  return () => {
    s ^= s << 13;
    s ^= s >>> 17;
    s ^= s << 5;
    return (s >>> 0) / 4294967296;
  };
}
const pick = (rng, arr) => arr[Math.floor(rng() * arr.length)];
const randInt = (rng, lo, hi) => lo + Math.floor(rng() * (hi - lo + 1));
function shuffle(rng, arr) {
  const a = arr.slice();
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

// --------------------------------------------------------------- pose (33)

export const P = {
  nose: 0, leftEar: 7, rightEar: 8,
  leftShoulder: 11, rightShoulder: 12,
  leftWrist: 15, rightWrist: 16,
  leftIndex: 19, rightIndex: 20,
};

const SIDE = {
  left: { shoulder: P.leftShoulder, wrist: P.leftWrist, index: P.leftIndex, ear: P.leftEar },
  right: { shoulder: P.rightShoulder, wrist: P.rightWrist, index: P.rightIndex, ear: P.rightEar },
};
const other = (side) => (side === 'left' ? 'right' : 'left');

const visible = (lm, i, min = 0.5) => lm[i] && (lm[i].visibility ?? 1) >= min;

/** Shoulder width: the ruler every distance is measured in. */
export const shoulderWidth = (lm) => dist(lm[P.leftShoulder], lm[P.rightShoulder]);

/**
 * Is the person framed well? Upper body (head, both shoulders) visible and
 * not too near or too far. Returns { ok, hint } with a Thai hint.
 */
export function framingCheck(lm) {
  if (!lm) return { ok: false, hint: 'ยังมองไม่เห็นตัว ลองนั่งให้อยู่กลางภาพนะคะ' };
  const need = [P.nose, P.leftShoulder, P.rightShoulder];
  if (!need.every((i) => visible(lm, i))) {
    return { ok: false, hint: 'ให้เห็นศีรษะและไหล่ทั้งสองข้างนะคะ' };
  }
  const sw = shoulderWidth(lm);
  if (sw > 0.42) return { ok: false, hint: 'ใกล้ไปนิด ถอยห่างจากกล้องอีกหน่อยค่ะ' };
  if (sw < 0.12) return { ok: false, hint: 'ไกลไปนิด ขยับเข้ามาใกล้กล้องอีกหน่อยค่ะ' };
  const mid = (lm[P.leftShoulder].x + lm[P.rightShoulder].x) / 2;
  if (mid < 0.25 || mid > 0.75) return { ok: false, hint: 'ขยับให้อยู่ตรงกลางภาพอีกนิดค่ะ' };
  // Room above the head for raised hands.
  if (lm[P.nose].y < 0.18) return { ok: false, hint: 'ปรับกล้องให้เห็นเหนือศีรษะอีกนิดค่ะ' };
  return { ok: true, hint: 'ระยะพอดีแล้วค่ะ' };
}

// ------------------------------------------------------- reach calibration

export const DEFAULT_REACH = { left: { side: 1.3, up: 0.8 }, right: { side: 1.3, up: 0.8 } };

/**
 * Collects the furthest comfortable reach during calibration, in shoulder
 * widths from that side's shoulder: `side` = outwards, `up` = above the
 * shoulder.
 */
export class ReachCalibrator {
  constructor() {
    this.max = { left: { side: 0, up: 0 }, right: { side: 0, up: 0 } };
    this.frames = 0;
  }

  add(lm) {
    if (!lm || !visible(lm, P.leftShoulder) || !visible(lm, P.rightShoulder)) return;
    const sw = shoulderWidth(lm);
    if (sw < 0.05) return;
    this.frames++;
    for (const side of ['left', 'right']) {
      const s = SIDE[side];
      if (!visible(lm, s.wrist, 0.4)) continue;
      const sh = lm[s.shoulder];
      const w = lm[s.wrist];
      // The person's left shoulder is on the right of the raw image.
      const outwards = side === 'left' ? w.x - sh.x : sh.x - w.x;
      const up = sh.y - w.y;
      this.max[side].side = Math.max(this.max[side].side, outwards / sw);
      this.max[side].up = Math.max(this.max[side].up, up / sw);
    }
  }

  /** Final reach, with safe limits so targets are never silly. */
  result() {
    const out = {};
    for (const side of ['left', 'right']) {
      const m = this.max[side];
      out[side] = {
        side: m.side > 0.3 ? clamp(m.side, 0.6, 2.2) : DEFAULT_REACH[side].side,
        up: m.up > 0.1 ? clamp(m.up, 0.3, 2) : DEFAULT_REACH[side].up,
      };
    }
    return out;
  }
}

/**
 * A random spot the person can comfortably reach on `side`, at 45-85% of
 * their own calibrated reach. Raw-image coordinates.
 */
export function reachTarget(lm, reach, side, rng) {
  const s = SIDE[side];
  const sw = shoulderWidth(lm);
  const sh = lm[s.shoulder];
  const r = reach[side];
  const out = (0.45 + rng() * 0.4) * r.side * sw;
  // From a little below the shoulder up to 85% of the comfortable height.
  const up = (-0.5 + rng() * (r.up * 0.85 + 0.5)) * sw;
  const x = side === 'left' ? sh.x + out : sh.x - out;
  return { x: clamp(x, 0.07, 0.93), y: clamp(sh.y - up, 0.1, 0.9) };
}

// ------------------------------------------------------------ hand (21)

const H = { wrist: 0, thumbIp: 3, thumbTip: 4, indexMcp: 5, middleMcp: 9, pinkyMcp: 17 };
const FINGERS = [ // [pip, tip]
  [6, 8], [10, 12], [14, 16], [18, 20],
];

/** Number of raised fingers on one hand (0-5). */
export function countFingers(hand) {
  if (!hand || hand.length < 21) return 0;
  const w = hand[H.wrist];
  const size = dist(w, hand[H.middleMcp]) || 1e-6;
  let n = 0;
  for (const [pip, tip] of FINGERS) {
    // A straight finger's tip is clearly further from the wrist than its
    // middle joint; a bent one curls back towards the palm.
    if (dist(hand[tip], w) > dist(hand[pip], w) * 1.12) n++;
  }
  // Thumb: tip well away from the index knuckle and further out than its
  // own middle joint.
  const t = hand[H.thumbTip];
  if (dist(t, hand[H.indexMcp]) / size > 0.55 &&
      dist(t, hand[H.pinkyMcp]) > dist(hand[H.thumbIp], hand[H.pinkyMcp])) {
    n++;
  }
  return n;
}

/** 'fist' | 'open' | null, from the recogniser's label with a finger-count backup. */
export function handShape(hand, gesture) {
  if (gesture && gesture.score >= 0.55) {
    if (gesture.categoryName === 'Closed_Fist') return 'fist';
    if (gesture.categoryName === 'Open_Palm') return 'open';
  }
  const n = countFingers(hand);
  if (n <= 1) return 'fist';
  if (n >= 4) return 'open';
  return null;
}

/**
 * Works out which of the person's hands each detected hand is, by matching
 * it to the pose's wrists (more reliable than the handedness label on an
 * un-mirrored webcam frame). Returns { left, right }, each
 * { landmarks, gesture } or undefined.
 */
export function assignHands(hands, pose) {
  const out = {};
  const list = (hands || []).filter((h) => h && h.landmarks);
  if (pose && list.length) {
    const lw = pose[P.leftWrist];
    const rw = pose[P.rightWrist];
    const scored = [];
    list.forEach((h, i) => {
      scored.push({ i, side: 'left', d: dist(h.landmarks[0], lw) });
      scored.push({ i, side: 'right', d: dist(h.landmarks[0], rw) });
    });
    scored.sort((a, b) => a.d - b.d);
    const used = new Set();
    for (const s of scored) {
      if (used.has(s.i) || out[s.side] || s.d > 0.25) continue;
      out[s.side] = list[s.i];
      used.add(s.i);
    }
    if (Object.keys(out).length === list.length) return out;
  }
  // Fallback: MediaPipe labels assume a mirrored (selfie) image, so on the
  // raw frame its "Left" is the person's right hand.
  for (const h of list) {
    const side = h.handedness === 'Left' ? 'right' : 'left';
    if (!out[side]) out[side] = h;
  }
  return out;
}

/** Total raised fingers across both hands, or null when no hand is seen. */
export function totalFingers(hands) {
  const list = (hands || []).filter((h) => h && h.landmarks);
  if (!list.length) return null;
  return Math.min(10, list.reduce((s, h) => s + countFingers(h.landmarks), 0));
}

// ------------------------------------------------------------ hold steady

/**
 * Locks an answer once the same value has been held for `ms`.
 * update() returns { value, progress 0..1, locked }.
 */
export class HoldTimer {
  constructor(ms = 1500, graceMs = 250) {
    this.ms = ms;
    this.grace = graceMs;
    this.reset();
  }
  reset() {
    this.value = null;
    this.since = 0;
    this.lastSeen = 0;
  }
  update(value, now) {
    if (value === null || value === undefined) {
      // A dropped frame or two does not restart the ring.
      if (this.value !== null && now - this.lastSeen <= this.grace) {
        return { value: this.value, progress: this._p(now), locked: false };
      }
      this.reset();
      return { value: null, progress: 0, locked: false };
    }
    if (value !== this.value) {
      this.value = value;
      this.since = now;
    }
    this.lastSeen = now;
    const progress = this._p(now);
    return { value, progress, locked: progress >= 1 };
  }
  _p(now) {
    return clamp((now - this.since) / this.ms, 0, 1);
  }
}

// ------------------------------------------------------ A: finger math

export const GOODS = [
  { name: 'ส้ม', emoji: '🍊', unit: 'ลูก' },
  { name: 'กล้วย', emoji: '🍌', unit: 'หวี' },
  { name: 'มะม่วง', emoji: '🥭', unit: 'ลูก' },
  { name: 'ไข่', emoji: '🥚', unit: 'ฟอง' },
  { name: 'ปลาทู', emoji: '🐟', unit: 'ตัว' },
  { name: 'ผักบุ้ง', emoji: '🥬', unit: 'กำ' },
  { name: 'มะพร้าว', emoji: '🥥', unit: 'ลูก' },
  { name: 'แตงโม', emoji: '🍉', unit: 'ลูก' },
  { name: 'พริก', emoji: '🌶️', unit: 'ถุง' },
  { name: 'ข้าวเหนียว', emoji: '🍙', unit: 'ห่อ' },
];

/**
 * One market sum. Level 1-2: adding; 3: taking away; 4: change from 10
 * baht; 5: two prices then change. The answer is always 0-10 (fingers).
 * Returns { text, say, answer }.
 */
export function mathQuestion(level, rng) {
  const [g1, g2] = shuffle(rng, GOODS);
  const kind = level <= 2 ? 'add'
    : level === 3 ? pick(rng, ['add', 'sub', 'sub'])
    : level === 4 ? pick(rng, ['sub', 'change', 'change'])
    : pick(rng, ['change', 'two']);
  if (kind === 'add') {
    const max = level === 1 ? 5 : 9;
    const a = randInt(rng, 1, Math.min(max, 9));
    const b = randInt(rng, 1, Math.min(max, 10 - a));
    return {
      text: `${g1.emoji} ${g1.name} ${a} บาท + ${g2.emoji} ${g2.name} ${b} บาท = ?`,
      say: `${g1.name} ${a} บาท บวก ${g2.name} ${b} บาท เป็นกี่บาทคะ`,
      answer: a + b,
    };
  }
  if (kind === 'sub') {
    const a = randInt(rng, 4, 10);
    const b = randInt(rng, 1, a - 1);
    return {
      text: `มี${g1.name} ${g1.emoji} ${a} ${g1.unit} ขายไป ${b} ${g1.unit} เหลือกี่${g1.unit}?`,
      say: `มี${g1.name} ${a} ${g1.unit} ขายไป ${b} ${g1.unit} เหลือกี่${g1.unit}คะ`,
      answer: a - b,
    };
  }
  if (kind === 'change') {
    const price = randInt(rng, 1, 9);
    return {
      text: `จ่าย 10 บาท ซื้อ${g1.name} ${g1.emoji} ${price} บาท ทอนกี่บาท?`,
      say: `จ่ายสิบบาท ซื้อ${g1.name} ${price} บาท ได้เงินทอนกี่บาทคะ`,
      answer: 10 - price,
    };
  }
  const a = randInt(rng, 1, 5);
  const b = randInt(rng, 1, 9 - a);
  return {
    text: `${g1.emoji} ${a} บาท + ${g2.emoji} ${b} บาท จ่าย 10 บาท ทอนกี่บาท?`,
    say: `${g1.name} ${a} บาท กับ${g2.name} ${b} บาท จ่ายสิบบาท ทอนกี่บาทคะ`,
    answer: 10 - a - b,
  };
}

// --------------------------------------------------- B: fist-palm switch

/** Beats per minute for a level: 40 at level 1 up to 60 at level 5. */
export const bpmForLevel = (level) => 40 + (clamp(level, 1, 5) - 1) * 5;

/** Expected shapes on beat n: even = right fist / left open, odd = swapped. */
export const expectedOnBeat = (n) =>
  n % 2 === 0 ? { right: 'fist', left: 'open' } : { right: 'open', left: 'fist' };

/**
 * Did the person show the expected shapes near this beat? `samples` are
 * { t, left, right } in ms. The window opens a little before the beat
 * (people anticipate) and stays open for most of the gap to the next beat.
 */
export function judgeBeat(samples, beatT, intervalMs, expected) {
  const from = beatT - intervalMs * 0.25;
  const to = beatT + intervalMs * 0.7;
  let run = 0;
  for (const s of samples) {
    if (s.t < from || s.t > to) continue;
    if (s.left === expected.left && s.right === expected.right) {
      run++;
      if (run >= 2) return true; // two frames in a row: not a flicker
    } else {
      run = 0;
    }
  }
  return false;
}

// ----------------------------------------------- C: floating market list

export const MARKET = [
  { name: 'มะม่วง', emoji: '🥭', look: 'fruit' },
  { name: 'ส้ม', emoji: '🍊', look: 'fruit' },
  { name: 'กล้วย', emoji: '🍌', look: 'fruit' },
  { name: 'แตงโม', emoji: '🍉', look: 'fruit' },
  { name: 'ไข่', emoji: '🥚', look: 'egg' },
  { name: 'ปลา', emoji: '🐟', look: 'fish' },
  { name: 'กุ้ง', emoji: '🦐', look: 'fish' },
  { name: 'พริก', emoji: '🌶️', look: 'veg' },
  { name: 'ข้าวโพด', emoji: '🌽', look: 'veg' },
  { name: 'แครอท', emoji: '🥕', look: 'veg' },
  { name: 'มะพร้าว', emoji: '🥥', look: 'fruit' },
  { name: 'ไก่', emoji: '🍗', look: 'meat' },
];

/** Items to remember: 3 at level 1 up to 6 at level 4-5. */
export const listSizeForLevel = (level) => clamp(level + 2, 3, 6);

/**
 * A shopping list and the other things that float by. From level 4 the
 * distractors look like the list items (same kind), which is harder.
 */
export function shoppingRound(level, rng) {
  const n = listSizeForLevel(level);
  const all = shuffle(rng, MARKET);
  const list = all.slice(0, n);
  let rest = all.slice(n);
  if (level >= 4) {
    const looks = new Set(list.map((i) => i.look));
    rest = [...rest.filter((i) => looks.has(i.look)), ...rest.filter((i) => !looks.has(i.look))];
  }
  const distractors = rest.slice(0, Math.max(2, Math.ceil(n * 0.7)));
  return { list, distractors, queue: shuffle(rng, [...list, ...distractors]) };
}

// --------------------------------------------------- D: แม่ค้าบอกว่า

export const ACTIONS = {
  raiseRight: { text: 'ยกมือขวา', level: 1 },
  raiseLeft: { text: 'ยกมือซ้าย', level: 1 },
  raiseBoth: { text: 'ยกมือทั้งสองข้าง', level: 1 },
  touchNose: { text: 'แตะจมูก', level: 2 },
  rightToLeftEar: { text: 'มือขวาแตะหูซ้าย', level: 3 },
  leftToRightEar: { text: 'มือซ้ายแตะหูขวา', level: 3 },
};

/**
 * Commands for one round. About 2 in 3 start with "แม่ค้าบอกว่า" (do it);
 * the rest don't (stay still). Never three "stay still" in a row.
 */
export function simonCommands(level, count, rng) {
  const pool = Object.keys(ACTIONS).filter((k) => ACTIONS[k].level <= level);
  const out = [];
  let stillRun = 0;
  let last = null;
  for (let i = 0; i < count; i++) {
    let action = pick(rng, pool);
    if (action === last && pool.length > 1) action = pick(rng, pool.filter((a) => a !== last));
    last = action;
    let says = i === 0 || rng() < 0.65;
    if (!says && stillRun >= 2) says = true;
    stillRun = says ? 0 : stillRun + 1;
    const body = ACTIONS[action].text;
    out.push({ action, says, text: says ? `แม่ค้าบอกว่า ${body}` : body });
  }
  return out;
}

const raised = (lm, side, sw) =>
  visible(lm, SIDE[side].wrist, 0.4) &&
  lm[SIDE[side].wrist].y < lm[SIDE[side].shoulder].y - 0.1 * sw;

function near(lm, side, target, sw, k) {
  const s = SIDE[side];
  const ds = [s.wrist, s.index]
    .filter((i) => visible(lm, i, 0.3))
    .map((i) => dist(lm[i], lm[target]));
  return ds.length > 0 && Math.min(...ds) < k * sw;
}

/** Is the person doing `action` in this pose? */
export function doingAction(lm, action) {
  if (!lm) return false;
  const sw = shoulderWidth(lm);
  switch (action) {
    case 'raiseRight': return raised(lm, 'right', sw) && !raised(lm, 'left', sw);
    case 'raiseLeft': return raised(lm, 'left', sw) && !raised(lm, 'right', sw);
    case 'raiseBoth': return raised(lm, 'left', sw) && raised(lm, 'right', sw);
    case 'touchNose': return near(lm, 'right', P.nose, sw, 0.4) || near(lm, 'left', P.nose, sw, 0.4);
    case 'rightToLeftEar': return near(lm, 'right', P.leftEar, sw, 0.45);
    case 'leftToRightEar': return near(lm, 'left', P.rightEar, sw, 0.45);
    default: return false;
  }
}

/** Any movement that would count as "doing something" (for stay-still turns). */
export const anyAction = (lm) => Object.keys(ACTIONS).some((a) => doingAction(lm, a));

// ------------------------------------------------------- warm-up

/** Counts slow arm raises: both wrists up above the shoulders, then down. */
export class RaiseCounter {
  constructor() {
    this.count = 0;
    this.up = false;
  }
  add(lm) {
    if (!lm) return this.count;
    const sw = shoulderWidth(lm);
    const bothUp = raised(lm, 'left', sw) && raised(lm, 'right', sw);
    const bothDown = ['left', 'right'].every(
      (s) => !visible(lm, SIDE[s].wrist, 0.4) ||
        lm[SIDE[s].wrist].y > lm[SIDE[s].shoulder].y + 0.2 * sw);
    if (!this.up && bothUp) this.up = true;
    else if (this.up && bothDown) {
      this.up = false;
      this.count++;
    }
    return this.count;
  }
}

// ---------------------------------------------- stars, levels, streak

/** Stars from accuracy 0..1. Anyone who played gets at least one. */
export function starsFor(accuracy, played = true) {
  if (!played) return 0;
  if (accuracy >= 0.9) return 3;
  if (accuracy >= 0.65) return 2;
  return 1;
}

/** Next level: up after 80%+, down after under 50%, between 1 and 5. */
export function nextLevel(level, accuracy) {
  if (accuracy >= 0.8) return Math.min(5, level + 1);
  if (accuracy < 0.5) return Math.max(1, level - 1);
  return level;
}

/** 'YYYY-MM-DD' in local time. */
export function dayKey(d = new Date()) {
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
}

/** Days in a row played, ending today (or yesterday, so it isn't lost before playing). */
export function streak(days, today = new Date()) {
  const set = new Set(days);
  const d = new Date(today);
  if (!set.has(dayKey(d))) d.setDate(d.getDate() - 1);
  let n = 0;
  while (set.has(dayKey(d))) {
    n++;
    d.setDate(d.getDate() - 1);
  }
  return n;
}

/** A warm Thai line for the results screen. */
export function encouragement(totalStars, maxStars) {
  const r = maxStars ? totalStars / maxStars : 0;
  if (r >= 0.9) return 'เก่งมากเลยค่ะ! สมองและร่างกายแข็งแรงมาก';
  if (r >= 0.65) return 'ยอดเยี่ยมค่ะ! ทำได้ดีขึ้นทุกวันเลย';
  return 'ดีมากค่ะที่มาออกกำลังสมองวันนี้ พรุ่งนี้มาเล่นด้วยกันอีกนะคะ';
}
