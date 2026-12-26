"""Generate derived biome-tinted 512x512 RGBA foliage cards from Poly Haven CC0 maps using system Pillow."""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageOps

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_TREE_TEX_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "polyhaven_tree_tex"
DERIVED_TEX_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "biome_tree_tex"


def tint_rgba_card(src_png: Path, dst_png: Path, mode: str) -> None:
    dst_png.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(src_png) as im:
        rgba = im.convert("RGBA")
        r, g, b, a = rgba.split()
        rgb = Image.merge("RGB", (r, g, b))
        if mode == "sakura":
            gray = ImageOps.grayscale(rgb)
            rgb = ImageOps.colorize(gray, black="#BE4B7B", mid="#F9A8D4", white="#FFF1F7")
        elif mode == "autumn":
            gray = ImageOps.grayscale(rgb)
            rgb = ImageOps.colorize(gray, black="#9A3412", mid="#F59E0B", white="#FDE047")
        elif mode == "emerald":
            rgb = ImageEnhance.Color(rgb).enhance(1.25)
            rgb = ImageEnhance.Brightness(rgb).enhance(1.06)
            rr, gg, bb = rgb.split()
            gg = gg.point(lambda v: min(255, int(v * 1.12)))
            rgb = Image.merge("RGB", (rr, gg, bb))
        elif mode == "snow_pine":
            gray = ImageOps.grayscale(rgb)
            dark_pine = ImageOps.colorize(gray, black="#0F2E28", mid="#2D6A5E", white="#CFE8F3")
            out_rgb = Image.new("RGB", rgb.size)
            dp_px = dark_pine.load()
            g_px = gray.load()
            o_px = out_rgb.load()
            w, h = rgb.size
            for y in range(h):
                y_fac = max(0.0, 1.0 - (y / float(h)) * 1.15)
                for x in range(w):
                    pr, pg, pb = dp_px[x, y]
                    snow_t = min(0.82, max(0.0, (g_px[x, y] - 75.0) / 145.0) * 0.72 + y_fac * 0.35)
                    o_px[x, y] = (
                        int(pr * (1 - snow_t) + 236 * snow_t),
                        int(pg * (1 - snow_t) + 244 * snow_t),
                        int(pb * (1 - snow_t) + 252 * snow_t),
                    )
            rgb = out_rgb
        Image.merge("RGBA", (*rgb.split(), a)).save(dst_png, "PNG", optimize=True)
    print(f"  [TEX] {dst_png.name}")


def make_palm_frond_card(dst_png: Path) -> None:
    dst_png.parent.mkdir(parents=True, exist_ok=True)
    w, h = 512, 512
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.line([(256, 498), (256, 24)], fill=(78, 122, 42, 255), width=10)
    n_pairs = 18
    for i in range(n_pairs):
        t = i / float(n_pairs - 1)
        y0 = 455 - t * 410
        span = math.sin(max(0.08, t) * math.pi * 0.92) * 215.0 + 18.0
        for side in (-1.0, 1.0):
            x_tip = 256 + side * span
            y_tip = y0 - 24 - (1.0 - t) * 18
            y_mid = (y0 + y_tip) * 0.5 - 6
            col = (44 + int(t * 28), 118 + int(t * 40), 38 + int(t * 14), 255)
            draw.polygon([
                (256, y0 + 5),
                (256 + side * span * 0.55, y_mid - 9),
                (x_tip, y_tip),
                (256 + side * span * 0.55, y_mid + 8),
                (256, y0 - 4),
            ], fill=col)
    img.save(dst_png, "PNG", optimize=True)
    print(f"  [TEX] {dst_png.name}")


def main() -> None:
    tint_rgba_card(RAW_TREE_TEX_DIR / "island_tree_01" / "foliage_rgba.png", DERIVED_TEX_DIR / "sakura_rgba.png", "sakura")
    tint_rgba_card(RAW_TREE_TEX_DIR / "tree_small_02" / "foliage_rgba.png", DERIVED_TEX_DIR / "autumn_rgba.png", "autumn")
    tint_rgba_card(RAW_TREE_TEX_DIR / "island_tree_01" / "foliage_rgba.png", DERIVED_TEX_DIR / "emerald_rgba.png", "emerald")
    tint_rgba_card(RAW_TREE_TEX_DIR / "fir_tree_01" / "foliage_rgba.png", DERIVED_TEX_DIR / "snow_pine_rgba.png", "snow_pine")
    make_palm_frond_card(DERIVED_TEX_DIR / "palm_frond_rgba.png")


if __name__ == "__main__":
    main()
