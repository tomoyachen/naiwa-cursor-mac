#!/usr/bin/env python3
"""Build bin/Naiwa.cape (Mousecape-format theme) from assets/masters and assets/masters_mac.

Usage:  python3 scripts/build_cape.py              (needs Pillow: pip install Pillow)
        python3 scripts/build_cape.py --preview    write dist/preview.png: every cursor with its hotspot
        python3 scripts/build_cape.py --overview   write docs/overview.png for the README

assets/masters/ holds the original artwork (1024 px, same drawings as the
Windows version); assets/masters_mac/ holds art drawn for Mac-only cursors
(see docs/ART_PIPELINE.md). Masters are never modified here; stand-ins for
missing Mac art are derived in memory (badges, rotation).
"""
import io
import plistlib
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
MASTERS = ROOT / "assets" / "masters"
MAC_MASTERS = ROOT / "assets" / "masters_mac"  # art for Mac-only cursors, see docs/ART_PIPELINE.md
PROMPTS = ROOT / "docs" / "PROMPTS.md"
OUT = ROOT / "bin" / "Naiwa.cape"

MASTER_PX = 1024
POINTS = 32
SCALES = (1, 2, 5, 10)  # 32 / 64 / 160 / 320 px, what Mousecape expects for HiDPI capes

GREEN = (52, 199, 89, 255)
BLUE = (10, 132, 255, 255)
GRAY = (60, 60, 67, 255)
WHITE = (255, 255, 255, 255)


# ---- badge helpers (all drawn on the 1024 px canvas) -----------------------

BADGE_R = 150
BADGE_C = (MASTER_PX - BADGE_R - 24, MASTER_PX - BADGE_R - 24)


def _badge_disc(draw, fill):
    cx, cy = BADGE_C
    outline = BADGE_R + 26
    draw.ellipse((cx - outline, cy - outline, cx + outline, cy + outline), fill=WHITE)
    draw.ellipse((cx - BADGE_R, cy - BADGE_R, cx + BADGE_R, cy + BADGE_R), fill=fill)


def _plus(draw, cx, cy, half, width, color=WHITE, vertical=True):
    draw.rounded_rectangle((cx - half, cy - width // 2, cx + half, cy + width // 2), radius=width // 2, fill=color)
    if vertical:
        draw.rounded_rectangle((cx - width // 2, cy - half, cx + width // 2, cy + half), radius=width // 2, fill=color)


def badge_copy(img):
    draw = ImageDraw.Draw(img)
    _badge_disc(draw, GREEN)
    _plus(draw, *BADGE_C, half=90, width=56)
    return img


def badge_alias(img):
    """Curved 'shortcut' arrow (up from bottom-left, then right), like Finder's alias badge."""
    draw = ImageDraw.Draw(img)
    _badge_disc(draw, GRAY)
    cx, cy = BADGE_C
    r, w = 85, 44
    ax, ay = cx + 20, cy + 75  # centre of the quarter arc
    draw.arc((ax - r, ay - r, ax + r, ay + r), start=180, end=270, fill=WHITE, width=w)
    draw.line((ax - r + w // 2, ay - 2, ax - r + w // 2, ay + 50), fill=WHITE, width=w)
    tip_y = ay - r + w // 2
    draw.polygon([(ax + 95, tip_y), (ax + 5, tip_y - 70), (ax + 5, tip_y + 70)], fill=WHITE)
    return img


def badge_menu(img):
    draw = ImageDraw.Draw(img)
    cx, cy = BADGE_C
    w, h = 300, 240
    x0, y0 = cx - w // 2, cy - h // 2
    draw.rounded_rectangle((x0 - 24, y0 - 24, x0 + w + 24, y0 + h + 24), radius=60, fill=WHITE)
    draw.rounded_rectangle((x0, y0, x0 + w, y0 + h), radius=40, fill=GRAY)
    for i in range(3):
        y = y0 + 50 + i * 70
        draw.rounded_rectangle((x0 + 45, y - 14, x0 + w - 45, y + 14), radius=14, fill=WHITE)
    return img


def badge_zoom(sign):
    def apply(img):
        draw = ImageDraw.Draw(img)
        cx, cy = BADGE_C
        cx, cy = cx - 70, cy - 70
        lens = 115
        # handle (drawn first so the lens covers its end)
        hx, hy = cx + int(lens * 0.7), cy + int(lens * 0.7)
        draw.line((hx, hy, hx + 120, hy + 120), fill=WHITE, width=110)
        draw.line((hx, hy, hx + 110, hy + 110), fill=GRAY, width=60)
        draw.ellipse((cx - lens - 30, cy - lens - 30, cx + lens + 30, cy + lens + 30), fill=WHITE)
        draw.ellipse((cx - lens, cy - lens, cx + lens, cy + lens), fill=GRAY)
        draw.ellipse((cx - lens + 22, cy - lens + 22, cx + lens - 22, cy + lens - 22), fill=BLUE)
        _plus(draw, cx, cy, half=62, width=36, vertical=(sign == "+"))
        return img

    return apply


def rotate_cw(img):
    return img.rotate(-90, resample=Image.BICUBIC)


# ---- cursor table ----------------------------------------------------------
# identifier -> (master name, optional transform)
# Identifiers checked against Mousecape's MCDefs.m (cursorMap).

MAC_CURSORS = {
    # system (coregraphics) cursors
    "com.apple.coregraphics.Arrow": ("normal_select", None),
    "com.apple.coregraphics.ArrowS": ("normal_select", None),  # macOS 26+ reads the S keys
    "com.apple.coregraphics.ArrowCtx": ("normal_select", None),
    "com.apple.coregraphics.IBeam": ("text_select", None),
    "com.apple.coregraphics.IBeamS": ("text_select", None),
    "com.apple.coregraphics.IBeamXOR": ("text_select", None),
    "com.apple.coregraphics.Move": ("move", None),
    "com.apple.coregraphics.Wait": ("busy", None),
    "com.apple.coregraphics.Copy": ("normal_select", badge_copy),
    "com.apple.coregraphics.Alias": ("normal_select", badge_alias),
    # com.apple.coregraphics.Empty (hidden cursor) is intentionally left alone.
    # CoreCursor ids
    "com.apple.cursor.2": ("normal_select", badge_alias),  # Link (alias drag)
    "com.apple.cursor.3": ("unavailable", None),  # Forbidden
    "com.apple.cursor.4": ("working_in_background", None),  # Busy
    "com.apple.cursor.5": ("normal_select", badge_copy),  # Copy Drag
    "com.apple.cursor.7": ("precision_select", None),  # Crosshair
    "com.apple.cursor.8": ("precision_select", None),  # Crosshair 2
    "com.apple.cursor.11": ("move", None),  # Closed hand
    "com.apple.cursor.12": ("move", None),  # Open hand
    "com.apple.cursor.13": ("link_select", None),  # Pointing
    "com.apple.cursor.20": ("precision_select", None),  # Cell XOR
    "com.apple.cursor.24": ("normal_select", badge_menu),  # Ctx Menu
    "com.apple.cursor.26": ("text_select", rotate_cw),  # IBeam H. (vertical text)
    "com.apple.cursor.39": ("move", None),  # Resize Square
    "com.apple.cursor.40": ("help_select", None),  # Help
    "com.apple.cursor.41": ("precision_select", None),  # Cell
    "com.apple.cursor.42": ("normal_select", badge_zoom("+")),  # Zoom In
    "com.apple.cursor.43": ("normal_select", badge_zoom("-")),  # Zoom Out
}
for n in (17, 18, 19, 27, 28, 38):  # Resize W/E/W-E, Window E/E-W/W
    MAC_CURSORS[f"com.apple.cursor.{n}"] = ("horizontal_resize", None)
for n in (21, 22, 23, 31, 32, 36):  # Resize N/S/N-S, Window N/N-S/S
    MAC_CURSORS[f"com.apple.cursor.{n}"] = ("vertical_resize", None)
for n in (33, 34, 35):  # Window NW / NW-SE / SE
    MAC_CURSORS[f"com.apple.cursor.{n}"] = ("diagonal_resize_nwse", None)
for n in (29, 30, 37):  # Window NE / NE-SW / SW
    MAC_CURSORS[f"com.apple.cursor.{n}"] = ("diagonal_resize_nesw", None)
# Not themed: Counting (14-16), Empty; Poof (25) and Camera (9, 10) only once drawn (MAC_ART).

# Mac-only cursors that get their own drawing in assets/masters_mac/<name>.png.
# When the file exists it replaces the stand-in above for those identifiers;
# Hotspots use a 256 px space (1024 px master / 4). Keep this order in sync with
# docs/PROMPTS.md: `import_art.py --batch` maps file N to the Nth entry. See docs/ART_PIPELINE.md.
MAC_ART = {
    "closed_hand": ((128, 128), ["com.apple.cursor.11"]),  # same hotspot as the open hand (move)
    "zoom_in": ((125, 125), ["com.apple.cursor.42"]),  # centre of the lens
    "zoom_out": ((128, 128), ["com.apple.cursor.43"]),  # centre of the lens
    "vertical_text": ((132, 146), ["com.apple.cursor.26"]),  # centre of the I-beam
    "copy": ((18, 18), ["com.apple.coregraphics.Copy", "com.apple.cursor.5"]),  # arrow tip, as normal_select
    "alias": ((18, 18), ["com.apple.coregraphics.Alias", "com.apple.cursor.2"]),  # arrow tip
    "context_menu": ((18, 18), ["com.apple.cursor.24"]),  # arrow tip
    "cell": ((128, 167), ["com.apple.cursor.41", "com.apple.cursor.20"]),  # centre of the plus
    "resize_square": ((148, 129), ["com.apple.cursor.39"]),  # centre of the square
    "camera": ((98, 55), ["com.apple.cursor.9", "com.apple.cursor.10"]),  # centre of the camera
    "poof": ((127, 129), ["com.apple.cursor.25"]),  # centre of the cloud
}


# Hotspots of the original masters (256 px space), from the upstream Windows cursors.
MASTER_HOTSPOTS = {
    "normal_select": (18, 18),
    "text_select": (128, 128),
    "link_select": (18, 18),
    "working_in_background": (77, 130),
    "vertical_resize": (128, 128),
    "horizontal_resize": (128, 128),
    "diagonal_resize_nwse": (128, 128),
    "diagonal_resize_nesw": (128, 128),
    "move": (128, 128),
    "help_select": (18, 18),
    "unavailable": (126, 123),
    "busy": (75, 138),
    "precision_select": (128, 128),
}


def hotspot_points(hs256, transform):
    x, y = hs256
    if transform is rotate_cw:  # rotate the hotspot with the image (256 px space)
        x, y = 256 - y, x
    return x * POINTS / 256, y * POINTS / 256


def representations(img):
    reps = []
    for s in SCALES:
        px = POINTS * s
        buf = io.BytesIO()
        img.resize((px, px), Image.LANCZOS).save(buf, format="PNG", optimize=True)
        reps.append(buf.getvalue())
    return reps


ALPHA_NOISE = 24  # some upstream masters carry speckle noise and a faint frame in the background
EDGE = 6  # px of the 1024 px canvas cleared on every side


def clean_alpha(img):
    alpha = img.getchannel("A").point(lambda a: 0 if a <= ALPHA_NOISE else a)
    inner = Image.new("L", img.size, 0)
    inner.paste(alpha.crop((EDGE, EDGE, MASTER_PX - EDGE, MASTER_PX - EDGE)), (EDGE, EDGE))
    img.putalpha(inner)
    return img


def load_master(path, require_transparent=False):
    img = Image.open(path).convert("RGBA")
    if img.size != (MASTER_PX, MASTER_PX):
        raise SystemExit(f"{path.relative_to(ROOT)}: must be {MASTER_PX}x{MASTER_PX}, got {img.size[0]}x{img.size[1]}")
    corners = [img.getpixel(p)[3] for p in ((0, 0), (MASTER_PX - 1, 0), (0, MASTER_PX - 1), (MASTER_PX - 1, MASTER_PX - 1))]
    if require_transparent and max(corners) > 0:
        raise SystemExit(f"{path.relative_to(ROOT)}: background must be transparent (corners are opaque)")
    return clean_alpha(img)


def cursor_sources():
    """identifier -> (cache key, image loader, hotspot in 256 px space, transform)"""
    hotspots = MASTER_HOTSPOTS
    sources = {}
    for ident, (master, transform) in MAC_CURSORS.items():
        sources[ident] = ((master, transform), lambda m=master, t=transform: (t or (lambda i: i))(load_master(MASTERS / f"{m}.png")),
                          hotspots[master], transform)
    for name, (hotspot, idents) in MAC_ART.items():
        path = MAC_MASTERS / f"{name}.png"
        if path.exists():
            for ident in idents:
                sources[ident] = (("mac", name), lambda p=path: load_master(p, require_transparent=True), hotspot, None)
    return sources


def build_images(sources):
    cache = {}
    for key, loader, _, _ in sources.values():
        if key not in cache:
            cache[key] = loader()
    return cache


def write_preview(sources, images, out):
    """Contact sheet with every cursor and its hotspot (red ring), for checking new art."""
    from PIL import ImageDraw
    cols, cell = 8, 180
    idents = sorted(sources)
    sheet = Image.new("RGBA", (cols * cell, -(-len(idents) // cols) * cell), (236, 236, 236, 255))
    draw = ImageDraw.Draw(sheet)
    for i, ident in enumerate(idents):
        key, _, hotspot, transform = sources[ident]
        x, y = (i % cols) * cell + 26, (i // cols) * cell + 6
        sheet.alpha_composite(images[key].resize((128, 128), Image.LANCZOS), (x, y))
        hx, hy = hotspot_points(hotspot, transform)
        hx, hy = x + hx * 4, y + hy * 4
        draw.ellipse((hx - 6, hy - 6, hx + 6, hy + 6), outline=(230, 0, 0, 255), width=2)
        draw.text((x - 20, y + 136), ident.replace("com.apple.", ""), fill=(0, 0, 0, 255))
    sheet.save(out)
    print(f"wrote {out.relative_to(ROOT)}")


def write_overview(images, out):
    """One tile per distinct drawing (no labels), for the README."""
    order = list(MASTER_HOTSPOTS) + [("mac", n) for n in MAC_ART]
    keys = [k for k in order for k2 in images if k2 == k or k2 == (k, None)]
    keys = [k if k in images else (k, None) for k in keys]
    cols, tile = 8, 160
    sheet = Image.new("RGBA", (cols * tile, -(-len(keys) // cols) * tile), (0, 0, 0, 0))
    for i, key in enumerate(keys):
        sheet.alpha_composite(images[key].resize((tile - 8, tile - 8), Image.LANCZOS), ((i % cols) * tile + 4, (i // cols) * tile + 4))
    sheet.save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}: {len(keys)} drawings")


def check_prompt_order():
    """import_art.py --batch maps file N to the Nth MAC_ART entry, so PROMPTS.md must list them in the same order."""
    listed = re.findall(r"^## \d+\. `(\w+)\.png`", PROMPTS.read_text(encoding="utf-8"), flags=re.M)
    if listed != list(MAC_ART):
        raise SystemExit(f"docs/PROMPTS.md order {listed} does not match MAC_ART {list(MAC_ART)}")


def main():
    check_prompt_order()
    sources = cursor_sources()
    images = build_images(sources)
    if "--preview" in sys.argv:
        (ROOT / "dist").mkdir(exist_ok=True)
        write_preview(sources, images, ROOT / "dist" / "preview.png")
        return
    if "--overview" in sys.argv:
        write_overview(images, ROOT / "docs" / "overview.png")
        return
    reps = {key: representations(img) for key, img in images.items()}
    cursors = {}
    for ident, (key, _, hotspot, transform) in sources.items():
        hx, hy = hotspot_points(hotspot, transform)
        cursors[ident] = {
            "FrameCount": 1,
            "FrameDuration": 1.0,
            "HotSpotX": hx,
            "HotSpotY": hy,
            "PointsWide": float(POINTS),
            "PointsHigh": float(POINTS),
            "Representations": reps[key],
        }
    drawn = [n for n in MAC_ART if (MAC_MASTERS / f"{n}.png").exists()]
    print(f"Mac-only art in use: {', '.join(drawn) or 'none (stand-ins)'}")

    cape = {
        "Author": "Naiwa",
        "CapeName": "奶蛙 Naiwa",
        "CapeVersion": 1.1,
        "Cloud": False,
        "Cursors": cursors,
        "HiDPI": True,
        "Identifier": "com.naiwa.cursors",
        "MinimumVersion": 2.0,
        "Version": 2.0,
    }
    with OUT.open("wb") as f:
        plistlib.dump(cape, f, fmt=plistlib.FMT_XML)
    print(f"wrote {OUT.relative_to(ROOT)}: {len(cursors)} cursors, {OUT.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
