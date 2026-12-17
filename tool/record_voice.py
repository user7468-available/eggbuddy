#!/usr/bin/env python3
"""Record the EggBuddy narrator lines once with ElevenLabs.

Reads tool/voice_lines.json (made by test/voice_lines_test.dart), records
every line that is not recorded yet into assets/voice/<female|male>/<id>.mp3
and updates assets/voice/manifest.json. Safe to run again: it only records
what is missing, so a free plan can finish over a few months.

The API key comes from the ELEVENLABS_API_KEY environment variable (a GitHub
Actions secret). It is never written to any file.

  python3 tool/record_voice.py --max-chars 9000 --voices female,male
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LINES = os.path.join(ROOT, "tool", "voice_lines.json")
OUT = os.path.join(ROOT, "assets", "voice")
MANIFEST = os.path.join(OUT, "manifest.json")
API = os.environ.get("ELEVENLABS_API_URL", "https://api.elevenlabs.io/v1")

# ElevenLabs' ready-made voices (warm and clear). Overridable per run.
DEFAULT_VOICES = {
    "female": "21m00Tcm4TlvDq8ikWAM",  # Rachel: calm, clear
    "male": "nPczCjzI2devNBz1zQrb",    # Brian: deep, warm narrator
}
MODEL = "eleven_flash_v2_5"
FORMAT = "mp3_22050_32"  # small files, fine for speech


class OutOfCredits(Exception):
    pass


def request(path, key, body=None):
    req = urllib.request.Request(
        API + path,
        data=None if body is None else json.dumps(body).encode(),
        headers={"xi-api-key": key, "Content-Type": "application/json"},
        method="GET" if body is None else "POST",
    )
    problem = "busy"
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")[:300]
            if e.code == 402 or (e.code == 401 and ("quota" in detail or "credits" in detail)):
                raise OutOfCredits(detail)
            if e.code == 429 or e.code >= 500:
                problem = f"{e.code} {detail}"
                time.sleep(5 * (attempt + 1))
                continue
            raise SystemExit(f"ElevenLabs said {e.code}: {detail}")
        except urllib.error.URLError as e:
            problem = str(e)
            time.sleep(5 * (attempt + 1))
    raise SystemExit(f"Could not reach ElevenLabs: {problem}")


def pick_voice(key, gender, wanted):
    """The wanted voice if this account can use it, else a ready-made voice of that gender."""
    voices = json.loads(request("/voices", key)).get("voices", [])
    ids = {v["voice_id"]: v for v in voices}
    if wanted in ids:
        return wanted, ids[wanted].get("name", wanted)
    for v in voices:
        if (v.get("labels") or {}).get("gender") == gender and v.get("category") == "premade":
            print(f"  {wanted} not available, using {v['name']} instead")
            return v["voice_id"], v["name"]
    names = ", ".join(f"{v['name']} ({v['voice_id']})" for v in voices[:20])
    raise SystemExit(f"No {gender} voice found. Voices on this account: {names}")


def load_manifest(total):
    m = {"female": [], "male": [], "total": total, "voices": {}}
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            m.update(json.load(f))
    m["total"] = total
    return m


def save_manifest(m):
    out = dict(m)
    for g in ("female", "male"):
        out[g] = sorted(set(m.get(g, [])))
    with open(MANIFEST, "w") as f:
        json.dump(out, f, indent=1)
        f.write("\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--max-chars", type=int, default=9000,
                    help="stop after this many characters (protects the monthly allowance)")
    ap.add_argument("--voices", default="female,male")
    ap.add_argument("--female-voice", default=os.environ.get("FEMALE_VOICE") or DEFAULT_VOICES["female"])
    ap.add_argument("--male-voice", default=os.environ.get("MALE_VOICE") or DEFAULT_VOICES["male"])
    args = ap.parse_args()

    key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not key:
        raise SystemExit("ELEVENLABS_API_KEY is not set (add it as a repository secret).")

    with open(LINES) as f:
        lines = json.load(f)
    m = load_manifest(len(lines))
    used = 0
    wanted = {"female": args.female_voice, "male": args.male_voice}

    try:
        for gender in [g.strip() for g in args.voices.split(",") if g.strip()]:
            folder = os.path.join(OUT, gender)
            os.makedirs(folder, exist_ok=True)
            done = set(m.get(gender, []))
            m[gender] = done  # same set: the manifest always matches the files
            # A file left from an earlier run counts as done.
            done |= {n[:-4] for n in os.listdir(folder) if n.endswith(".mp3")}
            todo = [l for l in lines if l["id"] not in done]
            if not todo:
                print(f"{gender}: all {len(lines)} lines already recorded")
                continue
            voice_id, name = pick_voice(key, gender, wanted[gender])
            m["voices"][gender] = name
            print(f"{gender}: {len(todo)} lines to record with {name}")
            for i, line in enumerate(todo):
                if used + len(line["text"]) > args.max_chars:
                    print(f"Stopping at the {args.max_chars}-character limit for this run.")
                    raise OutOfCredits("run limit")
                audio = request(
                    f"/text-to-speech/{voice_id}?output_format={FORMAT}",
                    key,
                    {
                        "text": line["text"],
                        "model_id": MODEL,
                        "voice_settings": {"stability": 0.6, "similarity_boost": 0.75, "speed": 0.9},
                    },
                )
                with open(os.path.join(folder, line["id"] + ".mp3"), "wb") as f:
                    f.write(audio)
                done.add(line["id"])
                used += len(line["text"])
                if i % 50 == 0:
                    save_manifest(m)
                    print(f"  {len(done)}/{len(lines)}")
    except OutOfCredits as e:
        print(f"Paused: {e}. Run again later (next month on the free plan) to continue.")
    finally:
        save_manifest(m)
        print(f"Recorded this run: {used} characters. "
              f"Female {len(m['female'])}/{len(lines)}, male {len(m['male'])}/{len(lines)}.")


if __name__ == "__main__":
    sys.exit(main())
