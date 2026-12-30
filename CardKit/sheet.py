"""Lays the pieces `cardtool lift` wrote on one grey sheet, to look at.   sheet.py <prefix> <out.png>
or what `cardtool dress` made:   sheet.py dress <prefix> <out.png>"""
import cv2, glob, sys, numpy as np
def pam(f):
    head, data = open(f, "rb").read().split(b"ENDHDR\n", 1)
    d = dict(l.split(" ") for l in head.decode().split("\n")[1:] if l)
    return cv2.cvtColor(np.frombuffer(data, np.uint8).reshape(int(d["HEIGHT"]), int(d["WIDTH"]), 4), cv2.COLOR_RGBA2BGRA)
def dressed(prefix, out):
    """Everything `cardtool dress` made from one card, side by side."""
    import os
    g = lambda n: pam(f"{prefix}-{n}.pam") if os.path.exists(f"{prefix}-{n}.pam") else None
    screens = [g(n) for n in ("pieces-lock", "pieces-home", "scattered-lock", "whole-lock", "dark-lock")]
    faces = [[g(f"{f}-w{s}") for s in ("small", "medium", "large")] for f in ("card", "words", "sticker", "pattern")]
    sh = np.full((1960, 5 * 623 + 20, 3), 120, np.float32)
    def put(i, x, y, k):
        if i is None: return
        i = cv2.resize(i, None, fx=k, fy=k, interpolation=cv2.INTER_AREA); h, w = i.shape[:2]; a = i[..., 3:] / 255
        sh[y:y+h, x:x+w] = i[..., :3] * a + sh[y:y+h, x:x+w] * (1 - a)
    for n, i in enumerate(screens): put(i, 20 + n * 623, 20, 1)
    for n, (s, m, l) in enumerate(faces):
        x = 20 + n * 700; put(s, x, 1350, .5); put(m, x, 1630, .5); put(l, x + 280, 1350, .24)
    put(g("lockwidget"), 2820, 1400, .45)
    cv2.imwrite(out, cv2.resize(sh, None, fx=.6, fy=.6, interpolation=cv2.INTER_AREA))


if __name__ == "__main__":
    if sys.argv[1] == "dress": sys.exit(dressed(*sys.argv[2:]))
    ims = [pam(f) for f in sorted(glob.glob(sys.argv[1] + "-*-*.pam"), key=lambda f: int(f.split("-")[-2]))]
    H = sum(i.shape[0] + 16 for i in ims) + 16; W = max(i.shape[1] for i in ims) + 32
    sh = np.full((H, W, 3), 175, np.float32); y = 16
    for i in ims:
        a = i[..., 3:] / 255; h, w = i.shape[:2]; sh[y:y+h, 16:16+w] = i[..., :3] * a + sh[y:y+h, 16:16+w] * (1 - a); y += h + 16
    k = min(1, 1500 / max(H, W)); cv2.imwrite(sys.argv[2], cv2.resize(sh, None, fx=k, fy=k, interpolation=cv2.INTER_AREA))

