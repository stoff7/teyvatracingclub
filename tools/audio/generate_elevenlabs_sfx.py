#!/usr/bin/env python3
"""Zero-dependency ElevenLabs Sound Generation batch tool for Teyvat Racing Club.

Generates 10 high-impact F1 SFX into tools/audio/raw/sfx/<name>.mp3, backs up
the previous placeholder .wav files to tools/audio/raw/sfx_backup/, and converts
the new clips via ffmpeg to mono 44.1 kHz 16-bit PCM .wav in game/assets/audio/sfx/.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

API_URL = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"

SFX_PRESETS: list[dict[str, object]] = [
    {
        "name": "pit_wheelgun",
        "duration_seconds": 1.6,
        "prompt_influence": 0.45,
        "loop": False,
        "text": "Formula 1 pneumatic pit stop wheel gun screeching high RPM burst tightening a racing wheel nut, crisp close microphone, motorsport garage",
    },
    {
        "name": "pit_jack_release",
        "duration_seconds": 1.0,
        "prompt_influence": 0.45,
        "loop": False,
        "text": "Formula 1 pit stop front jack metallic clack drop followed by quick sharp tire chirp launch, crisp close recording",
    },
    {
        "name": "whoosh_overtake",
        "duration_seconds": 1.1,
        "prompt_influence": 0.45,
        "loop": False,
        "text": "Formula 1 race car high speed aerodynamic whoosh pass-by doppler sweep from left to right at 300 km/h, clean punchy swoosh",
    },
    {
        "name": "crash_heavy",
        "duration_seconds": 1.4,
        "prompt_influence": 0.45,
        "loop": False,
        "text": "Heavy motorsport car crash impact into barrier wall, crunching carbon fiber debris and deep thud, crisp sound effect",
    },
    {
        "name": "crash_light",
        "duration_seconds": 0.9,
        "prompt_influence": 0.45,
        "loop": False,
        "text": "Light racing car fender bump and carbon fiber scrape impact, short crisp motorsport contact sound",
    },
    {
        "name": "drs_open",
        "duration_seconds": 0.6,
        "prompt_influence": 0.50,
        "loop": False,
        "text": "Crisp mechanical hydraulic servo click and short airy snap of a race car rear wing flap opening, clean sci-fi motorsport UI feel",
    },
    {
        "name": "drs_close",
        "duration_seconds": 0.6,
        "prompt_influence": 0.50,
        "loop": False,
        "text": "Short firm mechanical latch snap closing a race car rear wing flap, clean muted thump click",
    },
    {
        "name": "penalty_gavel",
        "duration_seconds": 1.1,
        "prompt_influence": 0.50,
        "loop": False,
        "text": "Authoritative wooden judge gavel double strike on courtroom desk with subtle hall resonance, dramatic verdict sound",
    },
    {
        "name": "crowd_cheer",
        "duration_seconds": 3.5,
        "prompt_influence": 0.40,
        "loop": False,
        "text": "Large excited racing grandstand crowd cheering and applauding loudly at a Formula 1 finish line celebration",
    },
    {
        "name": "tire_screech",
        "duration_seconds": 2.5,
        "prompt_influence": 0.45,
        "loop": True,
        "text": "Seamless looping racing slick tires screeching and scrubbing on dry asphalt during hard cornering drift, steady pitch",
    },
]


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def find_ffmpeg() -> str:
    found = shutil.which("ffmpeg")
    if found:
        return found
    for candidate in ("/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"):
        if Path(candidate).exists():
            return candidate
    raise RuntimeError("ffmpeg not found. Install it (e.g. `brew install ffmpeg`).")


def download_sfx(api_key: str, preset: dict[str, object], out_path: Path) -> None:
    payload: dict[str, object] = {
        "text": str(preset["text"]),
        "duration_seconds": float(preset["duration_seconds"]),
        "prompt_influence": float(preset["prompt_influence"]),
        "loop": bool(preset["loop"]),
    }
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(
        API_URL,
        data=data,
        method="POST",
        headers={
            "xi-api-key": api_key,
            "Content-Type": "application/json",
            "Accept": "audio/mpeg",
        },
    )
    audio_bytes = b""
    last_err: Exception | None = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                audio_bytes = resp.read()
            last_err = None
            break
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")[:400]
            raise RuntimeError(f"HTTP {exc.code}: {body}") from exc
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_err = exc
            if attempt < 2:
                time.sleep(2.0 * (attempt + 1))
    if last_err is not None:
        raise RuntimeError(f"Network error after 3 attempts: {last_err}") from last_err

    if not audio_bytes or len(audio_bytes) < 200:
        raise RuntimeError(f"Empty or too-small response ({len(audio_bytes)} bytes).")

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(audio_bytes)


def convert_mp3_to_wav(ffmpeg: str, src: Path, dst: Path) -> None:
    cmd = [
        ffmpeg,
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-i",
        str(src),
        "-af",
        "aformat=sample_rates=44100:channel_layouts=mono,alimiter=limit=0.92",
        "-ac",
        "1",
        "-ar",
        "44100",
        "-c:a",
        "pcm_s16le",
        str(dst),
    ]
    subprocess.run(cmd, check=True)


def main() -> int:
    root = repo_root()
    parser = argparse.ArgumentParser(description="Generate F1 SFX via ElevenLabs Sound Generation API.")
    parser.add_argument("--api-key", default=os.environ.get("ELEVENLABS_API_KEY", ""))
    parser.add_argument("--raw-dir", type=Path, default=root / "tools" / "audio" / "raw" / "sfx")
    parser.add_argument("--backup-dir", type=Path, default=root / "tools" / "audio" / "raw" / "sfx_backup")
    parser.add_argument("--out-dir", type=Path, default=root / "game" / "assets" / "audio" / "sfx")
    parser.add_argument("--only", default="", help="Comma-separated SFX names to process.")
    parser.add_argument("--overwrite", action="store_true")
    parser.add_argument("--download-only", action="store_true")
    parser.add_argument("--convert-only", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    only_names = {s.strip() for s in args.only.split(",") if s.strip()}
    selected = [p for p in SFX_PRESETS if not only_names or str(p["name"]) in only_names]
    if not selected:
        print("No matching SFX presets selected.", file=sys.stderr)
        return 1

    total_sec = sum(float(p["duration_seconds"]) for p in selected)
    print(f"Selected {len(selected)} SFX preset(s), total duration: {total_sec:.1f}s (~{int(round(total_sec * 40))} credits).")

    if args.dry_run:
        for p in selected:
            print(f"[DRY-RUN] {p['name']}.wav ({p['duration_seconds']}s, loop={p['loop']}): {p['text']}")
        return 0

    if not args.convert_only:
        api_key = args.api_key.strip()
        if not api_key:
            print("Missing API key. Set ELEVENLABS_API_KEY or pass --api-key.", file=sys.stderr)
            return 1
        downloaded = 0
        for idx, p in enumerate(selected, start=1):
            name = str(p["name"])
            raw_mp3 = args.raw_dir / f"{name}.mp3"
            if raw_mp3.exists() and not args.overwrite:
                print(f"[{idx}/{len(selected)}] Skipping existing {raw_mp3.name}")
                continue
            print(f"[{idx}/{len(selected)}] Generating {name}.mp3 ({p['duration_seconds']}s, loop={p['loop']})...", flush=True)
            try:
                download_sfx(api_key, p, raw_mp3)
                downloaded += 1
            except RuntimeError as exc:
                print(f"[ERROR] Failed {name}: {exc}", file=sys.stderr)
                return 1
            if idx < len(selected):
                time.sleep(0.2)
        print(f"Downloaded {downloaded} new SFX clip(s) into {args.raw_dir}")

    if not args.download_only:
        ffmpeg = find_ffmpeg()
        args.backup_dir.mkdir(parents=True, exist_ok=True)
        args.out_dir.mkdir(parents=True, exist_ok=True)
        converted = 0
        for p in selected:
            name = str(p["name"])
            raw_mp3 = args.raw_dir / f"{name}.mp3"
            if not raw_mp3.exists():
                print(f"[WARN] Raw file missing, skipping convert: {raw_mp3}", file=sys.stderr)
                continue
            dst_wav = args.out_dir / f"{name}.wav"
            backup_wav = args.backup_dir / f"{name}.wav"
            if dst_wav.exists() and not backup_wav.exists():
                shutil.copy2(dst_wav, backup_wav)
            convert_mp3_to_wav(ffmpeg, raw_mp3, dst_wav)
            print(f"[OK] {dst_wav.name} ({dst_wav.stat().st_size} bytes)")
            converted += 1
        print(f"Converted {converted} SFX file(s) -> {args.out_dir} (backups in {args.backup_dir})")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
