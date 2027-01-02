"""Draws the moonlit lake of the meditation "One breath, one shape" as flat colors, for Paint by Moonlight's `pbn trace`.

    python3 tools/moonlight/lake.py out.ppm

Every shape is one area to paint, so nothing may be smaller than a fingertip. Needs Pillow and numpy. tools/moonlight/make.sh
turns the picture into the painting the app ships.
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw

W, H = 1200, 1680
SCALE = 2  # drawn larger, then each pixel takes the commonest color, for smoother edges without new colors

# In the order they are painted. The names are the ones the meditation's file uses.
PAINTS = {
    "far sky": (58, 52, 110),
    "night sky": (38, 36, 84),
    "near sky": (92, 80, 148),
    "hills": (34, 62, 96),
    "shore": (22, 40, 66),
    "water": (44, 84, 128),
    "ripples": (88, 132, 172),
    "glow": (150, 126, 178),
    "moonlight": (240, 205, 124),
    "moon": (252, 240, 208),
}
NAMES = list(PAINTS)
MOON = (760, 400)


def curve(points, closed=False, steps=24):
    """A smooth line through the points."""
    p = [np.array(q, float) for q in points]
    n = len(p)
    out = []
    for i in range(n if closed else n - 1):
        if closed:
            a, b, c, d = p[i - 1], p[i], p[(i + 1) % n], p[(i + 2) % n]
        else:
            a, b, c, d = p[max(0, i - 1)], p[i], p[i + 1], p[min(n - 1, i + 2)]
        for k in range(steps):
            u = k / steps
            out.append(0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u**3))
    if not closed:
        out.append(p[-1])
    return [tuple(q) for q in out]


class Page:
    def __init__(self):
        self.image = Image.new("L", (W * SCALE, H * SCALE), 0)
        self.pen = ImageDraw.Draw(self.image)

    def shape(self, name, points):
        self.pen.polygon([(x * SCALE, y * SCALE) for x, y in points], fill=NAMES.index(name))

    def disc(self, name, x, y, r, ry=None):
        ry = ry or r
        self.pen.ellipse([(x - r) * SCALE, (y - ry) * SCALE, (x + r) * SCALE, (y + ry) * SCALE], fill=NAMES.index(name))

    def below(self, name, points):
        """Everything under a line from the left edge to the right."""
        self.shape(name, curve(points) + [(W + 9, H + 9), (-9, H + 9)])

    def lens(self, name, x, y, r, h, lean=0.0):
        """A ripple: pointed at both ends, a little fuller below."""
        top = [(x - r + 2 * r * t, y - h * 0.42 * math.sin(math.pi * t) + lean * (t - 0.5)) for t in np.linspace(0, 1, 40)]
        low = [(x + r - 2 * r * t, y + h * 0.58 * math.sin(math.pi * t) + lean * (0.5 - t)) for t in np.linspace(0, 1, 40)]
        self.shape(name, top + low)

    def star(self, name, x, y, r):
        """Four points, with soft sides."""
        pts = []
        for i in range(4):
            a, b = i * math.pi / 2, (i + 1) * math.pi / 2
            p, q = (math.sin(a) * r, -math.cos(a) * r), (math.sin(b) * r, -math.cos(b) * r)
            m = ((p[0] + q[0]) * 0.21, (p[1] + q[1]) * 0.21)
            for t in np.linspace(0, 1, 16, endpoint=False):
                pts.append((x + (1 - t) ** 2 * p[0] + 2 * t * (1 - t) * m[0] + t * t * q[0], y + (1 - t) ** 2 * p[1] + 2 * t * (1 - t) * m[1] + t * t * q[1]))
        self.shape(name, pts)


def draw():
    p = Page()
    x, y = MOON
    # the sky: rings of night around the moon
    p.shape("night sky", [(0, 0), (W, 0), (W, H), (0, H)])
    for name, r, wob in (("far sky", 640, 26), ("night sky", 510, 20), ("far sky", 400, 16), ("near sky", 290, 10), ("glow", 205, 5)):
        p.shape(name, curve([(x + (r + wob * math.sin(3 * a + r)) * math.cos(a), y + (r + wob * math.sin(3 * a + r)) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 18, endpoint=False)], closed=True))
    # long clouds drift across the rings, which cuts them into shapes
    def cloud(name, cx, cy, r, h):
        p.shape(name, curve([(cx - r, cy), (cx - r * 0.55, cy - h * 0.55), (cx - r * 0.1, cy - h * 0.35), (cx + r * 0.3, cy - h * 0.8), (cx + r * 0.72, cy - h * 0.3), (cx + r, cy), (cx + r * 0.5, cy + h * 0.28), (cx, cy + h * 0.2), (cx - r * 0.5, cy + h * 0.32)], closed=True))
    cloud("near sky", 190, 330, 330, 86)
    cloud("glow", 20, 446, 236, 62)
    cloud("near sky", 1060, 660, 300, 80)
    cloud("glow", 470, 640, 250, 62)
    cloud("near sky", 300, 715, 240, 50)
    cloud("near sky", 1090, 130, 240, 62)
    # the moon: a crescent, and the rest of it waiting
    p.disc("near sky", x, y, 142)
    lit = [(142 * math.sin(a), -142 * math.cos(a)) for a in np.linspace(math.radians(-14), math.radians(214), 240)]
    (ax, ay), (bx, by) = lit[0], lit[-1]
    inner = []
    for t in np.linspace(0, 1, 40):  # the edge of the dark, bulging toward the lit side
        u, v = bx + (ax - bx) * t, by + (ay - by) * t
        n = math.hypot(ax - bx, ay - by)
        k = 104 * (1 - (2 * t - 1) ** 2)
        inner.append((u + k * -(ay - by) / n, v + k * (ax - bx) / n))
    p.shape("moon", [(x + u, y + v) for u, v in lit + inner])
    for sx, sy, r in ((170, 120, 66), (415, 215, 50), (1080, 300, 50), (570, 84, 50), (330, 500, 48)):
        p.star("moonlight", sx, sy, r)
    # hills, far to near
    p.below("water", [(-9, 830), (200, 760), (420, 800), (640, 740), (860, 800), (1060, 735), (W + 9, 790)])
    p.below("hills", [(-9, 800), (170, 745), (380, 850), (610, 880), (800, 820), (1010, 850), (W + 9, 800)])
    p.below("shore", [(-9, 880), (160, 850), (330, 905), (560, 925), (760, 912), (930, 890), (1080, 870), (W + 9, 900)])
    # the lake
    p.shape("water", [(-9, 950), (W + 9, 950), (W + 9, H + 9), (-9, H + 9)])
    for name, cx, cy, r, h in (
        ("ripples", 170, 1000, 260, 44), ("ripples", 1110, 1010, 200, 44), ("hills", 430, 1075, 230, 46),
        ("ripples", 60, 1130, 230, 52), ("ripples", 1120, 1140, 210, 56), ("hills", 1060, 1235, 260, 58),
        ("ripples", 150, 1225, 260, 62), ("hills", 60, 1310, 200, 62), ("ripples", 1110, 1345, 250, 64),
        ("ripples", 380, 1390, 250, 66), ("hills", 1000, 1465, 250, 64),
    ):
        p.lens(name, cx, cy, r, h)
    # the moon's path on the water, widening as it nears
    for i, (cy, r, h) in enumerate(((976, 66, 36), (1030, 118, 42), (1094, 74, 44), (1164, 156, 50), (1244, 98, 56), (1330, 196, 62), (1424, 128, 66))):
        p.lens("moonlight" if i % 2 == 0 else "glow", x + (-6, 22, -34, 10, 40, -18, 30)[i], cy, r, h)
    # a small boat at rest, its sail lit
    p.lens("hills", 385, 1338, 190, 46)
    p.shape("shore", curve([(245, 1262), (390, 1284), (538, 1256), (496, 1328), (390, 1342), (286, 1330)], closed=True))
    p.shape("moonlight", curve([(372, 1262), (384, 1180), (376, 1098)]) + curve([(376, 1098), (450, 1170), (492, 1256)]) + [(430, 1266)])
    # the near bank and its reeds
    p.below("shore", [(-9, 1500), (160, 1470), (360, 1545), (600, 1580), (840, 1545), (1040, 1490), (W + 9, 1465)])
    p.below("hills", [(-9, 1600), (200, 1572), (420, 1625), (640, 1650), (880, 1625), (1080, 1585), (W + 9, 1570)])
    for bx, by, tx, ty, w in ((128, 1560, 112, 1150, 17), (212, 1560, 204, 1365, 15), (965, 1580, 925, 1235, 16), (1050, 1560, 1062, 1070, 18)):
        mx, my = (bx + tx) / 2 + (tx - bx) * 0.1, (by + ty) / 2
        p.shape("shore", curve([(bx - w * 0.8, by), (mx - w * 0.5, my), (tx - 4, ty)]) + curve([(tx + 4, ty), (mx + w * 0.5, my), (bx + w * 0.8, by)]))
        p.disc("shore", tx + (bx - tx) * 0.12, ty + 92, w * 0.95, 58)
    for bx, by, tx, ty in ((270, 1570, 345, 1452),):
        p.shape("shore", curve([(bx - 15, by), ((bx + tx) / 2 - 11, (by + ty) / 2 - 30), (tx, ty)]) + curve([(tx, ty), ((bx + tx) / 2 + 13, (by + ty) / 2 - 8), (bx + 15, by)]))
    return np.asarray(p.image)


def settle(a):
    """Down to size, each pixel the commonest of the ones it covers."""
    blocks = a.reshape(H, SCALE, W, SCALE).transpose(0, 2, 1, 3).reshape(H, W, SCALE * SCALE)
    votes = np.stack([(blocks == i).sum(2) for i in range(len(NAMES))], 2)
    return votes.argmax(2)


def absorb(a, least=4600):
    """Scraps too small for a finger join the neighbor they touch most. What is lit may be smaller: it is easy to see."""
    while True:
        seen = np.zeros((H, W), bool)
        scraps = 0
        for start in np.ndindex(H, W):
            if seen[start]:
                continue
            color, heap, area, touch = a[start], [start], [], {}
            seen[start] = True
            while heap:
                y, x = heap.pop()
                area.append((y, x))
                for q in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                    if 0 <= q[0] < H and 0 <= q[1] < W:
                        if a[q] != color:
                            touch[a[q]] = touch.get(a[q], 0) + 1
                        elif not seen[q]:
                            seen[q] = True
                            heap.append(q)
            if len(area) < (1500 if NAMES[color] == "moonlight" else least):
                ys, xs = zip(*area)
                a[list(ys), list(xs)] = max(touch, key=touch.get)
                scraps += 1
        if not scraps:
            return a


def picture():
    return absorb(settle(draw()))


if __name__ == "__main__":
    rgb = np.array([PAINTS[n] for n in NAMES], np.uint8)[picture()]
    with open(sys.argv[1], "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (W, H) + rgb.tobytes())
