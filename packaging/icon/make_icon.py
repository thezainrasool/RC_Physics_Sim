"""Render the AeroBench artwork: app icon (PNG + ICO) and the launcher's logo.

Source of truth: packaging/brand/*.svg. Needs cairosvg and Pillow.
"""
import io
import re
from pathlib import Path

import cairosvg
from PIL import Image

OUT = Path(__file__).resolve().parent
ROOT = OUT.parents[1]
BRAND = OUT.parent / "brand"
symbol = re.search(r'<path[^>]* d="([^"]+)"', (BRAND / "AeroBench-Loop-Symbol.svg").read_text())[1]
lockup = (BRAND / "AeroBench-The-Loop.svg").read_text()
letters = "".join(p for p in re.findall(r"<path[^>]*/>", lockup) if "#f0effd" in p)


def render(svg, w):
    return Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(), output_width=w))).convert("RGBA")


def svg(box, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{box}">{body}</svg>'


mark = f'<path d="{symbol}" fill="#dfff53" fill-rule="evenodd"/>'


def icon(px):
    # Small sizes get a tighter tile so the mark stays readable.
    small = px <= 32
    scale, pad, radius = (6.7, 0, 150) if small else (5.6, 40, 200)
    x, y = 512 - 60 * scale, 512 - 55.5 * scale
    size = 1024 - 2 * pad
    return render(svg("0 0 1024 1024",
        f'<rect x="{pad}" y="{pad}" width="{size}" height="{size}" rx="{radius}" fill="#2525c9"/>'
        f'<g transform="translate({x} {y}) scale({scale})">{mark}</g>'), px)


icon(1024).save(OUT / "icon-1024.png")
icon(256).save(OUT / "icon-256.png")
icon(256).save(ROOT / "godot/icon.png")
sizes = [16, 24, 32, 48, 64, 128, 256]
imgs = [icon(s) for s in sizes]
imgs[-1].save(OUT / "app.ico", sizes=[(s, s) for s in sizes], append_images=imgs[:-1])
render(svg("0 1 120 109", mark), 480).save(ROOT / "godot/brand/symbol.png")
render(svg("18.5 394.5 740 107.5", letters), 1200).save(ROOT / "godot/brand/wordmark.png")
print("ok")
