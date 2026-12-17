// Friendly overlays on the mirrored camera picture: soft glowing hand
// shapes, not raw skeletons.

/** Maps raw-image points to screen pixels for a mirrored, object-fit:cover video. */
export class ScreenMap {
  constructor(canvas, video) {
    this.canvas = canvas;
    this.video = video;
    this.resize();
  }

  resize() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = this.canvas.clientWidth;
    const h = this.canvas.clientHeight;
    if (this.canvas.width !== Math.round(w * dpr) || this.canvas.height !== Math.round(h * dpr)) {
      this.canvas.width = Math.round(w * dpr);
      this.canvas.height = Math.round(h * dpr);
    }
    this.dpr = dpr;
    this.W = w;
    this.H = h;
    const vw = this.video.videoWidth || 16;
    const vh = this.video.videoHeight || 9;
    this.scale = Math.max(w / vw, h / vh);
    this.dx = (w - vw * this.scale) / 2;
    this.dy = (h - vh * this.scale) / 2;
    this.vw = vw;
    this.vh = vh;
  }

  /** Raw normalised point → mirrored screen point (CSS pixels). */
  pt(p) {
    return {
      x: this.W - (p.x * this.vw * this.scale + this.dx),
      y: p.y * this.vh * this.scale + this.dy,
    };
  }

  /** Inverse of pt(): screen point → raw normalised point. */
  raw(s) {
    return {
      x: (this.W - s.x - this.dx) / (this.vw * this.scale),
      y: (s.y - this.dy) / (this.vh * this.scale),
    };
  }

  /** Screen length of a raw-x distance (shoulder widths etc.). */
  len(d) {
    return d * this.vw * this.scale;
  }

  begin() {
    this.resize();
    const g = this.canvas.getContext('2d');
    g.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    g.clearRect(0, 0, this.W, this.H);
    return g;
  }
}

function hull(points) {
  const p = points.slice().sort((a, b) => a.x - b.x || a.y - b.y);
  const cross = (o, a, b) => (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
  const lower = [];
  for (const q of p) {
    while (lower.length >= 2 && cross(lower[lower.length - 2], lower[lower.length - 1], q) <= 0) lower.pop();
    lower.push(q);
  }
  const upper = [];
  for (let i = p.length - 1; i >= 0; i--) {
    const q = p[i];
    while (upper.length >= 2 && cross(upper[upper.length - 2], upper[upper.length - 1], q) <= 0) upper.pop();
    upper.push(q);
  }
  return lower.slice(0, -1).concat(upper.slice(0, -1));
}

/** A glowing outline around a hand. `color` changes for hover/grab. */
export function drawHand(g, map, landmarks, color = '#7CF7E3') {
  const pts = landmarks.map((p) => map.pt(p));
  const h = hull(pts);
  if (h.length < 3) return;
  const cx = h.reduce((s, p) => s + p.x, 0) / h.length;
  const cy = h.reduce((s, p) => s + p.y, 0) / h.length;
  // Grow the outline a little so it sits around the hand, not on it.
  const grown = h.map((p) => ({ x: cx + (p.x - cx) * 1.18, y: cy + (p.y - cy) * 1.18 }));
  g.save();
  g.beginPath();
  grown.forEach((p, i) => {
    const prev = grown[(i - 1 + grown.length) % grown.length];
    const mx = (prev.x + p.x) / 2;
    const my = (prev.y + p.y) / 2;
    if (i === 0) g.moveTo(mx, my);
    else g.quadraticCurveTo(prev.x, prev.y, mx, my);
  });
  const last = grown[grown.length - 1];
  g.quadraticCurveTo(last.x, last.y, (last.x + grown[0].x) / 2, (last.y + grown[0].y) / 2);
  g.closePath();
  g.fillStyle = hexA(color, 0.14);
  g.fill();
  g.lineWidth = 5;
  g.strokeStyle = color;
  g.shadowColor = color;
  g.shadowBlur = 22;
  g.stroke();
  g.restore();
  // Little lights on the fingertips.
  g.save();
  g.fillStyle = '#fff';
  g.shadowColor = color;
  g.shadowBlur = 12;
  for (const i of [4, 8, 12, 16, 20]) {
    const p = pts[i];
    g.beginPath();
    g.arc(p.x, p.y, 5, 0, Math.PI * 2);
    g.fill();
  }
  g.restore();
}

/** A soft glowing dot (used on wrists when only the pose model runs). */
export function drawGlowDot(g, p, r = 20, color = '#7CF7E3') {
  g.save();
  const grad = g.createRadialGradient(p.x, p.y, 0, p.x, p.y, r);
  grad.addColorStop(0, hexA(color, 0.95));
  grad.addColorStop(0.5, hexA(color, 0.45));
  grad.addColorStop(1, hexA(color, 0));
  g.fillStyle = grad;
  g.beginPath();
  g.arc(p.x, p.y, r, 0, Math.PI * 2);
  g.fill();
  g.restore();
}

/** Ring that fills while an answer is held steady. */
export function drawHoldRing(g, x, y, r, progress, label, color = '#FFB300') {
  g.save();
  g.lineWidth = r * 0.22;
  g.strokeStyle = '#ffffff55';
  g.beginPath();
  g.arc(x, y, r, 0, Math.PI * 2);
  g.stroke();
  g.strokeStyle = color;
  g.shadowColor = color;
  g.shadowBlur = 14;
  g.beginPath();
  g.arc(x, y, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * progress);
  g.stroke();
  g.shadowBlur = 0;
  g.fillStyle = '#2B2118e6';
  g.beginPath();
  g.arc(x, y, r * 0.84, 0, Math.PI * 2);
  g.fill();
  g.fillStyle = '#fff';
  g.font = `800 ${Math.round(r * 0.95)}px ${getComputedStyle(document.body).fontFamily}`;
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  g.fillText(String(label), x, y + r * 0.04);
  g.restore();
}

/** Emoji in a round white bubble (market items, shapes). */
export function drawBubble(g, x, y, r, emoji, { alpha = 1, ring = null } = {}) {
  g.save();
  g.globalAlpha = alpha;
  g.shadowColor = '#0007';
  g.shadowBlur = 16;
  g.shadowOffsetY = 6;
  g.fillStyle = '#FFFBF3';
  g.beginPath();
  g.arc(x, y, r, 0, Math.PI * 2);
  g.fill();
  g.shadowBlur = 0;
  g.shadowOffsetY = 0;
  if (ring) {
    g.lineWidth = 6;
    g.strokeStyle = ring;
    g.shadowColor = ring;
    g.shadowBlur = 16;
    g.stroke();
    g.shadowBlur = 0;
  }
  g.font = `${Math.round(r * 1.1)}px "Apple Color Emoji","Segoe UI Emoji","Noto Color Emoji",sans-serif`;
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  g.fillText(emoji, x, y + r * 0.06);
  g.restore();
}

/** Dashed oval showing where the person should sit. */
export function drawFrameGuide(g, map, ok) {
  const w = Math.min(map.W * 0.36, map.H * 0.55);
  const h = map.H * 0.62;
  const x = map.W / 2 - w / 2;
  const y = map.H * 0.2;
  g.save();
  g.setLineDash([18, 14]);
  g.lineWidth = 6;
  g.strokeStyle = ok ? '#43A047' : '#FFB300';
  g.shadowColor = g.strokeStyle;
  g.shadowBlur = 12;
  g.beginPath();
  g.roundRect(x, y, w, h, [w / 2, w / 2, 26, 26]);
  g.stroke();
  g.restore();
}

function hexA(hex, a) {
  const n = parseInt(hex.slice(1, 7), 16);
  return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${a})`;
}
