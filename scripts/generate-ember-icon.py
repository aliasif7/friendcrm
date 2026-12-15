#!/usr/bin/env python3
"""Draw the Ember launcher mark: a warm gold glow on midnight navy.

No orange or red. Writes the master icon, platform sizes, and an optional preview.
"""

from __future__ import annotations

import math
import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

NAVY = (0x1B, 0x1F, 0x3B)
GOLD = (0xF2, 0xC1, 0x4E)
CREAM = (0xF8, 0xF5, 0xEF)
PALE = (0xF6, 0xE2, 0xA8)

ROOT = Path(__file__).resolve().parents[1]
MOBILE = ROOT / "apps" / "mobile"


def lerp(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))  # type: ignore[return-value]


def draw_mark(size: int) -> Image.Image:
    """Return an RGB square icon. Drawn large, then callers may resize."""
    scale = 4
    s = size * scale
    img = Image.new("RGB", (s, s), NAVY)
    px = img.load()
    cx = cy = s / 2

    # Soft radial glow behind the mark.
    glow = Image.new("RGB", (s, s), NAVY)
    gp = glow.load()
    max_r = s * 0.46
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - cx, y - cy) / max_r
            if d >= 1:
                continue
            fall = (1 - d) ** 2
            gp[x, y] = lerp(NAVY, GOLD, 0.42 * fall)
    glow = glow.filter(ImageFilter.GaussianBlur(radius=s * 0.035))
    img = Image.blend(img, glow, 0.92)
    draw = ImageDraw.Draw(img, "RGBA")

    # Outer gold ring.
    ring_r = s * 0.30
    ring_w = max(2, int(s * 0.018))
    bbox = [cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r]
    draw.ellipse(bbox, outline=GOLD + (230,), width=ring_w)

    # Inner ember: a soft gold disc with a cream core.
    core_r = s * 0.155
    for i in range(18, 0, -1):
        t = i / 18
        r = core_r * (0.55 + 0.7 * t)
        color = lerp(PALE, GOLD, t * 0.85)
        alpha = int(40 + 180 * (1 - t))
        draw.ellipse([cx - r, cy - r * 1.08, cx + r, cy + r * 0.96], fill=color + (alpha,))

    disc_r = s * 0.118
    draw.ellipse(
        [cx - disc_r, cy - disc_r, cx + disc_r, cy + disc_r],
        fill=GOLD + (255,),
    )
    inner = s * 0.062
    draw.ellipse(
        [cx - inner, cy - inner * 1.05, cx + inner, cy + inner * 0.95],
        fill=CREAM + (255,),
    )
    spark = s * 0.028
    draw.ellipse(
        [cx - spark * 0.4, cy - disc_r * 0.55, cx + spark * 1.1, cy - disc_r * 0.55 + spark * 1.4],
        fill=CREAM + (210,),
    )

    # Small gold accent sparks, kept gold rather than orange.
    for ang, dist, rad in ((-1.15, 0.355, 0.016), (2.35, 0.34, 0.012), (0.55, 0.37, 0.010)):
        sx = cx + math.cos(ang) * s * dist
        sy = cy + math.sin(ang) * s * dist
        rr = s * rad
        draw.ellipse([sx - rr, sy - rr, sx + rr, sy + rr], fill=GOLD + (200,))

    out = img.resize((size, size), Image.Resampling.LANCZOS).convert("RGB")
    return out


def save_png(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.convert("RGB").save(path, format="PNG", optimize=True)


def main() -> None:
    master = draw_mark(1024)
    save_png(master, MOBILE / "assets" / "icon" / "app_icon.png")

    preview = Path(
        os.environ.get(
            "EMBER_PREVIEW",
            "/cursor/stores/bc-8f4f1ff3-6873-453f-94d8-29b722b499c0/media/ember-app-icon.png",
        )
    )
    save_png(master, preview)

    ios = MOBILE / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    ios_sizes = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    for name, size in ios_sizes.items():
        save_png(master.resize((size, size), Image.Resampling.LANCZOS), ios / name)

    android = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    res = MOBILE / "android" / "app" / "src" / "main" / "res"
    for folder, size in android.items():
        save_png(
            master.resize((size, size), Image.Resampling.LANCZOS),
            res / folder / "ic_launcher.png",
        )

    # Sample a few pixels to confirm the mark stays in navy/gold/cream, not orange or red.
    sample = master.resize((64, 64), Image.Resampling.LANCZOS)
    warm = 0
    for y in range(64):
        for x in range(64):
            r, g, b = sample.getpixel((x, y))
            # Orange/red: red clearly dominant over green, and blue low.
            if r > 140 and r > g + 45 and g < 150 and b < 90:
                warm += 1
    print(f"wrote icons; orange-or-red-like pixels in 64px sample: {warm}")
    print(f"preview: {preview} exists={preview.exists()} size={preview.stat().st_size}")


if __name__ == "__main__":
    main()
