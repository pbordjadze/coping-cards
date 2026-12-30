#!/usr/bin/env bash
# Holds the app's scanning to the web page's: scans every photo in a folder with both and prints how far
# apart they are. Needs Swift, Node with Playwright, and Python with OpenCV.
#   compare.sh <folder of jpg photos> <out folder>
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; in="$(realpath "$1")"; mkdir -p "$2"; out="$(realpath "$2")"
swift build --package-path "$here" -c release 2>&1 | grep -E 'error|Compiling|Build' | tail -3
tool="$here/.build/release/cardtool"
node "$here/../../test/run.cjs" "$in" "$out/web" | sort
for f in "$in"/*.jpg "$in"/*.jpeg; do
  [ -e "$f" ] || continue
  n="$(basename "${f%.*}")"; case "$n" in card-*) continue ;; esac
  python3 -I -c "import cv2,sys; cv2.imwrite(sys.argv[2], cv2.imread(sys.argv[1]))" "$f" "$out/$n.ppm"
  echo "== $n"; "$tool" scan "$out/$n.ppm" "$out/$n"
  python3 -I - "$out" "$n" <<'P'
import cv2, sys, numpy as np
out, n = sys.argv[1:]
for look in ("raw", "photo", "clean", "graphic", "ink"):
    raw = open(f"{out}/{n}-{look}.pam", "rb").read(); head, data = raw.split(b"ENDHDR\n", 1)
    f = dict(l.split(" ") for l in head.decode().split("\n")[1:] if l)
    a = np.frombuffer(data, np.uint8).reshape(int(f["HEIGHT"]), int(f["WIDTH"]), 4)
    a = cv2.cvtColor(a, cv2.COLOR_RGBA2BGR); cv2.imwrite(f"{out}/{n}-{look}.png", a)
    b = cv2.imread(f"{out}/web/{n}-{look}.jpg")
    if a.shape != b.shape: print(look, "SIZES DIFFER", a.shape, b.shape); continue
    d = np.abs(a.astype(int) - b).max(2)
    print(f"{look}: mean {d.mean():.2f} of 255, {100 * (d > 40).mean():.2f}% of pixels off by more than 40")
P
done
