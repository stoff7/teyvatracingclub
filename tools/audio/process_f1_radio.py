#!/usr/bin/env python3
"""Batch F1 team-radio audio processor for Teyvat Racing Club.

Scans an input folder (default: tools/audio/raw/) for .mp3/.wav/.ogg/.m4a/.flac,
applies an authentic F1 pit-wall radio filter chain via ffmpeg with two-pass
EBU R128 loudness normalization so every speaker/clip sits at a uniform volume,
and writes mono 44.1 kHz .ogg (or .wav) clips to game/assets/audio/radio/.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SUPPORTED_EXTS = {".mp3", ".wav", ".ogg", ".m4a", ".flac"}
TARGET_I = -13.0
TARGET_TP = -1.0
TARGET_LRA = 5.0
LOUDNORM_JSON_RE = re.compile(r"\{[^{}]*\"input_i\"[^{}]*\}", re.DOTALL)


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


def _build_stage1_filter(noise_db: float, use_static: bool) -> str:
    voice_chain = (
        "aformat=sample_rates=44100:channel_layouts=mono,"
        "highpass=f=240,"
        "lowpass=f=3400,"
        "loudnorm=I=-14:TP=-1.5:LRA=6,"
        "acompressor=threshold=-18dB:ratio=5:attack=5:release=60:makeup=4"
    )
    if use_static:
        return (
            f"[0:a]{voice_chain}[v];"
            f"anoisesrc=color=pink:amplitude=0.5:sample_rate=44100,"
            f"highpass=f=500,lowpass=f=3400,volume={noise_db:.1f}dB[n];"
            f"[v][n]amix=inputs=2:duration=first:dropout_transition=0:normalize=0:weights=1 1"
        )
    return f"[0:a]{voice_chain}"


def _measure_loudnorm(ffmpeg: str, src: Path) -> dict[str, str] | None:
    cmd = [
        ffmpeg,
        "-hide_banner",
        "-i",
        str(src),
        "-af",
        f"loudnorm=I={TARGET_I}:TP={TARGET_TP}:LRA={TARGET_LRA}:print_format=json",
        "-f",
        "null",
        "-",
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    match = LOUDNORM_JSON_RE.search(res.stderr)
    if not match:
        return None
    try:
        return json.loads(match.group(0))
    except json.JSONDecodeError:
        return None


def process_clip(
    ffmpeg: str,
    src: Path,
    dst: Path,
    out_format: str,
    noise_db: float,
    use_static: bool,
) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        stage1_wav = Path(tmp) / "stage1.wav"
        cmd1 = [
            ffmpeg,
            "-y",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            str(src),
            "-filter_complex",
            _build_stage1_filter(noise_db, use_static),
            "-ac",
            "1",
            "-ar",
            "44100",
            "-c:a",
            "pcm_s16le",
            str(stage1_wav),
        ]
        subprocess.run(cmd1, check=True)

        stats = _measure_loudnorm(ffmpeg, stage1_wav)
        if stats and stats.get("input_i") not in ("-inf", "inf", None):
            af = (
                f"loudnorm=I={TARGET_I}:TP={TARGET_TP}:LRA={TARGET_LRA}"
                f":measured_I={stats['input_i']}"
                f":measured_LRA={stats['input_lra']}"
                f":measured_TP={stats['input_tp']}"
                f":measured_thresh={stats['input_thresh']}"
                f":offset={stats['target_offset']}"
                f":linear=true,"
                f"alimiter=limit=0.95"
            )
        else:
            af = f"loudnorm=I={TARGET_I}:TP={TARGET_TP}:LRA={TARGET_LRA},alimiter=limit=0.95"

        cmd2 = [
            ffmpeg,
            "-y",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            str(stage1_wav),
            "-af",
            af,
            "-ac",
            "1",
            "-ar",
            "44100",
        ]
        if out_format == "wav":
            cmd2.extend(["-c:a", "pcm_s16le"])
        else:
            cmd2.extend(["-c:a", "libvorbis", "-q:a", "4"])
        cmd2.append(str(dst))
        subprocess.run(cmd2, check=True)


def run_self_test(ffmpeg: str, out_path: Path, out_format: str, noise_db: float, use_static: bool) -> int:
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp) / "tone.wav"
        gen = [
            ffmpeg,
            "-y",
            "-hide_banner",
            "-loglevel",
            "error",
            "-f",
            "lavfi",
            "-i",
            "sine=frequency=440:duration=1.0",
            "-ar",
            "44100",
            "-ac",
            "1",
            str(src),
        ]
        subprocess.run(gen, check=True)
        process_clip(ffmpeg, src, out_path, out_format, noise_db, use_static)
        if not out_path.exists() or out_path.stat().st_size < 100:
            print(f"[FAIL] Output file missing or too small: {out_path}", file=sys.stderr)
            return 1
        print(f"[OK] Self-test produced {out_path} ({out_path.stat().st_size} bytes)")
    return 0


def main() -> int:
    root = repo_root()
    parser = argparse.ArgumentParser(description="Apply F1 team-radio filter with uniform loudness via ffmpeg.")
    parser.add_argument("--input", type=Path, default=root / "tools" / "audio" / "raw", help="Input raw audio directory.")
    parser.add_argument("--output", type=Path, default=root / "game" / "assets" / "audio" / "radio", help="Output Godot radio directory.")
    parser.add_argument("--format", choices=("ogg", "wav"), default="ogg", help="Output audio format.")
    parser.add_argument("--noise-db", type=float, default=-32.0, help="Radio static noise bed level in dB.")
    parser.add_argument("--no-static", action="store_true", help="Disable background radio static bed.")
    parser.add_argument("--overwrite", action="store_true", help="Overwrite existing output files.")
    parser.add_argument("--dry-run", action="store_true", help="Print planned files without running ffmpeg.")
    parser.add_argument("--self-test", type=Path, default=None, help="Generate a 1s synthetic tone and run the filter chain.")
    args = parser.parse_args()

    ffmpeg = find_ffmpeg()
    if args.self_test is not None:
        return run_self_test(ffmpeg, args.self_test, args.format, args.noise_db, not args.no_static)

    in_dir: Path = args.input
    out_dir: Path = args.output
    if not in_dir.exists():
        print(f"Input directory does not exist: {in_dir}")
        return 0

    files = sorted(
        p for p in in_dir.rglob("*")
        if p.is_file()
        and p.suffix.lower() in SUPPORTED_EXTS
        and "sfx" not in p.relative_to(in_dir).parts
        and "sfx_backup" not in p.relative_to(in_dir).parts
    )
    if not files:
        print(f"No radio audio files found in {in_dir}")
        return 0

    processed = 0
    skipped = 0
    for src in files:
        rel = src.relative_to(in_dir).with_suffix(f".{args.format}")
        dst = out_dir / rel
        if dst.exists() and not args.overwrite:
            skipped += 1
            continue
        if args.dry_run:
            print(f"[DRY-RUN] {src} -> {dst}")
            processed += 1
            continue
        process_clip(ffmpeg, src, dst, args.format, args.noise_db, not args.no_static)
        print(f"[OK] {rel}")
        processed += 1

    print(f"Done: {processed} processed, {skipped} skipped -> {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
