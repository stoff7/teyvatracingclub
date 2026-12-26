#!/usr/bin/env python3
"""Generate NSIS installer icon and Modern UI 2 bitmaps from branding/trc-emblem.png."""

from pathlib import Path
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[2]
EMBLEM_PATH = REPO_ROOT / "branding" / "trc-emblem.png"
OUT_DIR = Path(__file__).resolve().parent

GOLD = (227, 190, 116)
GOLD_DIM = (156, 126, 68)
NAVY_TOP = (11, 15, 26)      # #0B0F1A
NAVY_BOT = (23, 32, 51)      # #172033
NAVY_HEADER = (15, 20, 31)   # #0F141F


def _lerp_color(c0: tuple[int, int, int], c1: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (
        int(round(c0[0] + (c1[0] - c0[0]) * t)),
        int(round(c0[1] + (c1[1] - c0[1]) * t)),
        int(round(c0[2] + (c1[2] - c0[2]) * t)),
    )


def generate_ico(emblem: Image.Image) -> None:
    sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    out_path = OUT_DIR / "trc_installer.ico"
    emblem.save(out_path, format="ICO", sizes=sizes, bitmap_format="bmp")
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")


def generate_welcome_sidebar(emblem: Image.Image) -> None:
    w, h = 164, 314
    img = Image.new("RGB", (w, h), NAVY_TOP)
    draw = ImageDraw.Draw(img)

    for y in range(h):
        t = y / max(1, h - 1)
        draw.line([(0, y), (w - 1, y)], fill=_lerp_color(NAVY_TOP, NAVY_BOT, t))

    # Subtle outer border and inner gold paddock frame
    pad = 10
    draw.rectangle([pad, pad, w - 1 - pad, h - 1 - pad], outline=GOLD_DIM, width=1)
    # Corner diamond accents
    for cx, cy in [
        (pad, pad),
        (w - 1 - pad, pad),
        (pad, h - 1 - pad),
        (w - 1 - pad, h - 1 - pad),
    ]:
        draw.polygon([(cx, cy - 3), (cx + 3, cy), (cx, cy + 3), (cx - 3, cy)], fill=GOLD)

    # Top and bottom accent rules
    draw.line([(w // 2 - 28, 52), (w // 2 + 28, 52)], fill=GOLD, width=1)
    draw.line([(w // 2 - 28, h - 52), (w // 2 + 28, h - 52)], fill=GOLD, width=1)

    # Centered emblem (116x116)
    e_size = 116
    e_resized = emblem.resize((e_size, e_size), Image.Resampling.LANCZOS)
    ex = (w - e_size) // 2
    ey = (h - e_size) // 2
    img.paste(e_resized, (ex, ey), e_resized)

    out_path = OUT_DIR / "welcome_sidebar.bmp"
    img.save(out_path, format="BMP")
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")


def generate_header_banner(emblem: Image.Image) -> None:
    w, h = 150, 57
    img = Image.new("RGB", (w, h), NAVY_HEADER)
    draw = ImageDraw.Draw(img)

    # Slight horizontal sheen towards right
    for x in range(w):
        t = x / max(1, w - 1)
        col = _lerp_color(NAVY_HEADER, NAVY_BOT, t * 0.45)
        draw.line([(x, 0), (x, h - 1)], fill=col)

    # Gold bottom hairline
    draw.line([(0, h - 1), (w - 1, h - 1)], fill=GOLD, width=1)
    draw.line([(0, h - 2), (w - 1, h - 2)], fill=GOLD_DIM, width=1)

    # Emblem on the right (44x44)
    e_size = 44
    e_resized = emblem.resize((e_size, e_size), Image.Resampling.LANCZOS)
    ex = w - e_size - 10
    ey = (h - 2 - e_size) // 2
    img.paste(e_resized, (ex, ey), e_resized)

    out_path = OUT_DIR / "header_banner.bmp"
    img.save(out_path, format="BMP")
    print(f"Wrote {out_path} ({out_path.stat().st_size} bytes)")


def main() -> None:
    if not EMBLEM_PATH.exists():
        raise FileNotFoundError(f"Missing source emblem: {EMBLEM_PATH}")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    emblem = Image.open(EMBLEM_PATH).convert("RGBA")
    generate_ico(emblem)
    generate_welcome_sidebar(emblem)
    generate_header_banner(emblem)


if __name__ == "__main__":
    main()
