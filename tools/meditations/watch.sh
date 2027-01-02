#!/bin/bash
# Plays a whole meditation on its real toy, without a Mac: the guide's hand as the app moves it, a picture of each line,
# the sound, and a count of flashes. For a toy, not a painting. `tools/meditations/watch.sh jellyfish <toy's check> <out>`
# The toy's check comes from terra-incognita at the commit in Toys/Cargo.toml: in its toys/, `cargo build --release -p
# jellylake --bin jellylake-check`. Needs Swift 6, Python with Pillow and NumPy, and a Vulkan driver (mesa-vulkan-drivers).
set -e
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$3"
out=$(cd "$3" && pwd)
rm -rf "$out/play" "$out/small"
swiftc -parse-as-library "$here/../../App/Meditation.swift" "$here/check.swift" -o "$out/check"
"$out/check" "$here/../.." "$1" > "$out/plan.json"
"$2" play "$out/plan.json" "$out/play" | grep -vi "^shot"
# every frame again, small, to count flashes in
python3 -I - "$out" <<'P'
import json, sys
p = json.load(open(sys.argv[1] + "/plan.json"))
p.update(size=[197, 426], ppp=0.5, audio=False, shots=[], film={"from": 0, "to": p["seconds"], "every": 1 / 30})
json.dump(p, open(sys.argv[1] + "/small.json", "w"))
P
"$2" play "$out/small.json" "$out/small" > /dev/null
python3 -I "$here/watch.py" "$here/../../App/Meditations/$1.json" "$out"
rm -rf "$out/small"
