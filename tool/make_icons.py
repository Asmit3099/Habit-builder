"""Renders the Habit Builder icon as PNGs (Play Store icon, legacy mipmaps,
feature graphic). Same design as the adaptive vector icon: a teal-to-green
gradient with a white tick sweeping out of an open progress ring.

Usage: python tool/make_icons.py   (from the project root, needs Pillow)
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 4  # supersampling factor

START = (0x00, 0x69, 0x5C)
MID = (0x00, 0x89, 0x7B)
END = (0x43, 0xA0, 0x47)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = (x / max(w - 1, 1) + y / max(h - 1, 1)) / 2
            c = lerp(START, MID, t * 2) if t < 0.5 else lerp(MID, END, (t - 0.5) * 2)
            px[x, y] = c
    return img


def draw_mark(draw, cx, cy, scale):
    """Mark on a 108-unit canvas centred at (54,54), scaled by `scale`."""
    def p(x, y):
        return (cx + (x - 54) * scale, cy + (y - 54) * scale)

    r = 24 * scale
    w_ring = max(1, int(5 * scale))
    # PIL strokes inward from the box, so grow it to centre the stroke on r.
    h = w_ring / 2
    box = [cx - r - h, cy - r - h, cx + r + h, cy + r + h]
    draw.ellipse(box, outline=(255, 255, 255, 54), width=w_ring)
    # Progress arc: PIL angles are clockwise from 3 o'clock. Gap at top-right.
    draw.arc(box, start=-15, end=360 - 58, fill=(255, 255, 255, 255), width=w_ring)
    for ang in (-15, -58):  # round caps
        a = math.radians(ang)
        ex, ey = cx + r * math.cos(a), cy + r * math.sin(a)
        rr = w_ring / 2
        draw.ellipse([ex - rr, ey - rr, ex + rr, ey + rr], fill=(255, 255, 255, 255))
    w_tick = max(1, int(6.5 * scale))
    pts = [p(42, 54.5), p(51, 63.5), p(78, 35.5)]
    draw.line(pts, fill=(255, 255, 255, 255), width=w_tick, joint="curve")
    for (x, y) in (pts[0], pts[2]):
        rr = w_tick / 2
        draw.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(255, 255, 255, 255))


def icon(size, shape="square"):
    big = size * SS
    base = gradient(big, big).convert("RGBA")
    overlay = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    # Full-bleed icons show the 108-unit canvas cropped to the 72-unit view.
    scale = big / 78
    draw_mark(ImageDraw.Draw(overlay), big / 2, big / 2, scale)
    img = Image.alpha_composite(base, overlay)
    if shape == "round":
        mask = Image.new("L", (big, big), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, big - 1, big - 1], fill=255)
        img.putalpha(mask)
    return img.resize((size, size), Image.LANCZOS)


def feature_graphic():
    w, h = 1024, 500
    big_w, big_h = w * 2, h * 2
    img = gradient(big_w // 4, big_h // 4).resize((big_w, big_h), Image.BICUBIC).convert("RGBA")
    overlay = Image.new("RGBA", (big_w, big_h), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    draw_mark(d, big_h * 0.42, big_h / 2, big_h / 72 * 0.55)
    font_path = None
    for f in ("C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"):
        if os.path.exists(f):
            font_path = f
            break
    if font_path:
        title = ImageFont.truetype(font_path, 132)
        sub = ImageFont.truetype(font_path.replace("b.ttf", ".ttf") if "segoeuib" in font_path else font_path, 54)
        x = big_h * 0.80
        d.text((x, big_h * 0.28), "Habit Builder", font=title, fill=(255, 255, 255, 255))
        d.text((x, big_h * 0.55), "Habits · To-dos · Focus timer", font=sub, fill=(255, 255, 255, 230))
        d.text((x, big_h * 0.66), "Weekly chores that reset themselves", font=sub, fill=(255, 255, 255, 230))
    img = Image.alpha_composite(img, overlay).convert("RGB")
    return img.resize((w, h), Image.LANCZOS)


def main():
    out = os.path.join(ROOT, "store_assets")
    os.makedirs(out, exist_ok=True)
    icon(512).convert("RGB").save(os.path.join(out, "play_icon_512.png"))
    feature_graphic().save(os.path.join(out, "feature_graphic_1024x500.png"))
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    for folder, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        icon(px, "round").save(os.path.join(res, f"mipmap-{folder}", "ic_launcher.png"))
    print("Icons written to", out, "and", res)


if __name__ == "__main__":
    sys.exit(main())
