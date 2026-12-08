#!/usr/bin/env python3
"""Import a generated image as Mac-only cursor art.

Usage:  python3 macos/import_art.py <image> <name>      e.g.  import_art.py ~/Downloads/1.webp closed_hand
        python3 macos/import_art.py --batch <folder>     files named 1.*, 2.*, ... map to the 1st, 2nd, ...
                                                         entry of MAC_ART (same order as macos/art/PROMPTS.md)

Accepts PNG / WebP / JPEG of any size with a transparent background, pads it
to a square, removes faint alpha noise that image AIs leave behind, scales it
to 1024 px and writes cursor_assets/masters_mac/<name>.png. <name> must be a
key of MAC_ART in build_cape.py.
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_cape import MAC_ART, MAC_MASTERS, MASTER_PX, ROOT  # noqa: E402

ALPHA_NOISE = 8  # alpha at or below this becomes fully transparent


def import_one(src, name):
    img = Image.open(src).convert("RGBA")

    alpha = img.getchannel("A").point(lambda a: 0 if a <= ALPHA_NOISE else a)
    corners = ((0, 0), (img.width - 1, 0), (0, img.height - 1), (img.width - 1, img.height - 1))
    if alpha.getbbox() is None or max(alpha.getpixel(p) for p in corners) > 0:
        raise SystemExit(f"{src.name}: no transparent background; remove the background first")
    img.putalpha(alpha)

    side = max(img.size)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.alpha_composite(img, ((side - img.width) // 2, (side - img.height) // 2))
    out = MAC_MASTERS / f"{name}.png"
    MAC_MASTERS.mkdir(parents=True, exist_ok=True)
    small = square.resize((MASTER_PX, MASTER_PX), Image.LANCZOS)
    small.putalpha(small.getchannel("A").point(lambda a: 0 if a <= ALPHA_NOISE else a))  # resize ringing
    small.save(out, optimize=True)
    print(f"{src.name} -> {out.relative_to(ROOT)}")


def main():
    names = list(MAC_ART)
    if len(sys.argv) == 3 and sys.argv[1] == "--batch":
        folder = Path(sys.argv[2]).expanduser()
        found = 0
        for f in sorted(folder.iterdir()):
            if f.stem.isdigit() and 1 <= int(f.stem) <= len(names):
                import_one(f, names[int(f.stem) - 1])
                found += 1
        if not found:
            raise SystemExit(f"no files named 1..{len(names)} in {folder}")
        return
    if len(sys.argv) != 3 or sys.argv[2] not in MAC_ART:
        raise SystemExit(f"usage: import_art.py <image> <name> | --batch <folder>\nnames: {', '.join(names)}")
    import_one(Path(sys.argv[1]).expanduser(), sys.argv[2])


if __name__ == "__main__":
    main()
