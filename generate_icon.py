import json
import math
import os
import struct
import zlib

OUT_DIR = "Assets.xcassets/AppIcon.appiconset"
os.makedirs(OUT_DIR, exist_ok=True)


def make_png(size: int, rgba_bytes: bytearray) -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw_rows = bytearray()
    row_len = size * 4
    for y in range(size):
        raw_rows.append(0)
        start = y * row_len
        raw_rows.extend(rgba_bytes[start:start + row_len])

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw_rows), level=6)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def render_icon(size: int) -> bytes:
    buf = bytearray(size * size * 4)
    cx = (size - 1) / 2.0
    cy = (size - 1) / 2.0
    outer_r = size * 0.30
    inner_r = size * 0.085

    for y in range(size):
        ny = y / max(1, size - 1)
        for x in range(size):
            nx = x / max(1, size - 1)
            bg_r = int(18 + 18 * nx)
            bg_g = int(20 + 24 * ny)
            bg_b = int(34 + 36 * (1.0 - ny * 0.4))

            dx = x - cx
            dy = y - cy
            angle = math.atan2(dy, dx)
            dist = math.hypot(dx, dy)

            star_factor = abs(math.cos(2.0 * angle)) ** 1.6
            star_r = inner_r + (outer_r - inner_r) * star_factor

            idx = (y * size + x) * 4
            if dist <= star_r:
                t = max(0.0, min(1.0, (x + y) / (2.0 * size)))
                r = int(78 + (168 - 78) * t)
                g = int(138 + (112 - 138) * t)
                b = int(248 + (245 - 248) * t)
                buf[idx:idx + 4] = bytes([r, g, b, 255])
            else:
                buf[idx:idx + 4] = bytes([bg_r, bg_g, bg_b, 255])

    return make_png(size, buf)


icon_1024 = render_icon(1024)
with open(os.path.join(OUT_DIR, "Icon-1024.png"), "wb") as f:
    f.write(icon_1024)

for px, name in [(120, "Icon-60@2x.png"), (180, "Icon-60@3x.png")]:
    step = px / 1024.0
    small_buf = bytearray(px * px * 4)
    for y in range(px):
        sy = min(1023, int((y + 0.5) / step))
        for x in range(px):
            sx = min(1023, int((x + 0.5) / step))
            src_i = (sy * 1024 + sx) * 4
            dst_i = (y * px + x) * 4
            small_buf[dst_i:dst_i + 4] = icon_1024[src_i:src_i + 4]
    with open(os.path.join(OUT_DIR, name), "wb") as f:
        f.write(make_png(px, small_buf))

contents = {
    "images": [
        {"size": "60x60", "idiom": "iphone", "filename": "Icon-60@2x.png", "scale": "2x"},
        {"size": "60x60", "idiom": "iphone", "filename": "Icon-60@3x.png", "scale": "3x"},
        {"size": "1024x1024", "idiom": "ios-marketing", "filename": "Icon-1024.png", "scale": "1x"}
    ],
    "info": {"version": 1, "author": "xcode"}
}

with open(os.path.join(OUT_DIR, "Contents.json"), "w") as f:
    json.dump(contents, f, indent=2)
