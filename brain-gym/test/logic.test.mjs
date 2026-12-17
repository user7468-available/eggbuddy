import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  P, framingCheck, ReachCalibrator, reachTarget, DEFAULT_REACH, countFingers, handShape,
  assignHands, totalFingers, HoldTimer, mathQuestion, makeRng, bpmForLevel, expectedOnBeat,
  judgeBeat, shoppingRound, listSizeForLevel, simonCommands, doingAction, anyAction,
  RaiseCounter, starsFor, nextLevel, streak, dayKey, encouragement,
} from '../js/logic.js';

// ---- made-up landmarks -------------------------------------------------

/** A hand with its wrist at (x, y), fingers pointing up. `up` = raised fingers 0-5 (thumb first when 5). */
function hand(x, y, raised = [true, true, true, true, true]) {
  const lm = Array.from({ length: 21 }, () => ({ x, y }));
  const at = (i, dx, dy) => (lm[i] = { x: x + dx, y: y + dy });
  at(0, 0, 0);
  // thumb 1-4: out to the side when raised, tucked across the palm when not
  at(1, -0.02, -0.02); at(2, -0.035, -0.04); at(3, -0.045, -0.055);
  if (raised[0]) at(4, -0.075, -0.07); else at(4, 0.0, -0.06);
  const cols = [-0.02, 0, 0.02, 0.04];
  for (let f = 0; f < 4; f++) {
    const b = 5 + f * 4; const dx = cols[f];
    at(b, dx, -0.08); at(b + 1, dx, -0.11);
    if (raised[f + 1]) { at(b + 2, dx, -0.14); at(b + 3, dx, -0.17); }
    else { at(b + 2, dx, -0.09); at(b + 3, dx, -0.07); }
  }
  return lm;
}
const fingers = (n) => [n >= 5, n >= 1, n >= 2, n >= 3, n >= 4];

/** A seated person facing the camera. The person's right is on the image's left. */
function pose({ lw, rw, sw = 0.25 } = {}) {
  const lm = Array.from({ length: 33 }, () => ({ x: 0.5, y: 0.5, visibility: 0.2 }));
  const set = (i, x, y) => (lm[i] = { x, y, visibility: 0.99 });
  const cx = 0.5; const sy = 0.55;
  set(P.nose, cx, sy - 0.18);
  set(P.leftEar, cx + 0.06, sy - 0.2); set(P.rightEar, cx - 0.06, sy - 0.2);
  set(P.leftShoulder, cx + sw / 2, sy); set(P.rightShoulder, cx - sw / 2, sy);
  const l = lw ?? { x: cx + sw / 2 + 0.02, y: sy + 0.3 };
  const r = rw ?? { x: cx - sw / 2 - 0.02, y: sy + 0.3 };
  set(P.leftWrist, l.x, l.y); set(P.leftIndex, l.x, l.y - 0.03);
  set(P.rightWrist, r.x, r.y); set(P.rightIndex, r.x, r.y - 0.03);
  return lm;
}

// ---- tests ---------------------------------------------------------------

test('counts raised fingers 0 to 5', () => {
  for (let n = 0; n <= 5; n++) assert.equal(countFingers(hand(0.5, 0.7, fingers(n))), n, `n=${n}`);
});

test('two hands add up, capped at 10, null when no hands', () => {
  const hs = [{ landmarks: hand(0.3, 0.7, fingers(3)) }, { landmarks: hand(0.7, 0.7, fingers(4)) }];
  assert.equal(totalFingers(hs), 7);
  assert.equal(totalFingers([]), null);
  assert.equal(totalFingers([{ landmarks: hand(0.3, 0.7, fingers(0)) }]), 0);
});

test('fist or open palm, label first then fingers', () => {
  assert.equal(handShape(hand(0.5, 0.7, fingers(5)), { categoryName: 'Closed_Fist', score: 0.9 }), 'fist');
  assert.equal(handShape(hand(0.5, 0.7, fingers(0)), { categoryName: 'None', score: 0.9 }), 'fist');
  assert.equal(handShape(hand(0.5, 0.7, fingers(5)), null), 'open');
  assert.equal(handShape(hand(0.5, 0.7, fingers(2)), null), null);
});

test('hands are matched to the person by the pose wrists', () => {
  const p = pose();
  const onImageLeft = { landmarks: hand(p[P.rightWrist].x, p[P.rightWrist].y), handedness: 'Right' };
  const onImageRight = { landmarks: hand(p[P.leftWrist].x, p[P.leftWrist].y), handedness: 'Left' };
  const got = assignHands([onImageRight, onImageLeft], p);
  assert.equal(got.right, onImageLeft);
  assert.equal(got.left, onImageRight);
  // Without a pose the selfie label is flipped.
  const noPose = assignHands([{ landmarks: hand(0.2, 0.7), handedness: 'Left' }], null);
  assert.ok(noPose.right);
});

test('framing: good, too close, too far, off to the side', () => {
  assert.equal(framingCheck(pose()).ok, true);
  assert.match(framingCheck(pose({ sw: 0.5 })).hint, /ใกล้/);
  assert.match(framingCheck(pose({ sw: 0.08 })).hint, /ไกล/);
  assert.equal(framingCheck(null).ok, false);
});

test('reach calibration keeps the furthest comfortable reach, with safe limits', () => {
  const c = new ReachCalibrator();
  const sw = 0.25;
  // left arm straight out to the side (image right), then up
  c.add(pose({ lw: { x: 0.5 + sw / 2 + 0.3, y: 0.55 } }));
  c.add(pose({ lw: { x: 0.5 + sw / 2, y: 0.55 - 0.2 } }));
  const r = c.result();
  assert.ok(Math.abs(r.left.side - 0.3 / sw) < 0.01);
  assert.ok(Math.abs(r.left.up - 0.2 / sw) < 0.01);
  // right arm never moved: falls back to defaults
  assert.deepEqual(r.right, DEFAULT_REACH.right);
});

test('reach targets stay on the right side and on screen', () => {
  const rng = makeRng(5);
  const p = pose();
  for (let i = 0; i < 200; i++) {
    const t = reachTarget(p, DEFAULT_REACH, 'left', rng);
    assert.ok(t.x > p[P.leftShoulder].x && t.x <= 0.93 && t.y >= 0.1 && t.y <= 0.9);
    const u = reachTarget(p, DEFAULT_REACH, 'right', rng);
    assert.ok(u.x < p[P.rightShoulder].x && u.x >= 0.07);
  }
});

test('hold steady: locks after 1.5 s, restarts on a change, forgives a dropped frame', () => {
  const h = new HoldTimer(1500);
  assert.equal(h.update(7, 0).locked, false);
  assert.equal(h.update(7, 1000).locked, false);
  assert.equal(h.update(null, 1100).value, 7); // one missed frame
  assert.equal(h.update(7, 1500).locked, true);
  h.update(3, 1600);
  assert.equal(h.update(3, 2000).locked, false);
  assert.equal(h.update(null, 2600).value, null); // hands gone
});

test('market sums always have answers you can show with fingers', () => {
  const rng = makeRng(9);
  for (let level = 1; level <= 5; level++) {
    for (let i = 0; i < 300; i++) {
      const q = mathQuestion(level, rng);
      assert.ok(Number.isInteger(q.answer) && q.answer >= 0 && q.answer <= 10, q.text);
      assert.ok(q.text.length > 5 && q.say.length > 5);
    }
  }
  assert.match(mathQuestion(1, makeRng(1)).text, /\+/);
});

test('drum speeds and alternating shapes', () => {
  assert.equal(bpmForLevel(1), 40);
  assert.equal(bpmForLevel(5), 60);
  assert.deepEqual(expectedOnBeat(0), { right: 'fist', left: 'open' });
  assert.deepEqual(expectedOnBeat(1), { right: 'open', left: 'fist' });
});

test('a beat counts when the right shapes are held near it', () => {
  const exp = { right: 'fist', left: 'open' };
  const good = [{ t: 1000, right: 'fist', left: 'open' }, { t: 1033, right: 'fist', left: 'open' }];
  assert.equal(judgeBeat(good, 1000, 1500, exp), true);
  assert.equal(judgeBeat(good.slice(0, 1), 1000, 1500, exp), false, 'one frame is a flicker');
  assert.equal(judgeBeat(good, 3000, 1500, exp), false, 'too early');
  const wrong = good.map((s) => ({ ...s, right: 'open', left: 'fist' }));
  assert.equal(judgeBeat(wrong, 1000, 1500, exp), false);
});

test('shopping lists grow from 3 to 6 and distractors are different items', () => {
  assert.equal(listSizeForLevel(1), 3);
  assert.equal(listSizeForLevel(5), 6);
  const rng = makeRng(3);
  for (let level = 1; level <= 5; level++) {
    const r = shoppingRound(level, rng);
    assert.equal(r.list.length, listSizeForLevel(level));
    const names = new Set(r.list.map((i) => i.name));
    assert.ok(r.distractors.every((d) => !names.has(d.name)));
    assert.equal(r.queue.length, r.list.length + r.distractors.length);
  }
});

test('Simon says: harder actions only at higher levels, never 3 stay-still turns in a row', () => {
  const rng = makeRng(11);
  const easy = simonCommands(1, 40, rng);
  assert.ok(easy.every((c) => c.action.startsWith('raise')));
  assert.equal(easy[0].says, true);
  const hard = simonCommands(3, 200, rng);
  let still = 0;
  for (const c of hard) {
    still = c.says ? 0 : still + 1;
    assert.ok(still <= 2);
    assert.equal(c.text.startsWith('แม่ค้าบอกว่า'), c.says);
  }
  assert.ok(hard.some((c) => c.action === 'rightToLeftEar'));
});

test('pose actions: raise right, raise both, touch nose, cross to the ear', () => {
  const sw = 0.25; const sy = 0.55;
  const rightUp = pose({ rw: { x: 0.5 - sw / 2, y: sy - 0.15 } });
  assert.equal(doingAction(rightUp, 'raiseRight'), true);
  assert.equal(doingAction(rightUp, 'raiseLeft'), false);
  assert.equal(doingAction(rightUp, 'raiseBoth'), false);
  const both = pose({ rw: { x: 0.35, y: sy - 0.15 }, lw: { x: 0.65, y: sy - 0.15 } });
  assert.equal(doingAction(both, 'raiseBoth'), true);
  const nose = pose({ rw: { x: 0.5, y: sy - 0.12 } });
  assert.equal(doingAction(nose, 'touchNose'), true);
  const cross = pose({ rw: { x: 0.56, y: sy - 0.17 } }); // right hand at the left ear
  assert.equal(doingAction(cross, 'rightToLeftEar'), true);
  assert.equal(anyAction(pose()), false, 'hands resting in the lap');
});

test('warm-up counts a raise only after the arms come back down', () => {
  const c = new RaiseCounter();
  const up = pose({ rw: { x: 0.35, y: 0.3 }, lw: { x: 0.65, y: 0.3 } });
  const down = pose();
  c.add(down); c.add(up); c.add(up);
  assert.equal(c.count, 0);
  c.add(down);
  assert.equal(c.count, 1);
  c.add(up); c.add(down); c.add(up); c.add(down);
  assert.equal(c.count, 3);
});

test('stars, levels and the streak', () => {
  assert.equal(starsFor(1), 3);
  assert.equal(starsFor(0.7), 2);
  assert.equal(starsFor(0.1), 1, 'playing always earns a star');
  assert.equal(starsFor(0.1, false), 0);
  assert.equal(nextLevel(1, 0.9), 2);
  assert.equal(nextLevel(5, 1), 5);
  assert.equal(nextLevel(1, 0.2), 1);
  assert.equal(nextLevel(3, 0.6), 3);
  const today = new Date(2026, 11, 17);
  const k = (d) => dayKey(new Date(2026, 11, d));
  assert.equal(streak([k(15), k(16), k(17)], today), 3);
  assert.equal(streak([k(15), k(16)], today), 2, "yesterday's streak still counts before playing today");
  assert.equal(streak([k(13), k(17)], today), 1);
  assert.equal(streak([], today), 0);
  assert.match(encouragement(12, 12), /เก่ง/);
});
