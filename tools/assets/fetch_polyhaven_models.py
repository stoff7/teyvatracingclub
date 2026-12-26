"""Download hybrid CC0 Poly Haven nature pack:
  - 5 full 3D glTF models (1k tier, ~11.6 MB raw): shrub_sorrel_01, boulder_01, fern_02, dandelion_01, wine_barrel_01
  - 4 tree photogrammetry texture sets (1k jpg/png -> 512px RGBA alpha-card textures):
      pine_tree_01, fir_tree_01, island_tree_01, tree_small_02

Records full metadata (names, authors, CC0 URLs) into tools/assets/cc0_manifest.json.
"""

from __future__ import annotations

import json
import time
import urllib.request
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_MODELS_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "polyhaven_models"
RAW_TREE_TEX_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "polyhaven_tree_tex"
MANIFEST_PATH = REPO_ROOT / "tools" / "assets" / "cc0_manifest.json"
USER_AGENT = "TeyvatRacingClub/1.0 (https://github.com/stoff7/teyvatracingclub)"

FULL_MODELS = [
    "shrub_sorrel_01",
    "boulder_01",
    "fern_02",
    "dandelion_01",
    "wine_barrel_01",
]

# slug -> mapping of standardized filename -> Poly Haven API key
TREE_TEX_SPECS: dict[str, dict[str, str]] = {
    "pine_tree_01": {
        "bark_diff": "bark_diff",
        "bark_nor_gl": "bark_nor_gl",
        "twig_diff": "twig_diff",
        "twig_alpha": "twig_alpha",
        "twig_nor_gl": "twig_nor_gl",
    },
    "fir_tree_01": {
        "bark_diff": "bark_diff",
        "bark_nor_gl": "bark_nor_gl",
        "twig_diff": "twig_diff",
        "twig_alpha": "twig_alpha",
        "twig_nor_gl": "twig_nor_gl",
    },
    "island_tree_01": {
        "bark_diff": "Diffuse",
        "bark_nor_gl": "nor_gl",
        "twig_diff": "leaves_diff",
        "twig_alpha": "leaves_alpha",
        "twig_nor_gl": "leaves_nor_gl",
    },
    "tree_small_02": {
        "bark_diff": "Diffuse",
        "bark_nor_gl": "nor_gl",
        "twig_diff": "leaves_diff",
        "twig_alpha": "leaves_alpha",
        "twig_nor_gl": "leaves_nor_gl",
    },
}


def fetch_bytes(url: str, retries: int = 3, timeout: int = 45) -> bytes:
    last_err: Exception | None = None
    for attempt in range(1, retries + 1):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except Exception as exc:
            last_err = exc
            print(f"    retry {attempt}/{retries} for {url}: {exc}")
            time.sleep(1.5 * attempt)
    raise RuntimeError(f"Failed to download {url}: {last_err}")


def fetch_json(url: str) -> dict:
    return json.loads(fetch_bytes(url, retries=3, timeout=25).decode("utf-8"))


def download_if_missing(url: str, dest: Path) -> int:
    if dest.exists() and dest.stat().st_size > 0:
        return dest.stat().st_size
    dest.parent.mkdir(parents=True, exist_ok=True)
    data = fetch_bytes(url)
    dest.write_bytes(data)
    return len(data)


def pick_image_url(files_data: dict, api_key: str) -> tuple[str, str]:
    block = files_data.get(api_key, {})
    tier = "1k" if "1k" in block else (next(iter(block.keys()), ""))
    if not tier:
        raise RuntimeError(f"Missing tier for {api_key}")
    fmt_map = block[tier]
    for fmt in ("jpg", "png"):
        if fmt in fmt_map:
            return fmt_map[fmt]["url"], fmt
    first_fmt = next(iter(fmt_map.keys()))
    return fmt_map[first_fmt]["url"], first_fmt


def build_tree_512_textures(tree_dir: Path, slug: str) -> None:
    bark_diff_src = next(tree_dir.glob("bark_diff.*"))
    bark_nor_src = next(tree_dir.glob("bark_nor_gl.*"))
    twig_diff_src = next(tree_dir.glob("twig_diff.*"))
    twig_alpha_src = next(tree_dir.glob("twig_alpha.*"))
    twig_nor_src = next(tree_dir.glob("twig_nor_gl.*"))

    # Resize bark diff & normal to 512x512 JPG
    for src, dst_name in [(bark_diff_src, "bark_512.jpg"), (bark_nor_src, "bark_nor_512.jpg"), (twig_nor_src, "foliage_nor_512.jpg")]:
        dst = tree_dir / dst_name
        with Image.open(src) as im:
            im = im.convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
            im.save(dst, "JPEG", quality=86, optimize=True)

    # Merge twig/leaf diffuse RGB + alpha L channel into crisp 512x512 RGBA PNG
    with Image.open(twig_diff_src) as rgb_im, Image.open(twig_alpha_src) as a_im:
        rgb = rgb_im.convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
        alpha = a_im.convert("L").resize((512, 512), Image.Resampling.LANCZOS)
        # Check corners to verify background polarity (should be dark/0; invert if corners are white!)
        w, h = alpha.size
        corners = [alpha.getpixel((2, 2)), alpha.getpixel((w - 3, 2)), alpha.getpixel((2, h - 3)), alpha.getpixel((w - 3, h - 3))]
        avg_corner = sum(corners) / 4.0
        mean_all = sum(alpha.getdata()) / float(w * h)
        if avg_corner > 200.0 and mean_all > 140.0:
            # Inverted alpha mask (black leaf on white background) -> flip
            alpha = alpha.point(lambda p: 255 - p)
            print(f"    [{slug}] inverted alpha mask polarity (corners={avg_corner:.0f})")
        rgba = Image.merge("RGBA", (*rgb.split(), alpha))
        rgba.save(tree_dir / "foliage_rgba.png", "PNG", optimize=True)

        # Print coverage diagnostic
        opaque_px = sum(1 for p in alpha.getdata() if p >= 110)
        cov = (opaque_px / float(w * h)) * 100.0
        print(f"    [{slug}] foliage_rgba.png coverage={cov:.1f}% (avg_corner={avg_corner:.0f})")


def main() -> None:
    RAW_MODELS_DIR.mkdir(parents=True, exist_ok=True)
    RAW_TREE_TEX_DIR.mkdir(parents=True, exist_ok=True)

    print("Fetching Poly Haven model catalog metadata...")
    catalog = fetch_json("https://api.polyhaven.com/assets?type=models")

    manifest: dict = {}
    if MANIFEST_PATH.exists():
        try:
            manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
        except Exception:
            manifest = {}
    models_meta: dict = manifest.get("models_3d", {})

    # 1. Download 5 full 3D glTF models (~11.6 MB total)
    for slug in FULL_MODELS:
        print(f"[MODEL {slug}] querying files...")
        files = fetch_json(f"https://api.polyhaven.com/files/{slug}")
        entry = files["gltf"]["1k"]["gltf"]
        out_dir = RAW_MODELS_DIR / slug
        total_bytes = download_if_missing(entry["url"], out_dir / f"{slug}.gltf")
        includes: dict = entry.get("include", {})
        for rel_path, inc_info in includes.items():
            total_bytes += download_if_missing(inc_info["url"], out_dir / rel_path)
        cat_info = catalog.get(slug, {})
        authors = list((cat_info.get("authors") or {}).keys())
        models_meta[slug] = {
            "name": cat_info.get("name", slug),
            "authors": authors,
            "license": "CC0 1.0 (Poly Haven)",
            "url": f"https://polyhaven.com/a/{slug}",
            "mode": "full_gltf_1k",
            "raw_bytes": total_bytes,
        }
        print(f"  OK {slug}: {len(includes)+1} files, {total_bytes / 1024 / 1024:.2f} MB | {authors}")

    # 2. Download 4 tree photogrammetry texture sets -> 512px bark + RGBA foliage alpha cards
    for slug, mapping in TREE_TEX_SPECS.items():
        print(f"[TREE TEX {slug}] querying files...")
        files = fetch_json(f"https://api.polyhaven.com/files/{slug}")
        tdir = RAW_TREE_TEX_DIR / slug
        tdir.mkdir(parents=True, exist_ok=True)
        total_bytes = 0
        for std_name, api_key in mapping.items():
            url, fmt = pick_image_url(files, api_key)
            total_bytes += download_if_missing(url, tdir / f"{std_name}.{fmt}")
        build_tree_512_textures(tdir, slug)
        cat_info = catalog.get(slug, {})
        authors = list((cat_info.get("authors") or {}).keys())
        models_meta[slug] = {
            "name": f"{cat_info.get('name', slug)} (photogrammetry bark & foliage textures)",
            "authors": authors,
            "license": "CC0 1.0 (Poly Haven)",
            "url": f"https://polyhaven.com/a/{slug}",
            "mode": "alpha_card_tree_from_cc0_tex",
            "raw_bytes": total_bytes,
        }
        print(f"  OK {slug}: {total_bytes / 1024 / 1024:.2f} MB raw | {authors}")

    manifest["models_3d"] = models_meta
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Updated manifest: {MANIFEST_PATH}")


if __name__ == "__main__":
    main()
