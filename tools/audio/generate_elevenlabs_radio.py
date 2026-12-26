#!/usr/bin/env python3
"""Zero-dependency ElevenLabs TTS batch generator for Teyvat Racing Club.

Reads radio clips from docs/RADIO_VOICE_SCRIPT.md, downloads raw .mp3 files via
the ElevenLabs Text-to-Speech API into tools/audio/raw/<folder>/<clip_id>.mp3,
skips already-downloaded files to conserve free-tier credits, and then runs
tools/audio/process_f1_radio.py to apply the F1 team-radio filter into
game/assets/audio/radio/<folder>/<clip_id>.ogg.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ROW_RE = re.compile(r"^\|\s*`([a-zA-Z0-9_]+)\.(?:ogg|wav|mp3)`\s*\|\s*(.+?)\s*\|")
API_BASE = "https://api.elevenlabs.io/v1/text-to-speech"


def repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def parse_radio_script(script_path: Path) -> list[dict[str, str]]:
    """Parse docs/RADIO_VOICE_SCRIPT.md into [{'folder', 'clip_id', 'text'}, ...]."""
    if not script_path.exists():
        raise FileNotFoundError(f"Radio script not found: {script_path}")

    items: list[dict[str, str]] = []
    seen: set[tuple[str, str]] = set()
    active_folders: list[str] = []

    for raw_line in script_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if line.startswith("### "):
            if "steward/" in line:
                active_folders = ["steward"]
            elif "engineer_m/" in line and "engineer_f/" in line:
                active_folders = ["engineer_m", "engineer_f"]
            elif "engineer_m/" in line:
                active_folders = ["engineer_m"]
            elif "engineer_f/" in line:
                active_folders = ["engineer_f"]
            else:
                active_folders = []
            continue

        if not active_folders:
            continue

        match = ROW_RE.match(line)
        if not match:
            continue

        clip_id = match.group(1).strip()
        text = match.group(2).strip()
        if not clip_id or not text:
            continue

        for folder in active_folders:
            key = (folder, clip_id)
            if key in seen:
                continue
            seen.add(key)
            items.append({"folder": folder, "clip_id": clip_id, "text": text})

    return items


def synthesize_clip(
    api_key: str,
    voice_id: str,
    model_id: str,
    text: str,
    out_path: Path,
) -> None:
    url = f"{API_BASE}/{voice_id}?output_format=mp3_44100_128"
    payload = {
        "text": text,
        "model_id": model_id,
        "voice_settings": {
            "stability": 0.55,
            "similarity_boost": 0.78,
            "style": 0.25,
            "use_speaker_boost": True,
        },
    }
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(
        url,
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
        raise RuntimeError(f"Empty or suspiciously small audio response ({len(audio_bytes)} bytes).")

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(audio_bytes)


def main() -> int:
    root = repo_root()
    parser = argparse.ArgumentParser(
        description="Generate F1 radio voice clips via ElevenLabs API from docs/RADIO_VOICE_SCRIPT.md."
    )
    parser.add_argument(
        "--script",
        type=Path,
        default=root / "docs" / "RADIO_VOICE_SCRIPT.md",
        help="Path to the markdown radio script table.",
    )
    parser.add_argument(
        "--raw-dir",
        type=Path,
        default=root / "tools" / "audio" / "raw",
        help="Directory to save raw downloaded .mp3 files.",
    )
    parser.add_argument(
        "--api-key",
        default=os.environ.get("ELEVENLABS_API_KEY", ""),
        help="ElevenLabs API key (defaults to ELEVENLABS_API_KEY env var).",
    )
    parser.add_argument(
        "--voice-steward",
        default=os.environ.get("ELEVEN_VOICE_STEWARD", ""),
        help="Voice ID for Steward Neuvillette (steward/).",
    )
    parser.add_argument(
        "--voice-male",
        default=os.environ.get("ELEVEN_VOICE_MALE", ""),
        help="Voice ID for male race engineer (engineer_m/).",
    )
    parser.add_argument(
        "--voice-female",
        default=os.environ.get("ELEVEN_VOICE_FEMALE", ""),
        help="Voice ID for female race engineer (engineer_f/).",
    )
    parser.add_argument(
        "--model",
        default="eleven_multilingual_v2",
        help="ElevenLabs model_id (default: eleven_multilingual_v2).",
    )
    parser.add_argument(
        "--only",
        default="",
        help="Comma-separated folders to process (e.g. steward,engineer_m).",
    )
    parser.add_argument(
        "--clip",
        default="",
        help="Comma-separated clip IDs to process (e.g. pit_ready,tire_cliff).",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Re-generate even if raw .mp3 already exists (uses extra credits).",
    )
    parser.add_argument(
        "--skip-filter",
        action="store_true",
        help="Skip running tools/audio/process_f1_radio.py after download.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print planned clips and character totals without calling the API.",
    )
    args = parser.parse_args()

    all_items = parse_radio_script(args.script)
    if not all_items:
        print(f"No clips parsed from {args.script}", file=sys.stderr)
        return 1

    only_folders = {s.strip() for s in args.only.split(",") if s.strip()}
    only_clips = {s.strip() for s in args.clip.split(",") if s.strip()}

    voice_map = {
        "steward": args.voice_steward.strip(),
        "engineer_m": args.voice_male.strip(),
        "engineer_f": args.voice_female.strip(),
    }

    selected: list[dict[str, str]] = []
    for item in all_items:
        folder = item["folder"]
        clip_id = item["clip_id"]
        if only_folders and folder not in only_folders:
            continue
        if only_clips and clip_id not in only_clips:
            continue
        if not voice_map.get(folder):
            continue
        selected.append(item)

    if not selected:
        print("Nothing to generate. Provide at least one voice ID (--voice-steward / --voice-male / --voice-female).", file=sys.stderr)
        return 1

    if not args.dry_run and not args.api_key.strip():
        print("Missing API key. Set ELEVENLABS_API_KEY env var or pass --api-key.", file=sys.stderr)
        return 1

    per_folder_count: dict[str, int] = {}
    per_folder_chars: dict[str, int] = {}
    total_chars = 0
    unique_clips: set[str] = set()
    to_generate: list[tuple[dict[str, str], Path]] = []
    skipped_existing = 0

    for item in selected:
        folder = item["folder"]
        clip_id = item["clip_id"]
        text = item["text"]
        out_path = args.raw_dir / folder / f"{clip_id}.mp3"
        unique_clips.add(clip_id)
        per_folder_count[folder] = per_folder_count.get(folder, 0) + 1
        per_folder_chars[folder] = per_folder_chars.get(folder, 0) + len(text)
        if out_path.exists() and not args.overwrite:
            skipped_existing += 1
            continue
        total_chars += len(text)
        to_generate.append((item, out_path))

    print(f"Parsed {len(unique_clips)} unique clip IDs ({len(selected)} voice files across selected folders).")
    for folder in ("steward", "engineer_m", "engineer_f"):
        if folder in per_folder_count:
            print(f"  - {folder}: {per_folder_count[folder]} clips, {per_folder_chars[folder]} chars")
    print(f"Pending generation: {len(to_generate)} files, {total_chars} chars (skipped existing: {skipped_existing})")

    if args.dry_run:
        for item, out_path in to_generate:
            print(f"[DRY-RUN] {item['folder']}/{item['clip_id']}.mp3 ({len(item['text'])} chars): {item['text']}")
        return 0

    generated = 0
    api_key = args.api_key.strip()
    for idx, (item, out_path) in enumerate(to_generate, start=1):
        folder = item["folder"]
        clip_id = item["clip_id"]
        voice_id = voice_map[folder]
        print(f"[{idx}/{len(to_generate)}] Generating {folder}/{clip_id}.mp3 ({len(item['text'])} chars)...", flush=True)
        try:
            synthesize_clip(api_key, voice_id, args.model, item["text"], out_path)
            generated += 1
        except RuntimeError as exc:
            print(f"[ERROR] Failed {folder}/{clip_id}: {exc}", file=sys.stderr)
            print("Stopping early to avoid wasting credits. Fix the error and re-run (existing files will be skipped).", file=sys.stderr)
            return 1
        if idx < len(to_generate):
            time.sleep(0.15)

    print(f"Downloaded {generated} new raw clip(s) into {args.raw_dir}")

    if not args.skip_filter:
        processor = root / "tools" / "audio" / "process_f1_radio.py"
        if processor.exists():
            cmd = [sys.executable, str(processor), "--input", str(args.raw_dir)]
            if args.overwrite:
                cmd.append("--overwrite")
            print(f"Running F1 radio filter: {' '.join(cmd)}")
            subprocess.run(cmd, check=True)
        else:
            print(f"[WARN] Filter script not found: {processor}", file=sys.stderr)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
