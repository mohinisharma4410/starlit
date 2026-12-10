"""Draws the Starlit app icon (Phase 10): a sage match ring, mostly filled,
around a rose four-point star, on blush.

    python tools/release/make_icon.py
writes assets/brand/icon.png (1024, full bleed, for iOS / Play listing),
assets/brand/icon_foreground.png (Android adaptive foreground, transparent)
and assets/brand/feature_graphic.png (Play Store 1024x500).
Then:  dart run flutter_launcher_icons
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "brand"
BLUSH, CREAM, SAGE, SAGE_DEEP, ROSE, INK = "#F6E2E9", "#FEFAF3", "#B8CFB3", "#84A282", "#9C4D6A", "#2E3A2D"
SS = 4  # supersampling for smooth edges


def star(draw: ImageDraw.ImageDraw, cx: float, cy: float, r: float, color: str, waist: float = 0.28) -> None:
    """A four-point sparkle: long points on the axes, a narrow waist between."""
    pts = []
    for i in range(8):
        a = -math.pi / 2 + i * math.pi / 4
        rr = r if i % 2 == 0 else r * waist
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    draw.polygon(pts, fill=color)


def emblem(size: int, scale: float, bg: str | None) -> Image.Image:
    s = size * SS
    img = Image.new("RGBA", (s, s), bg or (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = s / 2
    r = s * 0.34 * scale
    w = s * 0.07 * scale
    box = [c - r, c - r, c + r, c + r]
    d.arc(box, 0, 360, fill=SAGE, width=int(w))
    d.arc(box, -90, -90 + 360 * 0.82, fill=SAGE_DEEP, width=int(w))  # 82%: "your stars align"
    # round caps on the filled part
    for ang in (-90, -90 + 360 * 0.82):
        a = math.radians(ang)
        x, y = c + (r - w / 2) * math.cos(a), c + (r - w / 2) * math.sin(a)
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=SAGE_DEEP)
    star(d, c, c, s * 0.2 * scale, ROSE)
    star(d, c + s * 0.14 * scale, c - s * 0.14 * scale, s * 0.05 * scale, ROSE, 0.32)
    return img.resize((size, size), Image.LANCZOS)


def feature_graphic() -> Image.Image:
    w, h = 1024, 500
    img = Image.new("RGB", (w, h), BLUSH)
    img.paste(emblem(360, 1.0, None), (70, 70), emblem(360, 1.0, None))
    d = ImageDraw.Draw(img)
    fonts = ROOT / "assets" / "fonts"
    title = ImageFont.truetype(str(fonts / "Fraunces-Bold.ttf"), 96)
    sub = ImageFont.truetype(str(fonts / "DMSans-Medium.ttf"), 34)
    d.text((470, 150), "Starlit", font=title, fill=INK)
    d.text((474, 270), "Matched by the stars.", font=sub, fill=INK)
    d.text((474, 318), "Dates planned for two.", font=sub, fill=ROSE)
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    full = emblem(1024, 1.0, BLUSH).convert("RGB")  # store icons can't be transparent
    full.save(OUT / "icon.png")
    # Adaptive icons crop to a circle/squircle: keep the art inside the middle 60%.
    emblem(1024, 0.62, None).save(OUT / "icon_foreground.png")
    feature_graphic().save(OUT / "feature_graphic.png")
    print("wrote", ", ".join(p.name for p in sorted(OUT.glob("*.png"))))


if __name__ == "__main__":
    main()
