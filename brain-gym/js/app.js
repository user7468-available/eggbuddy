// ยิมสมอง: home, session flow, pause, results and the caregiver page.
import { Vision } from './vision.js';
import { ScreenMap } from './draw.js';
import { speech, sound, store } from './services.js';
import { makeRng, starsFor, nextLevel, streak, dayKey, encouragement } from './logic.js';
import {
  SetupStep, CalibrateStep, WarmupStep, IntroStep, RestStep, GAME_CLASSES,
} from './steps.js';

const $ = (s) => document.querySelector(s);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
const GAME_INFO = {
  finger: { name: 'ชูนิ้วตอบ', emoji: '✋', color: '#F08A00', skill: 'คิดเลข' },
  fistpalm: { name: 'กำ-แบ สลับมือ', emoji: '✊', color: '#13A3A3', skill: 'ความเร็วตอบสนอง' },
  market: { name: 'ตลาดลอยฟ้า', emoji: '🧺', color: '#8E7CF0', skill: 'ความจำ' },
  simon: { name: 'แม่ค้าบอกว่า', emoji: '🗣️', color: '#E85D8A', skill: 'สมาธิ การยับยั้ง' },
};
const THAI_DOW = ['อา.', 'จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.'];

// ------------------------------------------------------------------ HUD

const ui = {
  title: (t) => ($('#hud-title').textContent = t),
  pills: (list) => ($('#hud-pills').innerHTML = list.map((p) => `<span class="pill">${esc(p)}</span>`).join('')),
  bubble(html) {
    const el = $('#bubble');
    el.hidden = !html;
    if (html) el.innerHTML = html;
  },
  panel(html) {
    const el = $('#panel');
    el.hidden = !html;
    if (html) el.innerHTML = html;
    this._panelCb = null;
  },
  onPanel(cb) {
    this._panelCb = cb;
  },
  footer: (t) => ($('#footer').textContent = t || ''),
  feedback(text, soft = false, ms = 1800) {
    const el = $('#feedback');
    el.textContent = text;
    el.classList.toggle('soft', soft);
    el.hidden = false;
    clearTimeout(this._fb);
    this._fb = setTimeout(() => (el.hidden = true), ms);
  },
};
$('#panel').addEventListener('click', (e) => {
  const act = e.target.closest('[data-act]')?.dataset.act;
  if (act && ui._panelCb) ui._panelCb(act);
});

// ------------------------------------------------------------------ app

const app = {
  ui,
  store,
  sound,
  vision: new Vision($('#video')),
  map: null,
  rng: makeRng(),
  step: null,
  steps: [],
  results: [],
  paused: false,
  _pausedAt: 0,
  _pausedTotal: 0,
  _missingSince: null,
  get gameMs() {
    return (store.data.settings.minutes || 2.5) * 60000;
  },
  /** Session clock in ms; stops while paused. */
  time() {
    const now = performance.now();
    return (this.paused ? this._pausedAt : now) - this._pausedTotal;
  },
  say: (t) => speech.say(t),
  good(text) {
    sound.good();
    ui.feedback(text);
    speech.say(text.replace(/[^\u0E00-\u0E7F\s!]/g, ''));
  },
  soft(text, spoken) {
    sound.soft();
    ui.feedback(text, true);
    speech.say(spoken || text);
  },
  stepDone(step, result) {
    if (step !== this.step) return;
    if (result.id) this.results.push(result);
    this.runNext();
  },
  runNext() {
    const next = this.steps.shift();
    if (!next) return this.finishSession();
    this.step = next;
    ui.feedback('', false, 0);
    $('#feedback').hidden = true;
    next.start();
  },
};
store.load();
app.map = new ScreenMap($('#overlay'), $('#video'));
window.addEventListener('resize', () => app.map.resize());

// Main loop: update the current step, then draw.
app.vision.onFrame(() => {
  const step = app.step;
  if (!step || step.done) return;
  if (!app.paused) {
    autoPauseCheck();
    if (!app.paused) step.update();
  }
  const g = app.map.begin();
  if (!app.paused) step.draw(g);
});

/** Pause by itself if the person leaves the picture for 4 s during a game. */
function autoPauseCheck() {
  const inGame = app.step && app.step.id;
  if (!inGame || app.vision.pose) {
    app._missingSince = null;
    return;
  }
  app._missingSince ??= performance.now();
  if (performance.now() - app._missingSince > 4000) {
    pause('ไม่เห็นตัวแล้วค่ะ', 'กลับมานั่งที่เดิม แล้วกด "เล่นต่อ" ได้เลยนะคะ');
    app._missingSince = null;
  }
}

function pause(title = 'พักก่อนนะคะ', text = 'พร้อมเมื่อไรกด "เล่นต่อ" ได้เลยค่ะ') {
  if (app.paused) return;
  app.paused = true;
  app._pausedAt = performance.now();
  speech.say(title);
  $('#paused-title').textContent = title;
  $('#paused-text').textContent = text;
  $('#paused').hidden = false;
}
function resume() {
  if (!app.paused) return;
  app._pausedTotal += performance.now() - app._pausedAt;
  app.paused = false;
  $('#paused').hidden = true;
}
$('#btn-pause').addEventListener('click', () => pause());
$('#btn-resume').addEventListener('click', resume);
$('#btn-quit').addEventListener('click', () => endStage(true));
$('#btn-exit').addEventListener('click', () => pause('ออกจากเกม?', 'กด "กลับหน้าแรก" เพื่อออก หรือ "เล่นต่อ" เพื่อเล่นต่อค่ะ'));
$('#btn-skip').addEventListener('click', () => !app.paused && app.step?.skip());
document.addEventListener('visibilitychange', () => document.hidden && app.step && pause());

// ------------------------------------------------------------------ pages

function showPage(html) {
  $('#stage').hidden = true;
  const page = $('#page');
  page.hidden = false;
  page.innerHTML = html;
  window.scrollTo(0, 0);
}

function on(sel, fn) {
  document.querySelectorAll(sel).forEach((el) => el.addEventListener('click', fn));
}

function calendarHtml() {
  const days = new Set(store.data.days);
  const today = new Date();
  // Last week and this week, Sunday first, up to today.
  const start = new Date(today);
  start.setDate(today.getDate() - today.getDay() - 7);
  let cells = THAI_DOW.map((d) => `<div class="dow">${d}</div>`).join('');
  for (let i = 0; i <= 7 + today.getDay(); i++) {
    const d = new Date(start);
    d.setDate(start.getDate() + i);
    const k = dayKey(d);
    cells += `<div class="${days.has(k) ? 'on' : ''} ${k === dayKey(today) ? 'today' : ''}">${d.getDate()}</div>`;
  }
  return `<div class="cal">${cells}</div>`;
}

function home() {
  speech.stop();
  const s = streak(store.data.days);
  showPage(`
    <div class="home">
      <div>
        <div class="logo">ยิมสมอง 🧠💪</div>
        <p class="muted" style="font-size:24px">สวัสดีค่ะ วันนี้มาบริหารสมองและร่างกายกันนะคะ</p>
        <button class="btn primary big" id="go-play">▶ เริ่มเล่น</button>
        <button class="btn" id="go-care">👩‍⚕️ สำหรับผู้ดูแล</button>
        <p class="privacy">🔒 <span>ภาพจากกล้องประมวลผลในเครื่องนี้เท่านั้น ไม่มีการส่ง อัด หรือบันทึกวิดีโอ ผลการเล่นเก็บไว้ในเบราว์เซอร์นี้เท่านั้น</span></p>
      </div>
      <div class="card">
        <div class="streak-title">${s > 0 ? `🔥 เล่นต่อเนื่อง ${s} วัน` : '🌱 เริ่มเล่นวันแรกกันเลย'}</div>
        ${calendarHtml()}
        <p class="muted" style="margin-top:14px;font-size:18px">เล่นวันละครั้ง ประมาณ 12 นาที · 4 เกม</p>
      </div>
    </div>`);
  on('#go-play', safety);
  on('#go-care', caregiver);
}

function safety() {
  sound.unlock();
  showPage(`
    <div class="card" style="max-width:760px;margin:0 auto">
      <div class="big-emoji">🪑</div>
      <h1>ก่อนเริ่ม เพื่อความปลอดภัย</h1>
      <ul class="list" style="font-size:24px">
        <li><b>นั่งบนเก้าอี้ที่มั่นคง</b> มีพนักพิง ไม่มีล้อ</li>
        <li>เว้นที่รอบตัวให้กางแขนได้สุด</li>
        <li>วางแท็บเล็ตหรือคอมพิวเตอร์ไว้ด้านหน้า ห่างประมาณ 1.5–2 เมตร</li>
        <li>หยุดทันทีถ้ารู้สึก <b>เวียนหัว เจ็บ หรือเหนื่อยมาก</b></li>
      </ul>
      <p class="privacy">🔒 ภาพจากกล้องใช้ในเครื่องนี้เท่านั้น ไม่มีการส่งหรือบันทึกวิดีโอ</p>
      <button class="btn primary big" id="ready">นั่งเรียบร้อยแล้ว เปิดกล้อง</button>
      <button class="btn" id="back">กลับ</button>
      <p id="err" class="muted" style="color:#B3261E" hidden></p>
    </div>`);
  on('#back', home);
  on('#ready', async () => {
    const btn = $('#ready');
    btn.disabled = true;
    btn.textContent = 'กำลังเปิดกล้อง…';
    try {
      await app.vision.startCamera();
      btn.textContent = 'กำลังเตรียมระบบ… (ครั้งแรกอาจใช้เวลาสักครู่)';
      await app.vision.loadModels();
      startSession();
    } catch (e) {
      console.error(e);
      btn.disabled = false;
      btn.textContent = 'ลองอีกครั้ง';
      const err = $('#err');
      err.hidden = false;
      err.textContent = e?.message && /[\u0E00-\u0E7F]/.test(e.message)
        ? e.message
        : 'เตรียมระบบไม่สำเร็จ ลองรีเฟรชหน้าเว็บ หรือใช้ Chrome รุ่นใหม่นะคะ';
    }
  });
}

function startSession() {
  $('#page').hidden = true;
  $('#stage').hidden = false;
  app.results = [];
  app.paused = false;
  app._pausedTotal = 0;
  $('#paused').hidden = true;
  const levels = store.data.levels;
  const games = GAME_CLASSES.map((G) => {
    const tmp = new G(app, 1);
    return new G(app, levels[tmp.id] || 1);
  });
  app.steps = [new SetupStep(app), new CalibrateStep(app), new WarmupStep(app)];
  games.forEach((g, i) => {
    app.steps.push(new IntroStep(app, g), g);
    if (i < games.length - 1) app.steps.push(new RestStep(app));
  });
  app.vision.start();
  app.runNext();
}

function endStage(toHome) {
  app.step = null;
  app.steps = [];
  app.vision.stop();
  app.vision.stopCamera();
  speech.stop();
  $('#paused').hidden = true;
  if (toHome) home();
}

function finishSession() {
  const results = app.results.filter((r) => !r.skipped || r.total > 0);
  const games = {};
  let stars = 0;
  for (const r of app.results) {
    const played = r.total > 0;
    const s = starsFor(r.accuracy, played);
    stars += s;
    games[r.id] = { accuracy: Math.round(r.accuracy * 100) / 100, stars: s, level: r.level, total: r.total };
    if (played) store.data.levels[r.id] = nextLevel(r.level, r.accuracy);
    if (r.bySide) games[r.id].bySide = r.bySide;
    if (r.bpm) games[r.id].bpm = r.bpm;
  }
  if (results.length) store.addSession({ games, reach: store.data.reach });
  else store.save();
  endStage(false);
  const max = GAME_CLASSES.length * 3;
  const msg = encouragement(stars, max);
  speech.say(msg);
  showPage(`
    <div class="card center" style="max-width:820px;margin:0 auto">
      <div class="big-emoji">🎉</div>
      <h1 style="font-size:40px">${esc(msg)}</h1>
      <div class="stars" aria-label="ได้ ${stars} ดาว จาก ${max}">${'★'.repeat(Math.round((stars / max) * 5))}${'☆'.repeat(5 - Math.round((stars / max) * 5))}</div>
      <p class="muted">ได้ ${stars} ดาว จาก ${max} ดาว</p>
      <div class="result-grid">
        ${Object.entries(GAME_INFO).map(([id, g]) => {
          const r = games[id];
          return `<div>${g.emoji} ${g.name}<br><b>${r ? '★'.repeat(r.stars) + '☆'.repeat(3 - r.stars) : 'ข้าม'}</b></div>`;
        }).join('')}
      </div>
      <button class="btn primary big" id="done">พรุ่งนี้มาเล่นกันอีกนะคะ</button>
    </div>`);
  on('#done', home);
}
app.finishSession = finishSession;

// --------------------------------------------------------- caregiver

function caregiver() {
  const sessions = store.data.sessions;
  const days = [];
  for (let i = 6; i >= 0; i--) {
    const d = new Date();
    d.setDate(d.getDate() - i);
    days.push(d);
  }
  const byDay = (id) => days.map((d) => {
    const k = dayKey(d);
    const list = sessions.filter((s) => s.day === k && s.games?.[id]?.total > 0);
    if (!list.length) return null;
    return list.reduce((a, s) => a + s.games[id].accuracy, 0) / list.length;
  });
  const W = 640, H = 220, pad = 30;
  const x = (i) => pad + (i * (W - pad * 2)) / 6;
  const y = (v) => H - pad - v * (H - pad * 2);
  const lines = Object.entries(GAME_INFO).map(([id, g]) => {
    const vals = byDay(id);
    const pts = vals.map((v, i) => (v === null ? null : `${x(i)},${y(v)}`)).filter(Boolean);
    const dots = vals.map((v, i) => (v === null ? '' : `<circle cx="${x(i)}" cy="${y(v)}" r="5" fill="${g.color}"/>`)).join('');
    return `${pts.length > 1 ? `<polyline fill="none" stroke="${g.color}" stroke-width="4" points="${pts.join(' ')}"/>` : ''}${dots}`;
  }).join('');
  const grid = [0, 0.5, 1].map((v) => `<line x1="${pad}" x2="${W - pad}" y1="${y(v)}" y2="${y(v)}" stroke="#E9DCC8"/><text x="0" y="${y(v) + 5}" font-size="13" fill="#6B5D4F">${v * 100}%</text>`).join('');
  const labels = days.map((d, i) => `<text x="${x(i)}" y="${H - 6}" font-size="14" fill="#6B5D4F" text-anchor="middle">${THAI_DOW[d.getDay()]}</text>`).join('');
  const played7 = days.filter((d) => store.data.days.includes(dayKey(d))).length;
  const reach = store.data.reach;
  const first = store.data.firstReach;
  const pct = (side) => (reach && first ? Math.round((reach[side].side / first[side].side) * 100) : null);
  const recent = sessions.slice(-8).reverse();
  showPage(`
    <h1>👩‍⚕️ สำหรับผู้ดูแล</h1>
    <div class="card" style="margin-bottom:16px">
      <h2>สรุป 7 วันล่าสุด</h2>
      <p>เล่น <b>${played7}</b> จาก 7 วัน · ต่อเนื่อง <b>${streak(store.data.days)}</b> วัน</p>
      <svg class="chart" viewBox="0 0 ${W} ${H}" role="img" aria-label="ความแม่นยำแต่ละเกม 7 วัน">${grid}${lines}${labels}</svg>
      <div class="legend">${Object.values(GAME_INFO).map((g) => `<span><i style="background:${g.color}"></i>${g.name} (${g.skill})</span>`).join('')}</div>
      ${reach ? `<p style="margin-top:12px">ระยะเอื้อมเทียบกับวันแรก: ขวา <b>${pct('right')}%</b> · ซ้าย <b>${pct('left')}%</b></p>` : '<p class="muted" style="margin-top:12px">ยังไม่มีข้อมูลระยะเอื้อม</p>'}
      <p>ระดับตอนนี้: ${Object.entries(GAME_INFO).map(([id, g]) => `${g.emoji} ${store.data.levels[id]}`).join(' · ')} (1–5 ปรับเองตามผลเล่น)</p>
    </div>
    <div class="card" style="margin-bottom:16px">
      <h2>การเล่นล่าสุด</h2>
      ${recent.length ? `<table><tr><th>วันที่</th>${Object.values(GAME_INFO).map((g) => `<th>${g.emoji}</th>`).join('')}</tr>
        ${recent.map((s) => `<tr><td>${new Date(s.at).toLocaleDateString('th-TH', { day: 'numeric', month: 'short' })}</td>${Object.keys(GAME_INFO).map((id) => `<td>${s.games?.[id]?.total ? Math.round(s.games[id].accuracy * 100) + '%' : '–'}</td>`).join('')}</tr>`).join('')}</table>`
        : '<p class="muted">ยังไม่มีการเล่น</p>'}
    </div>
    <div class="card" style="margin-bottom:16px">
      <h2>ตั้งค่า</h2>
      <label class="toggle">อ่านออกเสียงภาษาไทย <input type="checkbox" id="set-voice" ${store.data.settings.voice ? 'checked' : ''}></label>
      <label class="toggle">เสียงกลองและเสียงประกอบ <input type="checkbox" id="set-sound" ${store.data.settings.sound ? 'checked' : ''}></label>
      <label class="toggle">เวลาต่อเกม
        <select id="set-min">${[2, 2.5, 3].map((m) => `<option value="${m}" ${store.data.settings.minutes === m ? 'selected' : ''}>${m} นาที</option>`).join('')}</select></label>
      <p class="privacy">🔒 ข้อมูลทั้งหมดเก็บในเบราว์เซอร์ของเครื่องนี้เท่านั้น ไม่มีการส่งออกไปที่ใด และไม่มีการบันทึกวิดีโอ</p>
      <button class="btn danger" id="reset">ลบข้อมูลการเล่นทั้งหมด</button>
    </div>
    <button class="btn primary" id="back">กลับหน้าแรก</button>`);
  const saveSettings = () => {
    store.data.settings.voice = $('#set-voice').checked;
    store.data.settings.sound = $('#set-sound').checked;
    store.data.settings.minutes = Number($('#set-min').value);
    speech.on = store.data.settings.voice;
    sound.on = store.data.settings.sound;
    store.save();
  };
  ['#set-voice', '#set-sound', '#set-min'].forEach((s) => $(s).addEventListener('change', saveSettings));
  on('#reset', () => {
    if (confirm('ลบข้อมูลการเล่นทั้งหมดในเครื่องนี้? ย้อนกลับไม่ได้นะคะ')) {
      store.reset();
      caregiver();
    }
  });
  on('#back', home);
}

// Test hook (only with ?test in the URL): lets automated checks drive the
// flow with made-up detections, no camera needed.
if (app.vision.fake || new URLSearchParams(location.search).has('debug')) {
  window.__brainGym = { app, store, home, startSession, caregiver };
}

home();
