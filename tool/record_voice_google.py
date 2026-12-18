#!/usr/bin/env python3
"""Record EggBuddy narrator samples with Google Cloud Text-to-Speech.

A first step before re-recording the whole app: a few lines in English and
Thai, in two female and two male voices per language, so the voices can be
heard and one of each picked.

  python3 tool/record_voice_google.py --sample

Writes tool/voice_samples/google/<lang>-<gender>-<voice>-<n>.mp3, a
README.md listing them and voices.txt with every voice Google offers for
the two languages.

The API key comes from the GOOGLE_TTS_API_KEY environment variable (a
GitHub Actions secret). It is sent in a request header, never in a URL,
and never written to any file.

English lines are recorded part by part and joined, exactly as the app
plays them (tool/voice_sample_lines.json). Thai lines are recorded whole.
"""

import argparse
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAMPLE_LINES = os.path.join(ROOT, "tool", "voice_sample_lines.json")
SAMPLES = os.path.join(ROOT, "tool", "voice_samples", "google")
API = os.environ.get("GOOGLE_TTS_API_URL", "https://texttospeech.googleapis.com/v1")

LANGS = {"en": "en-US", "th": "th-TH"}

# The same lines the listening page uses, as the app says them in Thai.
THAI_SAMPLES = [
    "สวัสดี! ฉันเป็นผู้บรรยายของ EggBuddy",
    "สมบูรณ์แบบ! ได้ 3 ดาว!",
    "น้ำขึ้นให้รีบ… ตัวเลือกคือ ตัก หรือ ว่าย",
    "ยังไม่ใช่ คำตอบคือ ตัก",
    "นั่งตัวตรง วางเท้าราบกับพื้น หายใจเข้าช้า ๆ… แล้วหายใจออก",
]

# Google's most natural voices first. Chirp 3: HD voices share names across
# languages (Aoede, Kore, Charon, Puck…); these are tried first, in order.
FAMILIES = ["Chirp3-HD", "Chirp-HD", "Neural2", "Wavenet", "Standard"]
PREFERRED = {
    "female": ["Aoede", "Kore", "Leda", "Zephyr", "Despina"],
    "male": ["Charon", "Puck", "Orus", "Fenrir", "Iapetus"],
}
PER_GENDER = 2


def request(path, key, body=None):
    req = urllib.request.Request(
        API + path,
        data=None if body is None else json.dumps(body).encode(),
        headers={"X-Goog-Api-Key": key, "Content-Type": "application/json"},
        method="GET" if body is None else "POST",
    )
    problem = "busy"
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.loads(r.read())
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")[:400]
            if e.code == 429 or e.code >= 500:
                problem = f"{e.code} {detail}"
                time.sleep(5 * (attempt + 1))
                continue
            hint = ""
            low = detail.lower()
            if "billing" in low:
                hint = " -> Turn on billing for the Google Cloud project (the free allowance still applies)."
            elif "has not been used" in low or "disabled" in low:
                hint = " -> Enable 'Cloud Text-to-Speech API' in the Google Cloud project."
            elif "api key not valid" in low or e.code in (401, 403):
                hint = " -> Check the GOOGLE_TTS_API_KEY secret and the key's API restrictions."
            raise SystemExit(f"Google said {e.code}: {detail}{hint}")
        except urllib.error.URLError as e:
            problem = str(e)
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f"Could not reach Google Text-to-Speech: {problem}")


def family(name):
    for f in FAMILIES:
        if f"-{f}-" in name:
            return f
    return None


def pick_voices(voices, gender):
    """Up to PER_GENDER voices of that gender from the best family available."""
    want = gender.upper()
    mine = [v for v in voices if v.get("ssmlGender") == want and family(v["name"])]
    for fam in FAMILIES:
        found = [v["name"] for v in mine if family(v["name"]) == fam]
        if not found:
            continue
        short = lambda n: n.rsplit("-", 1)[-1]
        ranked = sorted(found, key=lambda n: (
            PREFERRED[gender].index(short(n)) if short(n) in PREFERRED[gender] else 99, n))
        return ranked[:PER_GENDER]
    return []


def tts(key, lang, voice, text):
    body = {
        "input": {"text": text},
        "voice": {"languageCode": LANGS[lang], "name": voice},
        "audioConfig": {"audioEncoding": "MP3", "sampleRateHertz": 24000},
    }
    return base64.b64decode(request("/text:synthesize", key, body)["audioContent"])


def lines_for(lang):
    """[(full text, [parts to record and join])]"""
    if lang == "th":
        return [(t, [t]) for t in THAI_SAMPLES]
    with open(SAMPLE_LINES) as f:
        return [(s["text"], [p["text"] for p in s["parts"]]) for s in json.load(f)]


def record_samples(key, langs, genders):
    os.makedirs(SAMPLES, exist_ok=True)
    for n in os.listdir(SAMPLES):
        if n.endswith(".mp3"):
            os.remove(os.path.join(SAMPLES, n))
    used = 0
    readme = ["Google Cloud Text-to-Speech narrator samples.",
              "English: joined from parts exactly as the app plays them. Thai: whole lines.", ""]
    catalogue = []
    for lang in langs:
        voices = request(f"/voices?languageCode={LANGS[lang]}", key).get("voices", [])
        catalogue.append(f"## {LANGS[lang]}")
        catalogue += sorted(f"{v['name']}  {v.get('ssmlGender', '')}" for v in voices)
        catalogue.append("")
        lines = lines_for(lang)
        for gender in genders:
            picked = pick_voices(voices, gender)
            if not picked:
                print(f"{LANGS[lang]} {gender}: no voice found")
                readme.append(f"- {LANGS[lang]} {gender}: no voice available")
                continue
            for voice in picked:
                short = voice.rsplit("-", 1)[-1]
                fam = family(voice)
                print(f"{LANGS[lang]} {gender}: {voice}")
                readme.append(f"## {lang}-{gender}-{short} ({voice}, {fam})")
                for n, (text, parts) in enumerate(lines, 1):
                    audio = b"".join(tts(key, lang, voice, p) for p in parts)
                    used += sum(len(p) for p in parts)
                    name = f"{lang}-{gender}-{short}-{n}.mp3"
                    with open(os.path.join(SAMPLES, name), "wb") as f:
                        f.write(audio)
                    readme.append(f"- {name}: {text}")
                readme.append("")
    with open(os.path.join(SAMPLES, "README.md"), "w") as f:
        f.write("\n".join(readme) + "\n")
    with open(os.path.join(SAMPLES, "voices.txt"), "w") as f:
        f.write("\n".join(catalogue) + "\n")
    print(f"Recorded {used} characters of samples (free allowance: 1 million a month).")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sample", action="store_true", help="record the sample lines")
    ap.add_argument("--langs", default="en,th")
    ap.add_argument("--voices", default="female,male")
    args = ap.parse_args()

    key = os.environ.get("GOOGLE_TTS_API_KEY", "").strip()
    if not key:
        raise SystemExit("GOOGLE_TTS_API_KEY is not set (add it as a repository secret).")
    if not args.sample:
        raise SystemExit("Only --sample is ready. The full recording comes after the voices are chosen.")
    langs = [l.strip() for l in args.langs.split(",") if l.strip() in LANGS]
    genders = [g.strip() for g in args.voices.split(",") if g.strip() in PREFERRED]
    record_samples(key, langs, genders)


if __name__ == "__main__":
    sys.exit(main())
