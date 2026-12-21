import cairocffi as cairo, math, sys
S = 1024
out = sys.argv[1]
surf = cairo.ImageSurface(cairo.FORMAT_RGB24, S, S)
c = cairo.Context(surf)
# Background: deep charcoal with a warm glow behind the barbell
g = cairo.LinearGradient(0, 0, 0, S)
g.add_color_stop_rgb(0, 0.13, 0.13, 0.15)
g.add_color_stop_rgb(1, 0.07, 0.07, 0.08)
c.set_source(g); c.paint()
rg = cairo.RadialGradient(512, 600, 40, 512, 600, 520)
rg.add_color_stop_rgba(0, 0.95, 0.42, 0.11, 0.30)
rg.add_color_stop_rgba(1, 0.95, 0.42, 0.11, 0.0)
c.set_source(rg); c.paint()

orange = (0.949, 0.420, 0.114)
light = (1.0, 0.62, 0.36)
white = (0.97, 0.97, 0.98)

# Roof chevron
c.set_line_width(64)
c.set_line_cap(cairo.LINE_CAP_ROUND)
c.set_line_join(cairo.LINE_JOIN_ROUND)
c.set_source_rgb(*white)
c.move_to(206, 420); c.line_to(512, 180); c.line_to(818, 420)
c.stroke()

def rrect(x, y, w, h, r):
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    c.close_path()

cy = 664
# Bar
c.set_source_rgb(*white); rrect(150, cy - 17, 724, 34, 17); c.fill()
# Plates (mirrored)
for side in (-1, 1):
    def x(px, w):
        return 512 + side * px - (w if side < 0 else 0)
    # big plate
    c.set_source_rgb(*orange); rrect(x(200, 64), cy - 150, 64, 300, 22); c.fill()
    # second, smaller plate outside it
    c.set_source_rgb(*light); rrect(x(270, 50), cy - 110, 50, 220, 18); c.fill()
    # collar
    c.set_source_rgb(*white); rrect(x(326, 26), cy - 44, 26, 88, 10); c.fill()
surf.write_to_png(out)
print("wrote", out)
