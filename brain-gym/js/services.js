// Thai speech, gentle sounds, and progress saved in this browser only.
import { dayKey, DEFAULT_REACH } from './logic.js';

// ------------------------------------------------------------------ speech

let thaiVoice = null;
function pickVoice() {
  const voices = window.speechSynthesis?.getVoices?.() || [];
  thaiVoice = voices.find((v) => v.lang?.toLowerCase().startsWith('th')) || null;
}
if ('speechSynthesis' in window) {
  pickVoice();
  window.speechSynthesis.onvoiceschanged = pickVoice;
}

export const speech = {
  on: true,
  /** Says `text` in Thai (cancels anything still being said). */
  say(text) {
    if (!this.on || !('speechSynthesis' in window) || !text) return;
    try {
      window.speechSynthesis.cancel();
      const u = new SpeechSynthesisUtterance(text);
      u.lang = 'th-TH';
      if (thaiVoice) u.voice = thaiVoice;
      u.rate = 0.88; // a little slower for older ears
      u.pitch = 1.05;
      window.speechSynthesis.speak(u);
    } catch {
      /* speech is a nice extra; the text is always on screen */
    }
  },
  stop() {
    try {
      window.speechSynthesis?.cancel();
    } catch {}
  },
};

// ------------------------------------------------------------------ sounds

let ctx = null;
function audio() {
  if (!ctx) {
    const C = window.AudioContext || window.webkitAudioContext;
    if (!C) return null;
    ctx = new C();
  }
  if (ctx.state === 'suspended') ctx.resume();
  return ctx;
}

function tone(freq, dur, type = 'sine', gain = 0.25, when = 0, slideTo = null) {
  const a = audio();
  if (!a) return;
  const t = a.currentTime + when;
  const o = a.createOscillator();
  const g = a.createGain();
  o.type = type;
  o.frequency.setValueAtTime(freq, t);
  if (slideTo) o.frequency.exponentialRampToValueAtTime(slideTo, t + dur);
  g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(gain, t + 0.01);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  o.connect(g).connect(a.destination);
  o.start(t);
  o.stop(t + dur + 0.02);
}

export const sound = {
  on: true,
  /** Call from a button press so the browser allows sound later. */
  unlock() {
    audio();
  },
  /** A soft "tum" drum. */
  drum() {
    if (this.on) tone(140, 0.28, 'sine', 0.6, 0, 55);
  },
  /** Two rising notes. */
  good() {
    if (!this.on) return;
    tone(660, 0.16, 'triangle', 0.22);
    tone(990, 0.22, 'triangle', 0.22, 0.12);
  },
  /** A low, gentle note: never a buzzer. */
  soft() {
    if (this.on) tone(330, 0.25, 'sine', 0.14, 0, 260);
  },
  pop() {
    if (this.on) tone(520, 0.1, 'triangle', 0.18, 0, 780);
  },
};

// ------------------------------------------------------------------ storage

const KEY = 'braingym.v1';
const GAMES = ['finger', 'fistpalm', 'market', 'simon'];

function blank() {
  return {
    days: [],
    sessions: [],
    levels: Object.fromEntries(GAMES.map((g) => [g, 1])),
    reach: null,
    firstReach: null,
    settings: { voice: true, sound: true, minutes: 2.5 },
  };
}

/** Everything is kept in this browser's localStorage; nothing leaves the device. */
export const store = {
  data: blank(),
  load() {
    try {
      const raw = localStorage.getItem(KEY);
      if (raw) this.data = { ...blank(), ...JSON.parse(raw) };
      this.data.settings = { ...blank().settings, ...this.data.settings };
      this.data.levels = { ...blank().levels, ...this.data.levels };
    } catch {
      this.data = blank();
    }
    speech.on = this.data.settings.voice;
    sound.on = this.data.settings.sound;
    return this.data;
  },
  save() {
    try {
      localStorage.setItem(KEY, JSON.stringify(this.data));
    } catch {
      /* private mode: the session still works, it just isn't remembered */
    }
  },
  setReach(reach) {
    this.data.reach = reach;
    if (!this.data.firstReach) this.data.firstReach = reach;
    this.save();
  },
  reach() {
    return this.data.reach || DEFAULT_REACH;
  },
  addSession(session) {
    const day = dayKey();
    if (!this.data.days.includes(day)) this.data.days.push(day);
    this.data.sessions.push({ day, at: Date.now(), ...session });
    // Keep a year of sessions at most.
    this.data.sessions = this.data.sessions.slice(-400);
    this.save();
  },
  reset() {
    const settings = this.data.settings;
    this.data = blank();
    this.data.settings = settings;
    this.save();
  },
};
