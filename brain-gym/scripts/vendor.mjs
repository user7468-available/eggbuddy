// Copies MediaPipe's JS + WebAssembly from node_modules and downloads the two
// models into this folder, so the app is fully self-hosted: once the page is
// open, nothing (and certainly no video) is sent anywhere.
// Run: npm ci && npm run vendor
import { copyFile, mkdir, writeFile, stat } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const pkg = join(root, 'node_modules/@mediapipe/tasks-vision');

const copies = [
  ['vision_bundle.mjs', 'vendor/vision_bundle.mjs'],
  ['wasm/vision_wasm_internal.js', 'vendor/wasm/vision_wasm_internal.js'],
  ['wasm/vision_wasm_internal.wasm', 'vendor/wasm/vision_wasm_internal.wasm'],
];

// Pinned model versions ("/1/"), lite pose model for slower tablets.
const models = {
  'models/pose_landmarker_lite.task':
    'https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/1/pose_landmarker_lite.task',
  'models/gesture_recognizer.task':
    'https://storage.googleapis.com/mediapipe-models/gesture_recognizer/gesture_recognizer/float16/1/gesture_recognizer.task',
};

for (const [from, to] of copies) {
  await mkdir(dirname(join(root, to)), { recursive: true });
  await copyFile(join(pkg, from), join(root, to));
  console.log('copied', to);
}

for (const [to, url] of Object.entries(models)) {
  const dest = join(root, to);
  try {
    if ((await stat(dest)).size > 100000) {
      console.log('have', to);
      continue;
    }
  } catch {}
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
  await mkdir(dirname(dest), { recursive: true });
  await writeFile(dest, Buffer.from(await res.arrayBuffer()));
  console.log('downloaded', to);
}
