"""The boards over the shops of Nairobi, from data/names/nairobi_shops.json: python world/city/source/paint_nairobi_signs.py
assets/buildings/nairobi_signs.png, 4 by 15 boards. Board n has the trade n % 12, as the pictures in shop_windows.jpg have it."""
import json
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
W, H, FINE = 512, 96, 3
FONTS = ["arialbd.ttf", "georgiab.ttf", "trebucbd.ttf", "verdanab.ttf", "impact.ttf", "timesbd.ttf", "BRITANIC.TTF", "COOPBL.TTF", "seguibl.ttf", "calibrib.ttf"]
BOARDS = [("0b5d3b", "fff6d6", "f2b61f"), ("7a1420", "ffffff", "f3c44a"), ("12305e", "ffffff", "7cc4f2"), ("f4f1e8", "0a6b46", "c02a22"), ("f2b61f", "14233f", "8c1c1c"),
          ("2a1a12", "f3dfb4", "e08a2c"), ("f6f3ec", "1c1c1e", "c02a22"), ("8c1c1c", "ffe9a8", "ffffff"), ("4a1d4f", "ffd9ec", "f3c44a"), ("0f6f8c", "ffffff", "ffe36b"),
          ("d9571c", "fff6e0", "2a1208"), ("1b1d22", "ffffff", "f08a1c")]


def font(name, size):
    try:
        return ImageFont.truetype(name, size)
    except OSError:
        return ImageFont.truetype("arialbd.ttf", size)


def fitted(name, text, size, wide):
    while font(name, size).getlength(text) > wide:
        size -= 2
    return font(name, size)


trades = json.load(open(os.path.join(ROOT, "data", "names", "nairobi_shops.json"), encoding="utf8"))
sheet = Image.new("RGB", (W * 4, H * 15))
for n in range(60):
    name, line = trades[n % 12]["names"][n // 12]
    ground, ink, second = ("#" + colour for colour in BOARDS[(n * 5 + n // 12 * 3) % 12])
    board = Image.new("RGB", (W * FINE, H * FINE), ground)
    pen = ImageDraw.Draw(board)
    face = FONTS[(n * 7 + n // 12) % len(FONTS)]
    text = name.upper() if n % 3 == 0 else name
    middle = W * FINE // 2
    if n % 4 == 3:
        pen.rectangle((0, H * FINE * 0.70, W * FINE, H * FINE), fill=second)
    pen.text((middle, H * FINE * 0.37), text, font=fitted(face, text, 54 * FINE, 0.90 * W * FINE), fill=ink, anchor="mm")
    pen.text((middle, H * FINE * 0.82), line, font=fitted("arialbd.ttf", line, 20 * FINE, 0.8 * W * FINE), fill=ground if n % 4 == 3 else second, anchor="mm")
    sheet.paste(board.resize((W, H), Image.LANCZOS), (n % 4 * W, n // 4 * H))
sheet.save(os.path.join(ROOT, "assets", "buildings", "nairobi_signs.png"), optimize=True)
