#!/usr/bin/env python3
"""Fetch CC0 architectural PBR textures from Poly Haven for the full 3D Mondstadt world.

Caches 512x512 JPG maps in tools/blender/raw/mondstadt_tex/<slot>/ (gitignored),
which get embedded into game/assets/3d/worlds/mondstadt_*.glb during Blender export.
"""

from __future__ import annotations

import json
import shutil
import sys
import time
import urllib.request
from io import BytesIO
from pathlib import Path
from typing import Any

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
OUT_ROOT = REPO_ROOT / "tools" / "blender" / "raw" / "mondstadt_tex"
EXISTING_GRASS = REPO_ROOT / "game" / "assets" / "3d" / "textures" / "ground_mondstadt"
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


def save_resized_jpg(raw: bytes, out_path: Path, size: int = 512, quality: int = 82) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.open(BytesIO(raw))
    if img.mode != "RGB":
        img = img.convert("RGB")
    if img.size != (size, size):
        img = img.resize((size, size), Image.Resampling.LANCZOS)
    img.save(out_path, format="JPEG", quality=quality, optimize=True)


def main() -> None:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)

    # Reuse already downloaded Mondstadt meadow grass PBR set
    grass_dir = OUT_ROOT / "meadow_grass"
    if EXISTING_GRASS.exists():
        grass_dir.mkdir(parents=True, exist_ok=True)
        for slot in ("albedo.jpg", "normal.jpg", "roughness.jpg"):
            src = EXISTING_GRASS / slot
            if src.exists():
                shutil.copy2(src, grass_dir / slot)
        print("  [OK] meadow_grass <- reused game/assets/3d/textures/ground_mondstadt")

    print("Fetching Poly Haven texture catalog for Mondstadt architecture...")
    catalog = api_get_json("https://api.polyhaven.com/assets?type=textures")

    targets = [
        ("stone_wall", ["castle_wall_slates", "medieval_blocks_05", "stone_wall", "rough_block_wall"], ["stone_wall", "medieval"]),
        ("roof_tiles", ["clay_roof_tiles_02", "roof_07", "roof_tiles_14", "ceramic_roof_01"], ["roof_tiles", "terracotta"]),
        ("wood_planks", ["wood_planks", "old_planks_02", "plank_flooring"], ["wood_planks", "timber"]),
        ("plaster", ["plastered_wall", "beige_wall_001", "painted_plaster_wall"], ["plaster", "stucco"]),
        ("cliff_rock", ["rock_face_03", "cliff_side", "rock_wall_10"], ["cliff", "rock_face"]),
        ("fabric_sail", ["fabric_pattern_07", "rough_linen", "canvas_fabric", "hessian_230"], ["linen", "canvas", "fabric"]),
        ("concrete_pit", ["concrete_wall_008", "concrete_layers", "clean_concrete"], ["concrete"]),
    ]

    manifest: dict[str, Any] = {"textures": [], "hdris": []}
    if MANIFEST_PATH.exists():
        try:
            manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        except Exception:
            pass
    existing_folders = {str(t.get("folder", "")) for t in manifest.get("textures", [])}

    for folder, preferred, keywords in targets:
        slug = pick_asset(catalog, preferred, keywords)
        if not slug:
            print(f"  [SKIP] {folder}: no match")
            continue
        files_json = api_get_json(f"https://api.polyhaven.com/files/{slug}")
        info = catalog.get(slug, {})
        authors = list((info.get("authors") or {}).keys()) if isinstance(info.get("authors"), dict) else []

        albedo_url = pick_tex_map(files_json, ["Diffuse", "Color", "albedo"])
        normal_url = pick_tex_map(files_json, ["nor_gl", "Normal", "nor_dx"])
        rough_url = pick_tex_map(files_json, ["Rough", "roughness"])

        out_dir = OUT_ROOT / folder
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
                save_resized_jpg(raw, target_file, size=512, quality=82)
                saved_slots.append(slot_name)
            except Exception as exc:
                print(f"    [WARN] {folder}/{slot_name}: {exc}")

        print(f"  [OK] {folder} <- polyhaven/{slug} ({', '.join(saved_slots)})")
        key = f"world_mondstadt_{folder}"
        if key not in existing_folders:
            manifest.setdefault("textures", []).append({
                "folder": key,
                "slug": slug,
                "source": f"https://polyhaven.com/a/{slug}",
                "authors": authors,
                "license": "CC0",
                "slots": saved_slots,
            })
            existing_folders.add(key)

    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Updated manifest: {MANIFEST_PATH}")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
