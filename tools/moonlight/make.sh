#!/bin/bash
# Draws the meditation's picture (lake.py) and makes the painting the app ships, App/Meditations/lake.pbnt, and its tile.
# Needs Pillow, numpy, and Paint by Moonlight's `pbn` (swift build -c release --product pbn) at ci/moonlight.sh's commit:
#     tools/moonlight/make.sh path/to/pbn
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 tools/moonlight/lake.py "$T/lake.ppm"
"$1" trace "$T/lake.ppm" "$T/out" --smooth 1 > /dev/null
"$1" check "$T/out/template.pbnt"
"$1" names "$T/out/template.pbnt" --seed 24
cp "$T/out/template.pbnt" App/Meditations/lake.pbnt
mkdir -p App/Assets.xcassets/lake{,-whole}.imageset
python3 - "$T/out/raster.ppm" <<'P'
import json, sys
from PIL import Image
Image.open(sys.argv[1]).crop((130, 30, 1130, 1030)).resize((640, 640), Image.LANCZOS).save("App/Assets.xcassets/lake.imageset/lake.jpg", quality=88)
Image.open(sys.argv[1]).save("App/Assets.xcassets/lake-whole.imageset/lake-whole.jpg", quality=86)
for name in ("lake", "lake-whole"):
    json.dump({"images": [{"filename": name + ".jpg", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}, open(f"App/Assets.xcassets/{name}.imageset/Contents.json", "w"))
P
