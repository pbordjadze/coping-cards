"""For watch.sh: a sheet of the lines, each over the toy as it was then, and a count of flashes.

A flash is WCAG 2.3.1's: a pair of opposite changes of 10% or more of relative luminance, the darker below 0.80. More
than three in a second, over more than a tenth of the screen at once, fails. (A tenth is stricter than the rule's area.)
So does a jump in the whole picture's light from one frame to the next, since nothing here should startle.
"""
import glob, json, sys
import numpy as np
from PIL import Image, ImageDraw

med, out = json.load(open(sys.argv[1])), sys.argv[2]
shots = sorted(glob.glob(out + "/play/*.png"))
w, h, across = 236, 512, 8
sheet = Image.new("RGB", (across * w, -(-len(shots) // across) * (h + 48)), "black")
for i, (f, l) in enumerate(zip(shots, med["lines"])):
    x, y = i % across * w, i // across * (h + 48)
    sheet.paste(Image.open(f).convert("RGB").resize((w, h)), (x, y))
    words, rows = l["say"].split(), [""]
    for word in words:
        if len(rows[-1]) + len(word) > 36:
            rows.append("")
        rows[-1] += word + " "
    ImageDraw.Draw(sheet).text((x + 4, y + h + 2), "\n".join(rows), fill="white")
sheet.save(out + "/sheet.png")


def luminance(f):
    a = np.asarray(Image.open(f).convert("RGB").resize((48, 104), Image.BOX), dtype=np.float32) / 255
    a = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
    return a @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


films = sorted(glob.glob(out + "/small/film/*.png"), key=lambda f: int(f.split("/")[-1][:-4]))
first = luminance(films[0])
low, high, way = first.copy(), first.copy(), np.zeros(first.shape, int)
turns = np.zeros((len(films), *first.shape), bool)
jump, when, was = 0.0, 0, first
for n, f in enumerate(films):
    v = luminance(f)
    if abs(v.mean() - was.mean()) > jump:
        jump, when = abs(v.mean() - was.mean()), n
    was = v
    low, high = np.minimum(low, v), np.maximum(high, v)
    up, down = (v - low >= 0.1) & (low < 0.8) & (way <= 0), (high - v >= 0.1) & (v < 0.8) & (way >= 0)
    turns[n] = up | down
    way = np.where(up, 1, np.where(down, -1, way))
    low, high = np.where(up | down, v, low), np.where(up | down, v, high)
    # going on the same way only moves the far end
    low, high = np.where(way < 0, np.minimum(low, v), low), np.where(way > 0, np.maximum(high, v), high)
ran = np.cumsum(np.concatenate([np.zeros((1, *first.shape), int), turns]), axis=0)
per = ran[30:] - ran[:-30]
area = (per > 6).mean(axis=(1, 2))
print(f"{len(films)} frames; most changes of light anywhere in a second: {per.max()} (two make a flash)")
print(f"most of the screen flashing over three times in one second: {100 * area.max():.1f}%")
print(f"most the whole picture's light changes from one frame to the next: {100 * jump:.1f}%, at {when / 30:.1f} s")
sys.exit(int(area.max() > 0.1 or jump > 0.03))
