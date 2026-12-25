"""Draw the app icon (vector, cairo) and write PNG + multi-size ICO."""
import math
from pathlib import Path
import cairocffi as cairo
from PIL import Image

OUT = Path(__file__).resolve().parent
S = 1024

def rounded(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()

def plane(ctx):
    # Top view of a high-wing RC trainer, nose up, centred at origin, span ~1.
    ctx.new_path()
    # Fuselage
    ctx.move_to(0, -0.50)
    ctx.curve_to(0.055, -0.48, 0.065, -0.40, 0.06, -0.30)
    ctx.line_to(0.045, 0.30)
    ctx.line_to(0.02, 0.46)
    ctx.line_to(-0.02, 0.46)
    ctx.line_to(-0.045, 0.30)
    ctx.line_to(-0.06, -0.30)
    ctx.curve_to(-0.065, -0.40, -0.055, -0.48, 0, -0.50)
    ctx.close_path()
    # Wing (slight taper)
    ctx.move_to(-0.50, -0.20); ctx.line_to(0.50, -0.20); ctx.line_to(0.47, -0.06); ctx.line_to(-0.47, -0.06); ctx.close_path()
    # Tailplane
    ctx.move_to(-0.20, 0.33); ctx.line_to(0.20, 0.33); ctx.line_to(0.18, 0.43); ctx.line_to(-0.18, 0.43); ctx.close_path()

surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
c = cairo.Context(surface)
c.set_antialias(cairo.ANTIALIAS_BEST)
# Background tile: night-to-teal gradient.
rounded(c, 40, 40, S - 80, S - 80, 200)
g = cairo.LinearGradient(0, 0, S, S)
g.add_color_stop_rgb(0, 0.04, 0.10, 0.19)
g.add_color_stop_rgb(0.55, 0.05, 0.23, 0.33)
g.add_color_stop_rgb(1, 0.10, 0.62, 0.56)
c.set_source(g)
c.fill_preserve()
c.save(); c.clip()
# Horizon arc and runway hint.
c.arc(S / 2, S * 1.55, S * 0.95, 0, 2 * math.pi)
h = cairo.LinearGradient(0, S * 0.6, 0, S)
h.add_color_stop_rgba(0, 0.34, 0.89, 0.79, 0.35)
h.add_color_stop_rgba(1, 0.34, 0.89, 0.79, 0.05)
c.set_source(h); c.fill()
# Contrail swoosh.
c.set_line_cap(cairo.LINE_CAP_ROUND)
for w, a, off in [(54, 0.95, 0), (22, 0.55, 78)]:
    c.new_path()
    c.move_to(150, 860 - off * 0.2)
    c.curve_to(330, 760 - off, 470, 640 - off, 560, 470 - off * 0.3)
    c.set_line_width(w)
    c.set_source_rgba(0.34, 0.89, 0.79, a)
    c.stroke()
c.restore()
# Plane, banked and climbing toward upper right.
c.save()
c.translate(S * 0.60, S * 0.40)
c.rotate(math.radians(38))
c.scale(560, 560)
# Shadow
c.save(); c.translate(0.025, 0.035); plane(c); c.set_source_rgba(0, 0, 0, 0.35); c.fill(); c.restore()
plane(c)
c.set_source_rgb(0.97, 0.99, 1.0)
c.fill()
# Accent stripes on wing tips (red like the sim's AeroScout).
for sx in (-1, 1):
    c.new_path()
    c.move_to(sx * 0.50, -0.20); c.line_to(sx * 0.40, -0.20); c.line_to(sx * 0.395, -0.06); c.line_to(sx * 0.47, -0.06); c.close_path()
    c.set_source_rgb(0.92, 0.20, 0.22); c.fill()
c.restore()
# Thin inner border.
rounded(c, 52, 52, S - 104, S - 104, 190)
c.set_source_rgba(1, 1, 1, 0.10); c.set_line_width(6); c.stroke()

png = OUT / "icon-1024.png"
surface.write_to_png(str(png))
img = Image.open(png).convert("RGBA")
img.resize((256, 256), Image.LANCZOS).save(OUT / "icon-256.png")
img.save(OUT / "app.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print("ok")
