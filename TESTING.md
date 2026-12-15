# Testing EggBuddy on a real phone + ESP32 + ESP32-CAM

Work through the sections in order. Each check has a ✅ box to tick.
Things that are heuristics / test-only are marked ⚠️.

---

## 0. What you need

- Android phone, Android 7.0 or newer (Android 12+ is the main target), with a USB cable
- ESP32 DevKit V1 + 360° (continuous) servo + TTP223 touch module + jumper wires
- 5 V supply for the servo (USB power bank / 4×AA) — **not** the ESP32 3V3 pin
- ESP32-CAM (AI-Thinker) + ESP32-CAM-MB programmer board (or a 5 V FTDI adapter)
- A 2.4 GHz Wi-Fi network (the ESP32-CAM can't use 5 GHz) — or use the camera's own hotspot
- Optional: a free Gemini API key from https://aistudio.google.com/apikey

---

## No hardware yet? (phone only, or the emulator)

The app works without any ESP32 boards. The Robot tab just shows "Not connected".

- **Phone only:** everything except the robot works, including Vision with the phone's own camera (reps, mood, falls). Do sections 1, 2, 6, 7 and 8.
- **On the PC (emulator `EggBuddy_Pixel`, already set up):**
  ```powershell
  flutter emulators --launch EggBuddy_Pixel
  ```
  ```powershell
  flutter run
  ```
  Login, Home, My day, Play and dark mode work. Bluetooth doesn't exist in the emulator, and its camera is a fake test scene.

---

## 1. Put the app on the phone

1. Finish `SETUP_ISSUES.md` (Android Studio cmdline-tools + licenses).
2. Phone: Settings → About phone → tap **Build number** 7× → Developer options → turn on **USB debugging**. Plug in and tap **Allow**.
3. (Optional, for AI activities) copy `env/.env.example` to `env/.env` and paste your key after `GEMINI_API_KEY=`.
   ⚠️ The key is packed inside the APK — only for testing, don't share the APK.
4. In this folder run:
   ```powershell
   flutter devices
   ```
   Your phone must be listed. Then:
   ```powershell
   flutter run
   ```
   (or install `build/app/outputs/flutter-apk/app-debug.apk` by hand.)

---

## 2. Phase 1 – Login

- ✅ App opens on the EggBuddy login screen with the egg mascot bobbing.
- ✅ **New account**: username `grandma_01`, name `Malee`, password `123456` → lands on Home, greeting says "Good …, Malee".
- ✅ Wrong inputs show friendly errors: username `ab` (too short), password `123` (too short), same username twice ("already taken").
- ✅ Close the app fully and reopen → still signed in.
- ✅ Tap the round avatar (top right) → **Sign out** → back to login. Sign in again; wrong password says "Wrong username or password."
- ✅ Settings sheet: switch **Light / Auto / Dark** — every page stays readable in dark mode.

---

## 3. Robot firmware (ESP32 DevKit V1)

### Wiring

| From | To |
|---|---|
| Servo signal (orange/yellow) | GPIO 13 |
| Servo + (red) | 5 V external supply + |
| Servo − (brown/black) | external supply − **and** ESP32 GND (common ground!) |
| TTP223 VCC | 3V3 |
| TTP223 GND | GND |
| TTP223 I/O | GPIO 4 |

### Flash

1. Arduino IDE → Boards Manager → install **esp32 by Espressif**.
2. Library Manager → install **ESP32Servo**.
3. Open `firmware/esp32_robot/esp32_robot.ino`, board **ESP32 Dev Module**, pick the COM port, Upload.
   (If upload hangs on "Connecting…", hold the **BOOT** button until it starts.)
4. Serial Monitor at **115200** → should print `Advertising as "EggBuddy"`. Blue LED blinks.

### Calibrate the servo (once)

- After boot the servo should be **still**. If it creeps, change `STOP_US` (e.g. 1490 or 1510) and re-upload, or turn the servo's trim screw.
- If "Forward" spins the wrong way, set `INVERT_SERVO true`.

### Optional quick test without the app

Install **nRF Connect** on the phone → scan → connect to *EggBuddy* → the service `6E400001…` → enable notifications on `6E400003` → write text `F:50` to `6E400002` → servo spins for ~1 s then stops by itself (safety timeout). Touch the TTP223 → you see `T:1` / `T:0`.

---

## 4. Phase 2 – Robot control in the app

- ✅ Robot tab → **Find my robot** → Android 12+ asks for **Nearby devices** → Allow. (Android 11 and older asks for Location instead.)
- ✅ "EggBuddy" appears with signal dots → tap it → status pill turns **Connected**, mascot smiles, ESP32 LED stays on.
- ✅ Hold **Forward** → servo spins; let go → it stops within ~0.25 s.
- ✅ Hold **Back / Left / Right** → spins the other way / slower (single-servo mode).
- ✅ Big red **STOP** stops it.
- ✅ Speed slider 10 → 100 changes the speed.
- ✅ Hold Forward, then turn Bluetooth off on the phone → robot stops by itself within 1 s (safety timeout); app shows "Robot disconnected".
- ✅ Touch the TTP223 → card turns pink "Someone is patting me!", head-pat counter goes up.
- ✅ **Wiggle** button → servo shakes back and forth.
- ✅ Permission denied twice → app shows **Open settings** button that opens the app's settings page.

---

## 5. ESP32-CAM firmware

1. In `firmware/esp32_cam/esp32_cam.ino` set `WIFI_SSID` and `WIFI_PASS` (2.4 GHz network the phone is also on).
2. Arduino IDE: board **AI Thinker ESP32-CAM**, **PSRAM: Enabled**, Partition **Huge APP**.
3. Flash with the ESP32-CAM-MB board (or FTDI 5 V with GPIO0 → GND, then remove the jumper and press RESET).
4. Serial Monitor 115200 prints:
   ```
   Stream URL for the app: http://192.168.x.x:81/stream
   ```
   No router found after 15 s? It starts hotspot **EggBuddy-Cam** (password `eggbuddy123`), URL `http://192.168.4.1:81/stream`.
5. Check in the phone's browser: open `http://<ip>/` — you should see a still picture. **Then close that tab:** the live stream serves one viewer at a time, so an open tab blocks the app.

### In the app

- ✅ Robot tab → *Robot eyes* → ✎ → paste the stream URL → **Save** → **Show camera** → live picture with red "LIVE  n fps" badge (expect ~15–20 fps at the default 400×296; ~8–12 fps if set to VGA).
- ✅ **Stop** stops it. Unplug the camera while live → friendly "Cannot reach the camera…" message.
- ✅ Phone on the EggBuddy-Cam hotspot: Android may warn "no internet" — choose **Stay connected**.

---

## 6. Phase 3 – Vision

Stand the phone (or robot) 2–3 m away so your **whole body** is in view, good light.

- ✅ Vision → *Phone camera* → **Start** → camera permission → preview with a skeleton drawn on you.
- ✅ Switch camera button flips front/back.
- ✅ **Sit-to-stand / squat**: do 5 slow reps → counter reaches 5, the phone says the numbers, robot wiggles at 5. A tiny knee bend should **not** count ("Bend your knees a little more").
- ✅ Lean far forward while squatting → "Keep your chest up".
- ✅ **Arm raises**: raise both arms overhead 5× → 5. Raise only one arm high → "Lift both arms together".
- ✅ *How you look*: smile → **Happy**; close eyes ~4 s → **Sleepy**; neutral face → **Calm**. Mascot face follows.
- ✅ "Talk to me" off → no more voice.
- ✅ *Hand signals* (robot connected, switch on): hold for 1 s and watch the progress bar
  - both hands up → robot stops
  - one hand up → robot moves forward ~1 s
  - left / right arm straight out → short turn
  - both arms out (T) → wiggle
- ⚠️ **Fall test — do it safely**: lie down on a mat/bed (or have a helper drop down to a sitting/lying position quickly). Within ~2–5 s: big red "Are you okay?" dialog + voice, robot stops. Tap **I'm OK**. Try again and tap **I need help**. Both show in the log. Standing, sitting and squatting normally should **not** trigger it.
- ✅ *Robot camera*: same features using the ESP32-CAM stream (slower; ~3–8 detections/s).
- ✅ Switch to another tab → phone camera turns off.

---

## 7. Phase 4 – Daily log ("My day")

- ✅ After the tests above, *My day* shows tiles: exercise reps, main mood, head pats, activities (and fall alerts if any).
- ✅ Bar chart shows coloured stacks at the hours you tested; legend colours match the timeline icons.
- ✅ Mood pie appears once a mood has been logged.
- ✅ Timeline lists every event with time, label and "% sure", newest first.
- ✅ **Week** view shows Mon–Sun bars; ◀ goes back a week/day; ▶ is disabled on the current period.
- ✅ Do a rep while the log tab is in the background → switch back → it's already there.
- ✅ Sign in as a second user → their log is empty (logs are per user).
- ✅ **Clear my whole log** asks first, then empties it.

---

## 8. Phase 5 – Activities ("Play")

### Without a key (or in airplane mode)
- ✅ Play tab shows 3 picks with **Offline picks** and a note saying why.
- ✅ Order depends on time: morning = exercise first, afternoon = memory first, evening/night = question first with a calm exercise.
- ✅ **Question**: read aloud automatically, *Read aloud* repeats, *Hint* shows a hint, typing an answer + **Tell EggBuddy** gives a thank-you, **Done** saves it and the robot wiggles.
- ✅ **Memory game**: words shown with countdown → pick them from the list → stars + %; robot wiggles at ≥50 %.
- ✅ **Exercise**: step list → Start → spoken step, countdown ring, Pause / Next → "All done!".
- ✅ "Or choose" tiles give a new random item of that kind; recently played items aren't repeated.
- ✅ Finished activities appear in *My day* as "Activity".

### With a Gemini key and internet
- ✅ Pill says **Picked by Gemini AI**, greeting uses your name.
- ✅ Refresh button → a different plan (quota: a few refreshes per minute on the free tier).
- ✅ Play a few memory games scoring 100 % → refresh → AI memory sets get longer (5–6 words).
- ✅ Question → type an answer → **Tell EggBuddy** → short warm AI reply, read aloud.
- ✅ Put a wrong key in `env/.env`, rebuild → app shows "The Gemini API key was not accepted — using offline picks".
- If you see *model … was not found*: set `GEMINI_MODEL=` in `env/.env` to a current model name from AI Studio and rebuild.

---

## 9. General checks

- ✅ All text is readable at arm's length; buttons are easy to hit.
- ✅ Phone Settings → Display → **Font size** max → pages still fit (they scroll).
- ✅ Dark mode on every page.
- ✅ Rotate the phone during Vision → skeleton still lines up (portrait is the main target).

## Troubleshooting

| Problem | Try |
|---|---|
| Robot not found | ESP32 powered? Serial says "Advertising"? Phone Bluetooth on? Disconnect it from nRF Connect first — only one phone can connect |
| Connects then drops | Servo powered from ESP32 → brown-out. Use the separate 5 V supply with common GND |
| Servo creeps when stopped | Adjust `STOP_US` |
| Camera "Cannot reach" | Phone and camera on the same 2.4 GHz Wi-Fi? Correct IP? Try `http://<ip>/` in the browser |
| ESP32-CAM reboots / "Brownout" | Needs a stable 5 V ≥500 mA supply |
| No skeleton | Step back so shoulders to ankles are visible; more light |
| Falls not detected | Camera must see the hips; a fall straight towards the camera is hard to see — side view works best |
