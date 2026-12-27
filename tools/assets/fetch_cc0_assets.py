#!/usr/bin/env python3
"""Fetch CC0 3D PBR textures and HDRI skies from the Poly Haven Public API.

Downloads optimized PBR sets (albedo/normal/roughness, default 1024x1024 JPG)
into game/assets/3d/textures/<slot>/ and 1K .hdr skies into game/assets/3d/hdri/,
and writes a manifest to tools/assets/cc0_manifest.json for CREDITS.md.

Usage:
  python3 tools/assets/fetch_cc0_assets.py [--size 1024] [--only rock_generic,dirt_dry] [--force] [--skip-hdri]
"""

from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.request
from io import BytesIO
from pathlib import Path
from typing import Any

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
TEX_ROOT = REPO_ROOT / "game" / "assets" / "3d" / "textures"
HDRI_ROOT = REPO_ROOT / "game" / "assets" / "3d" / "hdri"
MANIFEST_PATH = REPO_ROOT / "tools" / "assets" / "cc0_manifest.json"
USER_AGENT = "TeyvatRacingClub/1.1 (https://github.com/stoff7/teyvatracingclub)"


def api_get_json(url: str, retries: int = 3) -> Any:
    last_exc: Exception | None = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as exc:
            last_exc = exc
            time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"GET JSON failed for {url}: {last_exc}")


def download_bytes(url: str, retries: int = 3) -> bytes:
    last_exc: Exception | None = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=60) as resp:
                return resp.read()
        except Exception as exc:
            last_exc = exc
            time.sleep(2.0 * (attempt + 1))
    raise RuntimeError(f"Download failed for {url}: {last_exc}")


def pick_asset(catalog: dict[str, Any], preferred: list[str], folder: str) -> str:
    for slug in preferred:
        if slug in catalog:
            return slug
    raise RuntimeError(f"None of the preferred Poly Haven slugs exist for '{folder}': {preferred}")


def pick_tex_map(files_json: dict[str, Any], slot_names: list[str]) -> str | None:
    for name in slot_names:
        node = files_json.get(name)
        if not isinstance(node, dict):
            continue
        res = node.get("1k") or node.get("2k")
        if not isinstance(res, dict):
            continue
        entry = res.get("jpg") or res.get("png")
        if isinstance(entry, dict) and entry.get("url"):
            return str(entry["url"])
    return None


def save_resized_jpg(raw: bytes, out_path: Path, size: int = 1024, quality: int = 86) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.open(BytesIO(raw))
    if img.mode not in ("RGB", "L"):
        img = img.convert("RGB")
    elif img.mode == "L":
        img = img.convert("RGB")
    if img.size != (size, size):
        img = img.resize((size, size), Image.Resampling.LANCZOS)
    img.save(out_path, format="JPEG", quality=quality, optimize=True)


def fetch_textures(
    manifest: dict[str, Any],
    size: int = 1024,
    only: set[str] | None = None,
    force: bool = False,
    existing_textures: dict[str, dict[str, Any]] | None = None,
) -> None:
    print(f"Fetching Poly Haven texture catalog (target size={size}px)...")
    catalog = api_get_json("https://api.polyhaven.com/assets?type=textures")

    targets: list[tuple[str, list[str]]] = [
        ("asphalt", ["asphalt_02", "asphalt_04", "asphalt_track", "clean_asphalt"]),
        ("runoff", ["gravel_road", "gravel_ground_01", "fine_gravel"]),
        ("ground_mondstadt", ["aerial_grass_rock", "grass_medium_01", "forrest_ground_01", "sparse_grass"]),
        ("ground_liyue", ["brown_mud_leaves_01", "rocky_terrain_02", "dry_ground_01"]),
        ("ground_inazuma", ["forest_ground_04", "mossy_ground_01", "dark_rock_01"]),
        ("ground_sumeru_forest", ["forest_leaves_02", "leaves_forest_ground", "forest_ground_04"]),
        ("ground_sumeru_desert", ["sand_01", "desert_sand_01", "beach_sand"]),
        ("ground_fontaine", ["cobblestone_floor_04", "cobblestone_pavement", "square_floor"]),
        ("ground_natlan", ["red_sand", "red_laterite_soil_stones", "rock_face_03"]),
        ("ground_nodkrai", ["rock_ground_02", "coastal_cliff_02", "snow_02"]),
        ("ground_snezhnaya", ["snow_02", "snow_03", "snow_01"]),
        # Tier A shared terrain splat layers
        ("rock_generic", ["rock_face_03", "rocky_terrain_02"]),
        ("dirt_dry", ["dry_ground_01", "brown_mud_02", "brown_mud_01"]),
        ("forest_floor", ["forest_ground_04", "forest_leaves_02"]),
        ("meadow_grass", ["grass_medium_01", "aerial_grass_rock"]),
        ("snow_rock", ["snow_02", "rock_ground_02"]),
    ]

    for folder, preferred in targets:
        if only and folder not in only:
            if existing_textures and folder in existing_textures:
                manifest["textures"].append(existing_textures[folder])
            continue
        slug = pick_asset(catalog, preferred, folder)
        files_json = api_get_json(f"https://api.polyhaven.com/files/{slug}")
        info = catalog.get(slug, {})
        authors = list((info.get("authors") or {}).keys()) if isinstance(info.get("authors"), dict) else []

        albedo_url = pick_tex_map(files_json, ["Diffuse", "Color", "albedo"])
        normal_url = pick_tex_map(files_json, ["nor_gl", "Normal", "nor_dx"])
        rough_url = pick_tex_map(files_json, ["Rough", "roughness"])

        out_dir = TEX_ROOT / folder
        saved_slots = []
        for slot_name, url in [("albedo", albedo_url), ("normal", normal_url), ("roughness", rough_url)]:
            if not url:
                continue
            target_file = out_dir / f"{slot_name}.jpg"
            if not force and target_file.exists() and target_file.stat().st_size > 1024:
                try:
                    with Image.open(target_file) as existing_im:
                        if existing_im.size[0] >= size:
                            saved_slots.append(slot_name)
                            continue
                except Exception:
                    pass
            try:
                raw = download_bytes(url)
                save_resized_jpg(raw, target_file, size=size, quality=86)
                saved_slots.append(slot_name)
            except Exception as exc:
                print(f"    [WARN] {folder}/{slot_name}: {exc}")

        print(f"  [OK] {folder} <- polyhaven/{slug} ({', '.join(saved_slots)}, {size}px)")
        manifest["textures"].append({
            "folder": folder,
            "slug": slug,
            "source": f"https://polyhaven.com/a/{slug}",
            "authors": authors,
            "license": "CC0",
            "slots": saved_slots,
            "size": size,
        })


def fetch_hdris(manifest: dict[str, Any]) -> None:
    print("Fetching Poly Haven HDRI catalog...")
    catalog = api_get_json("https://api.polyhaven.com/assets?type=hdris")

    targets: list[tuple[str, list[str], list[str]]] = [
        ("day", ["kloppenheim_06_puresky", "kloofendal_48d_partly_cloudy_puresky", "meadow_2"], ["partly_cloudy", "puresky"]),
        ("sunset", ["kloofendal_48d_partly_cloudy_puresky", "kiara_1_dawn", "venice_sunset", "belfast_sunset_puresky"], ["sunset"]),
        ("overcast", ["overcast_soil_puresky", "table_mountain_2_puresky", "kloofendal_overcast_puresky"], ["overcast"]),
        ("dusk", ["evening_road_01_puresky", "dikhololo_night", "kloppenheim_07_puresky"], ["dusk", "evening"]),
        ("dawn", ["kiara_1_dawn", "dawn_on_the_farm", "snowy_field"], ["dawn", "morning"]),
        ("night", ["moonless_golf", "qwantani_moon_noon_puresky", "satara_night", "rogland_clear_night"], ["night"]),
    ]

    HDRI_ROOT.mkdir(parents=True, exist_ok=True)
    for stem, preferred, _keywords in targets:
        try:
            slug = pick_asset(catalog, preferred, f"hdri/{stem}")
        except RuntimeError as exc:
            print(f"  [SKIP] {exc}")
            continue
        files_json = api_get_json(f"https://api.polyhaven.com/files/{slug}")
        hdr_node = files_json.get("hdri", {})
        res_1k = hdr_node.get("1k", {})
        hdr_entry = res_1k.get("hdr")
        if not isinstance(hdr_entry, dict) or not hdr_entry.get("url"):
            print(f"  [SKIP] hdri/{stem}: no 1k .hdr URL for {slug}")
            continue
        out_path = HDRI_ROOT / f"{stem}.hdr"
        if out_path.exists() and out_path.stat().st_size > 10000:
            size_b = out_path.stat().st_size
            print(f"  [CACHED] hdri/{stem}.hdr ({size_b // 1024} KB)")
            raw_len = size_b
        else:
            try:
                raw = download_bytes(str(hdr_entry["url"]))
                out_path.write_bytes(raw)
                raw_len = len(raw)
            except Exception as exc:
                print(f"  [WARN] hdri/{stem}.hdr failed: {exc}")
                continue
        info = catalog.get(slug, {})
        authors = list((info.get("authors") or {}).keys()) if isinstance(info.get("authors"), dict) else []
        print(f"  [OK] hdri/{stem}.hdr <- polyhaven/{slug} ({raw_len // 1024} KB)")
        manifest["hdris"].append({
            "file": f"{stem}.hdr",
            "slug": slug,
            "source": f"https://polyhaven.com/a/{slug}",
            "authors": authors,
            "license": "CC0",
            "bytes": raw_len,
        })


def main() -> None:
    parser = argparse.ArgumentParser(description="Fetch CC0 PBR textures & HDRIs from Poly Haven")
    parser.add_argument("--size", type=int, default=1024, help="Target square JPG resolution (default: 1024)")
    parser.add_argument("--only", type=str, default="", help="Comma-separated texture folder names to fetch")
    parser.add_argument("--force", action="store_true", help="Re-download even if existing file meets --size")
    parser.add_argument("--skip-hdri", action="store_true", help="Preserve existing HDRI entries in manifest")
    args = parser.parse_args()

    only = {s.strip() for s in args.only.split(",") if s.strip()} if args.only else None
    old_manifest: dict[str, Any] = {}
    if MANIFEST_PATH.exists():
        try:
            old_manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        except Exception:
            old_manifest = {}
    existing_textures = {
        str(entry["folder"]): entry
        for entry in old_manifest.get("textures", [])
        if isinstance(entry, dict) and entry.get("folder")
    }

    manifest: dict[str, Any] = {"textures": [], "hdris": []}
    fetch_textures(manifest, size=args.size, only=only, force=args.force, existing_textures=existing_textures)
    if args.skip_hdri:
        manifest["hdris"] = old_manifest.get("hdris", [])
        print(f"Skipping HDRIs (preserved {len(manifest['hdris'])} manifest entries).")
    else:
        fetch_hdris(manifest)
    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Wrote manifest: {MANIFEST_PATH}")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
