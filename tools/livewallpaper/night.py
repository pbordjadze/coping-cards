"""The moonlit lake in motion, for a moving Lock Screen: 48 frames that settle onto the still they end on.

    python3 tools/livewallpaper/night.py frames/            # every frame, as PNG
    python3 tools/livewallpaper/night.py frames/ 0 24 47    # some of them

The colours and shapes are the meditation's (tools/moonlight/lake.py), laid out again for a phone: quiet sky where the clock
sits, dark bank under the two corner buttons. Needs Pillow and numpy.
"""
import math
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "moonlight"))
from lake import PAINTS, curve  # noqa: E402 the folder has to be on the path first

W, H = 1206, 2622  # iPhone 17 Pro's screen
SCALE = 2
FRAMES = 48
HORIZON = 1500


class Page:
    def __init__(self):
        self.image = Image.new("RGB", (W * SCALE, H * SCALE), PAINTS["night sky"])
        self.pen = ImageDraw.Draw(self.image)

    def shape(self, name, points):
        self.pen.polygon([(x * SCALE, y * SCALE) for x, y in points], fill=PAINTS[name] if isinstance(name, str) else name)

    def below(self, name, points):
        self.shape(name, curve(points) + [(W + 9, H + 9), (-9, H + 9)])

    def blob(self, name, points):
        self.shape(name, curve(points, closed=True))

    def lens(self, name, x, y, r, h):
        """A ripple: pointed at both ends, a little fuller below."""
        t = np.linspace(0, 1, 60)
        top = [(x - r + 2 * r * k, y - h * 0.42 * math.sin(math.pi * k)) for k in t]
        self.shape(name, top + [(x + r - 2 * r * k, y + h * 0.58 * math.sin(math.pi * k)) for k in t])

    def star(self, x, y, r):
        """Four points, with soft sides."""
        pts = []
        for i in range(4):
            a, b = i * math.pi / 2, (i + 1) * math.pi / 2
            p, q = (math.sin(a) * r, -math.cos(a) * r), (math.sin(b) * r, -math.cos(b) * r)
            m = ((p[0] + q[0]) * 0.21, (p[1] + q[1]) * 0.21)
            for t in np.linspace(0, 1, 16, endpoint=False):
                pts.append((x + (1 - t) ** 2 * p[0] + 2 * t * (1 - t) * m[0] + t * t * q[0], y + (1 - t) ** 2 * p[1] + 2 * t * (1 - t) * m[1] + t * t * q[1]))
        self.shape("moonlight", pts)


def turned(points, cx, cy, angle):
    c, s = math.cos(angle), math.sin(angle)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in points]


def sky(p, left, wave):
    x, y = 760, 960 + 60 * left  # the moon, still rising a little
    for name, r, wob in (("far sky", 860, 30), ("night sky", 690, 26), ("far sky", 540, 20), ("near sky", 385, 13), ("glow", 262, 6)):
        q = r + (7 * math.sin(wave) if name == "glow" else 0)
        p.blob(name, [(x + (q + wob * math.sin(3 * a + r)) * math.cos(a), y + (q + wob * math.sin(3 * a + r)) * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 18, endpoint=False)])

    def cloud(name, cx, cy, r, h, drift):
        cx += drift * left
        p.blob(name, [(cx - r, cy), (cx - r * 0.55, cy - h * 0.55), (cx - r * 0.1, cy - h * 0.35), (cx + r * 0.3, cy - h * 0.8), (cx + r * 0.72, cy - h * 0.3), (cx + r, cy), (cx + r * 0.5, cy + h * 0.28), (cx, cy + h * 0.2), (cx - r * 0.5, cy + h * 0.32)])

    cloud("near sky", 110, 905, 350, 100, -110)
    cloud("near sky", 1120, 700, 290, 80, -80)
    cloud("near sky", 1080, 1275, 360, 94, -130)
    # the moon: a crescent, and the rest of it waiting
    r = 182
    p.shape("near sky", [(x + r * math.cos(a), y + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 240)])
    lit = [(r * math.sin(a), -r * math.cos(a)) for a in np.linspace(math.radians(-14), math.radians(214), 240)]
    (ax, ay), (bx, by) = lit[0], lit[-1]
    n = math.hypot(ax - bx, ay - by)
    inner = []
    for t in np.linspace(0, 1, 60):  # the edge of the dark, bulging toward the lit side
        k = 0.73 * r * (1 - (2 * t - 1) ** 2)
        inner.append((bx + (ax - bx) * t - k * (ay - by) / n, by + (ay - by) * t + k * (ax - bx) / n))
    p.shape("moon", [(x + u, y + v) for u, v in lit + inner])
    cloud("glow", 40, 1085, 270, 74, -170)
    cloud("glow", 430, 1230, 300, 76, -150)
    for i, (sx, sy, size) in enumerate(((165, 690, 62), (415, 760, 46), (1085, 880, 46), (300, 1010, 42), (610, 640, 38))):
        p.star(sx, sy, size * (1 - 0.34 * left * (1 - math.cos(wave * 1.5 + i * 1.9)) / 2 - 0.25 * left))


def water(p, left, wave):
    p.below("water", [(-9, 1385), (200, 1310), (420, 1352), (640, 1288), (860, 1352), (1060, 1280), (W + 9, 1340)])
    p.below("hills", [(-9, 1350), (170, 1290), (380, 1400), (610, 1432), (800, 1368), (1010, 1400), (W + 9, 1346)])
    p.below("shore", [(-9, 1430), (160, 1400), (330, 1456), (560, 1476), (760, 1462), (930, 1440), (1080, 1420), (W + 9, 1450)])
    p.shape("water", [(-9, HORIZON), (W + 9, HORIZON), (W + 9, H + 9), (-9, H + 9)])
    ripples = (
        ("ripples", 170, 1556, 270, 46), ("ripples", 1110, 1566, 200, 46), ("hills", 430, 1640, 240, 50), ("ripples", 60, 1706, 240, 56),
        ("ripples", 1120, 1716, 210, 60), ("hills", 1060, 1822, 260, 62), ("ripples", 150, 1812, 260, 66), ("hills", 60, 1912, 210, 66),
        ("ripples", 1110, 1950, 250, 70), ("ripples", 400, 2040, 260, 72), ("hills", 1000, 2090, 250, 70), ("ripples", 120, 2150, 240, 74),
    )
    for i, (name, cx, cy, r, h) in enumerate(ripples):
        near = (cy - HORIZON) / 600
        way = 1 if i % 2 else -1
        p.lens(name, cx + way * (50 + 90 * near) * left, cy + 5 * near * math.sin(wave + i), r * (1 + 0.16 * math.sin(wave + i * 1.7) * left), h * (1 + 0.12 * math.sin(wave * 1.3 + i)))
    # the moon's path, which shimmers as the water moves under it
    path = ((1532, 72, 38), (1592, 130, 44), (1662, 84, 48), (1738, 172, 54), (1824, 110, 60), (1916, 214, 66), (2016, 142, 70), (2116, 236, 74))
    for i, (cy, r, h) in enumerate(path):
        sway = (14 + 7 * i) * math.sin(wave * 1.25 + i * 1.3)
        wide = 1 + (0.1 + 0.34 * left) * math.sin(wave * 1.25 + i * 2.1)
        p.lens("moonlight" if i % 2 == 0 else "glow", 760 + (-6, 22, -34, 10, 40, -18, 30, 0)[i] + sway, cy, r * wide, h)


def boat(p, left, wave):
    bx, by = -130 * left, 6 * math.sin(wave * 1.1)
    p.lens("hills", 385 + bx, 1938, 196 + 12 * math.sin(wave), 50)
    lean = math.radians(0.6 + 2.2 * math.sin(wave * 1.1 + 0.8) * (0.25 + 0.75 * left))

    def at(points):
        return turned([(x + bx, y + 600 + by) for x, y in points], 390 + bx, 1932 + by, lean)

    p.shape("shore", at(curve([(245, 1262), (390, 1284), (538, 1256), (496, 1328), (390, 1342), (286, 1330)], closed=True)))
    p.shape("moonlight", at(curve([(372, 1262), (384, 1180), (376, 1098)]) + curve([(376, 1098), (450, 1170), (492, 1256)]) + [(430, 1266)]))


def bank(p, left, wave):
    p.below("shore", [(-9, 2290), (160, 2250), (360, 2335), (600, 2376), (840, 2335), (1040, 2274), (W + 9, 2244)])
    p.below((16, 30, 52), [(-9, 2440), (200, 2412), (420, 2462), (640, 2490), (880, 2466), (1080, 2424), (W + 9, 2406)])
    for i, (bx, by, tx, ty, w) in enumerate(((118, 2340, 100, 1880, 18), (212, 2340, 204, 2110, 15), (965, 2370, 925, 1990, 16), (1066, 2350, 1080, 1800, 18))):
        tx += (by - ty) / 460 * (20 * left + 5) * math.sin(wave * 0.9 + i * 0.5)
        mx, my = (bx + tx) / 2 + (tx - bx) * 0.1, (by + ty) / 2
        p.shape("shore", curve([(bx - w * 0.8, by), (mx - w * 0.5, my), (tx - 4, ty)]) + curve([(tx + 4, ty), (mx + w * 0.5, my), (bx + w * 0.8, by)]))
        hx = tx + (mx - tx) * 0.36
        hy, hr = ty + (by - ty) * 0.2, (by - ty) * 0.125
        tilt = math.atan2(mx - tx, my - ty)
        p.shape("shore", turned([(hx + w * math.cos(a), hy + hr * math.copysign(abs(math.sin(a)) ** 0.8, math.sin(a))) for a in np.linspace(0, 2 * math.pi, 60)], hx, hy, -tilt))


def frame(f):
    """`left` is how much of the way is still to go: quick at first, then coming to rest on the still."""
    u = f / (FRAMES - 1)
    left = (1 - u) ** 1.7
    wave = -2 * math.pi * 0.8 * left
    p = Page()
    sky(p, left, wave)
    water(p, left, wave)
    boat(p, left, wave)
    bank(p, left, wave)
    return p.image.resize((W, H), Image.LANCZOS)


def save(job):
    folder, f = job
    frame(f).save(os.path.join(folder, f"{f:02d}.png"), compress_level=1)


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    with Pool() as pool:
        pool.map(save, [(sys.argv[1], f) for f in (map(int, sys.argv[2:]) if sys.argv[2:] else range(FRAMES))])
