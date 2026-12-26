# The table display's letters (Pi2w/fonts.bin), from the app's own fonts (OFL): python3 -I tools/pico_fonts.py FONTS_DIR OUT
# One line of JSON: {name: {"h": height, "at": where its letters start, "from": first letter, "w": [each letter's width]}},
# then each letter as 4-bit greys (framebuf.GS4_HMSB), (width + 3) // 2 bytes a row: one dot of room either side.
import sys, json
from PIL import Image, ImageDraw, ImageFont
src, out = sys.argv[1:3]
SETS = {"small": ("IBMPlexSans", 500, 18, 32, 126), "mid": ("IBMPlexSans", 600, 23, 32, 126), "title": ("Lora", 700, 26, 32, 126),
        "name": ("Lora", 700, 34, 32, 126), "big": ("Lora", 700, 44, 32, 126), "huge": ("Lora", 700, 58, 32, 126), "clock": ("Lora", 700, 104, 48, 58)}
index, blob = {}, b""
for name, (face, weight, size, a, z) in SETS.items():
    f = ImageFont.truetype("%s/%s.ttf" % (src, face), size)
    axes = f.get_variation_axes()
    f.set_variation_by_axes([weight if b"eight" in x["name"] else x["default"] for x in axes])
    up, down = f.getmetrics()
    if name == "clock": up, down = -f.getbbox("0", anchor="ls")[1] + 2, 3
    x = {"h": up + down, "at": len(blob), "from": a, "w": []}
    for n in range(a, z + 1):
        w = round(f.getlength(chr(n)))
        wide = (w + 3) // 2 * 2
        im = Image.new("L", (wide, up + down), 0)
        ImageDraw.Draw(im).text((1, up), chr(n), 255, f, anchor="ls")
        px = [(v * 15 + 127) // 255 for v in im.tobytes()]
        blob += bytes(px[i] << 4 | px[i + 1] for i in range(0, len(px), 2))
        x["w"].append(w)
    index[name] = x
open(out, "wb").write(json.dumps(index, separators=(",", ":")).encode() + b"\n" + blob)
print(out, len(blob), "bytes of letters")
