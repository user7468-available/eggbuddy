// Camera + MediaPipe. Everything runs inside this browser tab: frames go
// from the <video> element straight into the on-device models and are never
// uploaded, recorded or stored.

const VENDOR = new URL('../vendor/', import.meta.url).href;
const MODELS = new URL('../models/', import.meta.url).href;

/**
 * Latest detections, in raw (un-mirrored) image coordinates:
 *   pose:  33 landmarks or null
 *   hands: [{ landmarks, handedness: 'Left'|'Right', gesture: {categoryName, score} }]
 */
export class Vision {
  constructor(video) {
    this.video = video;
    this.pose = null;
    this.hands = [];
    this.need = { pose: true, hands: false };
    this.delegate = null;
    this.slow = 0; // 0 normal, 1 alternate models, 2 also cap the frame rate
    this._listeners = new Set();
    this._times = [];
    this._frame = 0;
    this._lastVideoTime = -1;
    this._lastRun = 0;
    this._running = false;
    this.fake = typeof window !== 'undefined' && new URLSearchParams(location.search).has('test');
  }

  onFrame(cb) {
    this._listeners.add(cb);
    return () => this._listeners.delete(cb);
  }

  /** Asks for the camera. Throws a Thai message on failure. */
  async startCamera() {
    if (this.fake) return;
    if (this.stream) return;
    if (!navigator.mediaDevices?.getUserMedia) {
      throw new Error('เบราว์เซอร์นี้ใช้กล้องไม่ได้ ลองเปิดด้วย Chrome หรือ Safari รุ่นใหม่นะคะ');
    }
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        audio: false,
        video: { facingMode: 'user', width: { ideal: 960 }, height: { ideal: 540 }, frameRate: { ideal: 30 } },
      });
    } catch (e) {
      if (e && (e.name === 'NotAllowedError' || e.name === 'SecurityError')) {
        throw new Error('ยังไม่ได้อนุญาตให้ใช้กล้อง กดอนุญาตที่แถบด้านบนของเบราว์เซอร์ แล้วลองใหม่นะคะ');
      }
      throw new Error('เปิดกล้องไม่ได้ ตรวจดูว่ามีกล้องต่ออยู่ และไม่มีโปรแกรมอื่นใช้อยู่นะคะ');
    }
    this.video.srcObject = this.stream;
    await this.video.play().catch(() => {});
  }

  stopCamera() {
    this._running = false;
    this.stream?.getTracks().forEach((t) => t.stop());
    this.stream = null;
    this.video.srcObject = null;
  }

  /** Loads both models once, on the GPU if possible, else the CPU. */
  async loadModels() {
    if (this.fake || this.poseModel) return;
    const { FilesetResolver, PoseLandmarker, GestureRecognizer } = await import(`${VENDOR}vision_bundle.mjs`);
    const fileset = await FilesetResolver.forVisionTasks(`${VENDOR}wasm`);
    const make = async (delegate) => {
      const pose = await PoseLandmarker.createFromOptions(fileset, {
        baseOptions: { modelAssetPath: `${MODELS}pose_landmarker_lite.task`, delegate },
        runningMode: 'VIDEO',
        numPoses: 1,
        minPoseDetectionConfidence: 0.5,
        minTrackingConfidence: 0.5,
      });
      // The gesture recogniser also returns the 21 hand landmarks, so a
      // separate HandLandmarker would only double the work.
      const hands = await GestureRecognizer.createFromOptions(fileset, {
        baseOptions: { modelAssetPath: `${MODELS}gesture_recognizer.task`, delegate },
        runningMode: 'VIDEO',
        numHands: 2,
        minHandDetectionConfidence: 0.5,
        minTrackingConfidence: 0.5,
      });
      return { pose, hands };
    };
    let m;
    try {
      m = await make('GPU');
      this.delegate = 'GPU';
    } catch (e) {
      console.warn('GPU delegate failed, using CPU', e);
      m = await make('CPU');
      this.delegate = 'CPU';
    }
    this.poseModel = m.pose;
    this.handModel = m.hands;
  }

  start() {
    if (this._running) return;
    this._running = true;
    const tick = () => {
      if (!this._running) return;
      this._step();
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }

  stop() {
    this._running = false;
  }

  /** Test hook: feed detections without a camera (?test in the URL). */
  inject({ pose = null, hands = [] } = {}) {
    this.pose = pose;
    this.hands = hands;
  }

  _emit(now) {
    for (const cb of this._listeners) {
      try {
        cb(this, now);
      } catch (e) {
        console.error(e);
      }
    }
  }

  _step() {
    const now = performance.now();
    if (this.fake) {
      this._emit(now);
      return;
    }
    const v = this.video;
    if (!this.poseModel || v.readyState < 2 || v.currentTime === this._lastVideoTime) {
      this._emit(now);
      return;
    }
    // On a slow device, cap at ~12 fps so the page stays responsive.
    if (this.slow >= 2 && now - this._lastRun < 80) {
      this._emit(now);
      return;
    }
    this._lastVideoTime = v.currentTime;
    this._lastRun = now;
    this._frame++;
    const t0 = performance.now();
    const both = this.need.pose && this.need.hands;
    // Slow mode: run the two models on alternate frames.
    const doPose = this.need.pose && (!both || this.slow === 0 || this._frame % 2 === 0);
    const doHands = this.need.hands && (!both || this.slow === 0 || this._frame % 2 === 1);
    try {
      if (doPose) {
        const r = this.poseModel.detectForVideo(v, now);
        this.pose = r.landmarks?.[0] ?? null;
      }
      if (doHands) {
        const r = this.handModel.recognizeForVideo(v, now);
        this.hands = (r.landmarks || []).map((landmarks, i) => ({
          landmarks,
          handedness: r.handedness?.[i]?.[0]?.categoryName ?? r.handednesses?.[i]?.[0]?.categoryName,
          gesture: r.gestures?.[i]?.[0] ?? null,
        }));
      }
      if (!this.need.hands) this.hands = [];
    } catch (e) {
      console.error('detect failed', e);
    }
    this._measure(performance.now() - t0);
    this._emit(now);
  }

  _measure(ms) {
    this._times.push(ms);
    if (this._times.length < 30) return;
    const avg = this._times.reduce((a, b) => a + b, 0) / this._times.length;
    this._times = [];
    const was = this.slow;
    if (avg > 70) this.slow = 2;
    else if (avg > 38) this.slow = Math.max(this.slow, 1);
    else if (avg < 20) this.slow = 0;
    if (was !== this.slow) console.info(`detection ${avg.toFixed(0)} ms/frame → slow mode ${this.slow}`);
  }
}
