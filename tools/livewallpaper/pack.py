"""Packs frames as a Live Photo an iPhone takes for a moving Lock Screen, without a Mac.

    python3 tools/livewallpaper/night.py frames/
    python3 tools/livewallpaper/pack.py frames/ "Moonlit lake" out/

Writes "<name>.zip". On the iPhone: tap it in Files, tap the .pvt that comes out, then Share, Save to Photos.
Needs Pillow and ffmpeg with x264.

Apple doesn't publish what the Lock Screen accepts. This follows nielsvanrijn/iOS-wallpapers, which found by trying: 60 frames
a second, 48 of them, at most 1920 pixels tall, the still on the last frame, and a real Live Photo's two metadata tracks.
template.json holds those tracks and the boxes round them (from that project, MIT License); this fills in the video.
"""
import base64
import io
import json
import os
import struct
import subprocess
import sys
import tempfile
import time
import uuid
import zipfile

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "template.json")) as file:
    TEMPLATE = {k: base64.b64decode(v) for k, v in json.load(file).items() if k != "from"}
FPS, TICKS, TALLEST = 60, 10, 1920  # ten ticks of 1/600 s to a frame
HOLDERS = {"moov", "trak", "edts", "mdia", "minf", "dinf", "stbl", "tapt", "gmhd", "meta", "udta"}
FIELDS = {"stsd": 8, "avc1": 78}  # boxes with fields of their own before what they hold
PLIST = b"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>PFVideoComplementMetadataVersionKey</key><string>1</string></dict></plist>
"""


class Box:
    def __init__(self, kind, head, kids=None):
        self.kind, self.head, self.kids = kind, bytearray(head), kids

    def bytes(self):
        body = bytes(self.head) + b"".join(k.bytes() for k in self.kids or [])
        return struct.pack(">I4s", len(body) + 8, self.kind.encode("latin1")) + body

    def at(self, *path):
        box = self
        for kind in path:
            box = next(k for k in box.kids if k.kind == kind)
        return box

    def put(self, form, offset, *values):
        struct.pack_into(form, self.head, offset, *values)


def boxes(data):
    out, o = [], 0
    while o + 8 <= len(data):
        size, kind = struct.unpack_from(">I4s", data, o)
        if size < 8:
            break
        kind, body = kind.decode("latin1"), data[o + 8:o + size]
        if kind in HOLDERS or kind in FIELDS:
            n = FIELDS.get(kind, 0)
            out.append(Box(kind, body[:n], boxes(body[n:])))
        else:
            out.append(Box(kind, body))
        o += size
    return out


def words(*values):
    return struct.pack(f">{len(values)}I", *(v & 0xFFFFFFFF for v in values))


def encode(frames, width, height):
    """H.264 without reordered frames: its settings (avcC), and each frame's bytes."""
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "v.mp4")
        subprocess.run(
            ["ffmpeg", "-v", "error", "-framerate", str(FPS), "-i", os.path.join(frames, "%02d.png"),
             "-vf", f"scale={width}:{height}:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=yuv420p",
             "-c:v", "libx264", "-profile:v", "high", "-level", "4.2", "-preset", "slow", "-crf", "14", "-maxrate", "20M", "-bufsize", "20M",
             "-bf", "0", "-g", "30", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv", path],
            check=True)
        found = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "packet=pos,size,flags", "-of", "json", path], check=True, capture_output=True)
        with open(path, "rb") as f:
            data = f.read()
    packets = json.loads(found.stdout)["packets"]
    samples = [(data[int(p["pos"]):int(p["pos"]) + int(p["size"])], "K" in p["flags"]) for p in packets]
    moov = next(b for b in boxes(data) if b.kind == "moov")
    avcc = moov.at("trak", "mdia", "minf", "stbl", "stsd", "avc1", "avcC").head
    return bytes(avcc), samples


def movie(avcc, samples, width, height, name):
    moov = boxes(TEMPLATE["MOOV"])[0]
    video, info, still = [k for k in moov.kids if k.kind == "trak"]
    video.at("tkhd").put(">II", 76, width << 16, height << 16)
    for edge in video.at("tapt").kids:
        edge.put(">II", 4, width << 16, height << 16)
    table = video.at("mdia", "minf", "stbl")
    picture = table.at("stsd", "avc1")
    picture.put(">HH", 24, width, height)
    picture.at("avcC").head = bytearray(avcc)
    n = len(samples)
    keys = [i + 1 for i, (_, key) in enumerate(samples) if key]
    table.kids = [k for k in table.kids if k.kind not in {"stts", "ctts", "cslg", "sdtp", "stss", "stsc", "stsz", "stco"}] + [
        Box("stts", words(0, 1, n, TICKS)),
        Box("stss", words(0, len(keys), *keys)),
        Box("stsc", words(0, 1, 1, n, 1)),
        Box("stsz", words(0, 0, n, *(len(s) for s, _ in samples))),
        Box("stco", words(0, 1, 0)),
    ]
    video.at("edts", "elst").put(">I", 12, 0)  # nothing is reordered, so it starts at its start
    # the marker waits, then names the last frame as the still
    still.at("tkhd").put(">I", 20, (n - 1) * TICKS + 1)
    still.at("edts", "elst").put(">I", 8, (n - 1) * TICKS)
    moov.at("meta", "ilst").head[-36:] = name.encode()

    film = b"".join(s for s, _ in samples)
    start = len(TEMPLATE["HEAD"]) + 8
    for track, offset in ((video, 0), (info, len(film)), (still, len(film) + len(TEMPLATE["LIVE_PHOTO_INFO"]))):
        track.at("mdia", "minf", "stbl", "stco").put(">I", 8, start + offset)
    data = film + TEMPLATE["LIVE_PHOTO_INFO"] + TEMPLATE["STILL_IMAGE_TIME"]
    return TEMPLATE["HEAD"] + struct.pack(">I4s", len(data) + 8, b"mdat") + data + moov.bytes()


def photo(path, name):
    """The still, with the name that pairs it with its movie in Apple's maker note."""
    image = Image.open(path).convert("RGB")
    out = io.BytesIO()
    image.save(out, "JPEG", quality=95, subsampling=0)
    exif = bytearray(TEMPLATE["EXIF"])
    struct.pack_into(">I", exif, 0x52, image.width)
    struct.pack_into(">I", exif, 0x5E, image.height)
    exif[0x86:0x86 + 36] = name.encode()
    jpeg = out.getvalue()
    return jpeg[:2] + bytes(exif) + jpeg[2:]


def main():
    frames, title, folder = sys.argv[1:]
    last = sorted(f for f in os.listdir(frames) if f.endswith(".png"))
    if len(last) != 48:
        sys.exit(f"the template's tracks are for 48 frames, not {len(last)}")
    w, h = Image.open(os.path.join(frames, last[-1])).size
    fit = min(1, TALLEST / h)
    width, height = 2 * round(w * fit / 2), 2 * round(h * fit / 2)
    name = str(uuid.uuid4()).upper()
    avcc, samples = encode(frames, width, height)
    film, still = movie(avcc, samples, width, height, name), photo(os.path.join(frames, last[-1]), name)
    os.makedirs(folder, exist_ok=True)
    # not compressed, as Files opens it at once into the one Live Photo
    with zipfile.ZipFile(os.path.join(folder, title + ".zip"), "w", zipfile.ZIP_STORED) as z:
        z.mkdir(f"{title}.pvt", 0o755)
        for file, data in ((f"{title}.JPG", still), ("metadata.plist", PLIST), (f"{title}.MOV", film)):
            entry = zipfile.ZipInfo(f"{title}.pvt/{file}", time.localtime()[:6])
            entry.external_attr = 0o100644 << 16
            z.writestr(entry, data)
    print(f"{title}.zip: {len(film) // 1024} KB of film at {width}x{height}, {len(still) // 1024} KB still, {name}")


if __name__ == "__main__":
    main()
