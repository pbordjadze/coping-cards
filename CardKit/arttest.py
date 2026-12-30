"""Checks shine and shadow removal against the truth. python3 arttest.py <painting.png> <out folder>
Makes three made-up shots of one painting (each shifted, bent, lit and shining differently) and a blank sheet, runs
cardtool art, and prints how far each result is from the painting (mean difference, 0 to 255). Writes a sheet to look at."""
import subprocess, sys, pathlib
import cv2, numpy as np
src, out = sys.argv[1], pathlib.Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
tool = pathlib.Path(__file__).parent / '.build/release/cardtool'
rng = np.random.default_rng(4)
art = cv2.resize(cv2.imread(src), (1800, 1200), interpolation=cv2.INTER_AREA).astype(np.float32) / 255
H, W = art.shape[:2]; yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
lin = lambda v: np.where(v <= .04045, v / 12.92, ((v + .055) / 1.055) ** 2.4)
srgb = lambda v: np.where(v <= .0031308, v * 12.92, 1.055 * np.clip(v, 1e-9, None) ** (1 / 2.4) - .055)
warm = np.float32([.80, .93, 1.0])  # b, g, r
shadow = 1 - .5 / (1 + np.exp(-((xx - W * .62) + (yy - H * .4) * .5) / 70))
light = (.9 - .35 * yy / H)[..., None] * shadow[..., None] * warm
def shot(paint, i, shine):
    d = rng.uniform(-9, 9, (4, 2)) if i else np.zeros((4, 2)); c = np.float32([[0, 0], [W, 0], [W, H], [0, H]])
    v = lin(paint) * light * (1 + .06 * i)
    if shine:
        for k in range(2):
            cx, cy = W * (.25 + .27 * i + .1 * k) % W, H * (.3 + .4 * k); v = v + (1.1 * np.exp(-(((xx - cx) / 120) ** 2 + ((yy - cy) / 60) ** 2) ** 1.5))[..., None]
    v = cv2.warpPerspective(np.float32(v), cv2.getPerspectiveTransform(c, np.float32(c + d)), (W, H), borderMode=cv2.BORDER_REPLICATE)
    return np.uint8(np.clip(srgb(np.clip(v, 0, 1)) + rng.normal(0, .008, v.shape), 0, 1) * 255 + .5)
shots = [shot(art, i, True) for i in range(3)]; clean = shot(art, 0, False); blank = shot(np.full_like(art, .97), 0, False)
for n, p in [('a', shots[0]), ('b', shots[1]), ('c', shots[2]), ('blank', blank)]: cv2.imwrite(str(out / f'{n}.ppm'), p)
def pam(p):
    b = open(p, 'rb').read(); i = b.index(b'ENDHDR\n') + 7; return np.frombuffer(b[i:], np.uint8).reshape(H, W, 4)[..., 2::-1]
def run(name, blank, *more):
    print(subprocess.run([tool, 'art', out / 'a.ppm', out / f'{name}.pam', blank, *more], capture_output=True, text=True).stdout.strip()); return pam(out / f'{name}.pam')
b, c = out / 'b.ppm', out / 'c.ppm'
d = lambda p, q: float(np.abs(p.astype(int) - q.astype(int)).mean())
truth = np.uint8(srgb(np.clip(lin(art) / lin(np.float32(.97)) * .94, 0, 1)) * 255 + .5)
one, two, full = run('two', '-', b), run('three', '-', b, c), run('full', out / 'blank.ppm', b, c)
print(f'shine: first shot {d(shots[0], clean):.2f}, two shots {d(one, clean):.2f}, three {d(two, clean):.2f} from the same light without shine')
print(f'light: first shot {d(shots[0], truth):.2f}, all of it {d(full, truth):.2f} from the painting')
cv2.imwrite(str(out / 'sheet.jpg'), np.vstack([np.hstack([shots[0], two]), np.hstack([full, truth])])[::2, ::2])
