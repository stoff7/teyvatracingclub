#!/usr/bin/env python3
"""Fetch CC0 3D PBR textures and HDRI skies from the Poly Haven Public API.

Downloads optimized 512x512 JPG PBR sets (albedo/normal/roughness) into
game/assets/3d/textures/<slot>/ and 1K .hdr skies into game/assets/3d/hdri/,
and writes a manifest to tools/assets/cc0_manifest.json for CREDITS.md.

Usage:
  python3 tools/assets/fetch_cc0_assets.py
"""

from __future__ import annotations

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


def pick_asset(catalog: dict[str, Any], preferred: list[str], keywords: list[str]) -> str | None:
    for slug in preferred:
        if slug in catalog:
            return slug
    # Fallback keyword match on slug or name
    for kw in keywords:
        for slug, info in catalog.items():
            hay = (slug + " " + str(info.get("name", "")) + " " + " ".join(info.get("tags", []))).lower()
            if kw in hay:
                return slug
    return None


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


def save_resized_jpg(raw: bytes, out_path: Path, size: int = 512, quality: int = 84) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.open(BytesIO(raw))
    if img.mode not in ("RGB", "L"):
        img = img.convert("RGB")
    elif img.mode == "L":
        img = img.convert("RGB")
    if img.size != (size, size):
        img = img.resize((size, size), Image.Resampling.LANCZOS)
    img.save(out_path, format="JPEG", quality=quality, optimize=True)


def fetch_textures(manifest: dict[str, Any]) -> None:
    print("Fetching Poly Haven texture catalog...")
    catalog = api_get_json("https://api.polyhaven.com/assets?type=textures")

    targets: list[tuple[str, list[str], list[str]]] = [
        ("asphalt", ["asphalt_02", "asphalt_04", "asphalt_track", "clean_asphalt"], ["asphalt", "tarmac"]),
        ("runoff", ["gravel_road", "gravel_ground_01", "fine_gravel"], ["gravel", "pebble"]),
        ("ground_mondstadt", ["aerial_grass_rock", "grass_medium_01", "forrest_ground_01", "sparse_grass"], ["grass", "meadow"]),
        ("ground_liyue", ["brown_mud_leaves_01", "rocky_terrain_02", "dry_ground_01"], ["mud_leaves", "ochre", "earth"]),
        ("ground_inazuma", ["mossy_ground_01", "forest_ground_04", "dark_rock_01"], ["moss", "slate"]),
        ("ground_sumeru_forest", ["forest_leaves_02", "leaves_forest_ground", "forest_ground_04"], ["forest_leaves", "jungle"]),
        ("ground_sumeru_desert", ["sand_01", "desert_sand_01", "beach_sand"], ["sand", "dune"]),
        ("ground_fontaine", ["cobblestone_floor_04", "cobblestone_pavement", "square_floor"], ["cobblestone", "pavement"]),
        ("ground_natlan", ["red_sand", "red_laterite_soil_stones", "rock_face_03"], ["red_sand", "laterite", "terracotta"]),
        ("ground_nodkrai", ["rock_ground_02", "coastal_cliff_02", "snow_02"], ["coastal", "slate"]),
        ("ground_snezhnaya", ["snow_02", "snow_03", "snow_01"], ["snow"]),
    ]

    for folder, preferred, keywords in targets:
        slug = pick_asset(catalog, preferred, keywords)
        if not slug:
            print(f"  [SKIP] {folder}: no matching Poly Haven texture")
            continue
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
            if target_file.exists() and target_file.stat().st_size > 1024:
                saved_slots.append(slot_name)
                continue
            try:
                raw = download_bytes(url)
                save_resized_jpg(raw, target_file, size=512, quality=84)
                saved_slots.append(slot_name)
            except Exception as exc:
                print(f"    [WARN] {folder}/{slot_name}: {exc}")

        print(f"  [OK] {folder} <- polyhaven/{slug} ({', '.join(saved_slots)})")
        manifest["textures"].append({
            "folder": folder,
            "slug": slug,
            "source": f"https://polyhaven.com/a/{slug}",
            "authors": authors,
            "license": "CC0",
            "slots": saved_slots,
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
    for stem, preferred, keywords in targets:
        slug = pick_asset(catalog, preferred, keywords)
        if not slug:
            print(f"  [SKIP] hdri/{stem}: no matching Poly Haven HDRI")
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
    manifest: dict[str, Any] = {"textures": [], "hdris": []}
    fetch_textures(manifest)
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
