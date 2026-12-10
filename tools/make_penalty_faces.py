"""Builds the +2 (per colour) and Wild +4 card faces from the existing ones.

Takes <colour>_skip.png / wild.png, paints the centre art and the bottom word out (each row
interpolated across from the paper on both sides, plus a little grain), then draws the new
mark in the card's own ink. Run from the project root:  python tools/make_penalty_faces.py
"""
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FACES = "assets/cards/faces/"
RYE = "assets/fonts/Rye-Regular.ttf"
FELL = "assets/fonts/IMFellEnglish-Regular.ttf"
random.seed(7)


def erase(im, box):
    x0, y0, x1, y1 = box
    px = im.load()
    for y in range(y0, y1):
        a = px[x0 - 1, y]
        b = px[x1, y]
        for x in range(x0, x1):
            t = (x - x0) / float(x1 - x0)
            g = random.randint(-3, 3)
            px[x, y] = tuple(int(a[i] * (1 - t) + b[i] * t) + g for i in range(3)) + (255,)


def ink_of(im, box):
    x0, y0, x1, y1 = box
    best = []
    for y in range(y0, y1, 2):
        for x in range(x0, x1, 2):
            r, g, b, _ = im.getpixel((x, y))
            mx, mn = max(r, g, b), min(r, g, b)
            if mx - mn > 70 and mx < 235:
                best.append((r, g, b))
    best.sort(key=lambda c: sum(c))
    return best[len(best) // 2]


def mark(im, text, ink, size, center, outline, shade):
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(RYE, size)
    w = d.textlength(text, font=f)
    x = center[0] - w / 2
    y = center[1] - size * 0.62
    # a hand-printed look: a darker offset shadow, a stroke, the ink
    d.text((x + 3, y + 4), text, font=f, fill=shade)
    d.text((x, y), text, font=f, fill=ink, stroke_width=3, stroke_fill=outline)


def mini_cards(im, center, ink, paper, count):
    # small stacked cards behind the number: what you are made to draw
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    for i in range(count):
        ang = -18 + i * (36 / max(count - 1, 1))
        card = Image.new("RGBA", (54, 76), (0, 0, 0, 0))
        cd = ImageDraw.Draw(card)
        cd.rounded_rectangle((1, 1, 52, 74), 6, fill=paper, outline=ink, width=3)
        cd.rounded_rectangle((7, 7, 46, 68), 4, outline=ink, width=1)
        card = card.rotate(ang, expand=True, resample=Image.BICUBIC)
        layer.alpha_composite(card, (int(cx - card.width / 2 + (i - (count - 1) / 2) * 16), int(cy - card.height / 2 - 6)))
    im.alpha_composite(layer)


for colour in ["red", "yellow", "green", "blue"]:
    im = Image.open(FACES + colour + "_skip.png").convert("RGBA")
    ink = ink_of(im, (60, 80, 175, 190))
    dark = tuple(int(c * 0.45) for c in ink) + (255,)
    erase(im, (50, 72, 184, 200))
    erase(im, (64, 214, 170, 244))
    paper = im.getpixel((116, 120))
    mini_cards(im, (116, 128), ink + (255,), paper, 2)
    mark(im, "+2", ink + (255,), 78, (116, 140), dark, (0, 0, 0, 70))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(FELL, 16)
    w = d.textlength("ROBA DOS", font=f)
    d.text((116 - w / 2, 222), "ROBA DOS", font=f, fill=dark)
    im.save(FACES + colour + "_draw2.png")

im = Image.open(FACES + "wild.png").convert("RGBA")
erase(im, (52, 72, 182, 200))
bone = (236, 226, 200, 255)
blood = (150, 24, 18, 255)
cols = [(176, 34, 28), (214, 168, 52), (66, 128, 70), (52, 92, 160)]
for i, c in enumerate(cols):
    card = Image.new("RGBA", (46, 66), (0, 0, 0, 0))
    cd = ImageDraw.Draw(card)
    cd.rounded_rectangle((1, 1, 44, 64), 5, fill=(232, 220, 192, 255), outline=c + (255,), width=4)
    card = card.rotate(-27 + i * 18, expand=True, resample=Image.BICUBIC)
    im.alpha_composite(card, (int(116 - card.width / 2 + (i - 1.5) * 20), int(128 - card.height / 2 - 4)))
mark(im, "+4", bone, 80, (116, 142), blood, (0, 0, 0, 150))
im.save(FACES + "wild_draw4.png")
print("ok")
