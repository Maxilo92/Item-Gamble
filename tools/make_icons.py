#!/usr/bin/env python3
"""Setzt aus den Blender-Bildern (tools/graphics/coins.py) und Vanilla-Grafiken die Dateien der Mod zusammen.

    python tools/make_icons.py <Ordner mit gamble.png und emblem.png>

  graphics/technology/item-gamble.png   Münzen und Würfel, 256 px
  graphics/technology/constant-luck.png Ecksymbol der Glücks-Forschung
  graphics/entity/contract-chest.png    Stahlkiste mit Messingrahmen und Münze auf dem Deckel
  graphics/icons/contract-chest.png     dasselbe als Symbol mit Mipmaps
  thumbnail.png                         144 px fürs Mod-Portal
"""
import colorsys
import pathlib
import sys

from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASE = pathlib.Path(r"C:\Program Files (x86)\Steam\steamapps\common\Factorio\data\base\graphics")
RAW = pathlib.Path(sys.argv[1])


def trimmed(name):
    im = Image.open(RAW / name).convert("RGBA")
    return im.crop(im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())


def fit(im, w, h):
    k = min(w / im.width, h / im.height)
    return im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)


def drop_shadow(im, size, pos, blur, alpha, shift):
    sh = Image.new("RGBA", size, (0, 0, 0, 0))
    a = im.getchannel("A").point(lambda v: v * alpha // 255)
    sh.paste(Image.merge("RGBA", (*[Image.new("L", im.size, 0)] * 3, a)), (pos[0] + shift, pos[1] + shift))
    return sh.filter(ImageFilter.GaussianBlur(blur))


def save(im, path):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, optimize=True)


def technology():
    pile = fit(trimmed("gamble.png"), 236, 236)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    pos = ((256 - pile.width) // 2, (256 - pile.height) // 2)
    im = Image.alpha_composite(im, drop_shadow(pile, im.size, pos, 5, 170, 4))
    im.alpha_composite(pile, pos)
    save(im, "graphics/technology/item-gamble.png")


def luck():
    """Ecksymbol im Stil der Vanilla-Technologien: Kleeblatt mit gelbem Plus"""
    k = 8
    im = Image.new("RGBA", (128 * k, 128 * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def leaves(grow, fill):
        for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            # ein Herz je Blatt: zwei Kreise außen, die Spitze in der Mitte
            for ox, oy in ((0, 15), (15, 0)):
                x, y, r = 56 + sx * (ox + 9), 56 + sy * (oy + 9), 11 + grow
                d.ellipse([(x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k], fill=fill)
        d.line([(58 * k, 58 * k), (48 * k, 94 * k)], fill=fill, width=round((6 + 2 * grow) * k))
        r = 3 + grow
        d.ellipse([(48 - r) * k, (94 - r) * k, (48 + r) * k, (94 + r) * k], fill=fill)
        d.rectangle([(44 - grow) * k, (44 - grow) * k, (68 + grow) * k, (68 + grow) * k], fill=fill)

    def plus(grow, fill):
        for w, h in ((5, 13), (13, 5)):
            d.rounded_rectangle([(88 - w - grow) * k, (88 - h - grow) * k, (88 + w + grow) * k, (88 + h + grow) * k], 1.5 * k, fill=fill)

    leaves(5, (0, 0, 0, 255))
    leaves(0, (92, 214, 40, 255))
    for a, b in (((56, 22), (56, 90)), ((22, 56), (90, 56))):
        d.line([(a[0] * k, a[1] * k), (b[0] * k, b[1] * k)], fill=(0, 0, 0, 255), width=5 * k)
    plus(5, (0, 0, 0, 255))
    plus(0, (255, 204, 60, 255))
    save(im.resize((128, 128), Image.LANCZOS), "graphics/technology/constant-luck.png")


def brass(px):
    """Helligkeit und Körnung bleiben, nur der Farbton wird Messing."""
    r, g, b, a = px
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    r, g, b = colorsys.hls_to_rgb(0.118, min(1, l * 1.04), max(s, 0.52))
    return round(r * 255), round(g * 255), round(b * 255), a


def chest(im, rim, bar, coin_box):
    """rim: Rahmenbreite außen, bar: (y0, y1) der Kante zwischen Deckel und Front"""
    im = im.copy()
    p = im.load()
    x0, y0, x1, y1 = im.getchannel("A").point(lambda a: 255 if a > 60 else 0).getbbox()
    for y in range(im.height):
        for x in range(im.width):
            if p[x, y][3] and (x < x0 + rim or x >= x1 - rim or y < y0 + rim or y >= y1 - rim or bar[0] <= y < bar[1]):
                p[x, y] = brass(p[x, y])
    cx, cy, w = coin_box
    coin = fit(trimmed("emblem.png"), w, w)
    coin = ImageEnhance.Contrast(coin.filter(ImageFilter.UnsharpMask(1, 90, 0))).enhance(1.12)
    pos = (round(cx - coin.width / 2), round(cy - coin.height / 2))
    shade = drop_shadow(coin, im.size, pos, 1.2, 230, 1)
    shade.putalpha(ImageChops.multiply(shade.getchannel("A"), im.getchannel("A")))
    im.alpha_composite(shade)
    im.alpha_composite(coin, pos)
    return im


def contract_chest():
    save(chest(Image.open(BASE / "entity/steel-chest/steel-chest.png").convert("RGBA"), 6, (33, 43), (32, 20, 29)),
         "graphics/entity/contract-chest.png")
    icon = chest(Image.open(BASE / "icons/steel-chest.png").convert("RGBA").crop((0, 0, 64, 64)), 6, (33, 38), (32.5, 19, 30))
    strip = Image.new("RGBA", (120, 64), (0, 0, 0, 0))
    x = 0
    for size in (64, 32, 16, 8):
        strip.paste(icon.resize((size, size), Image.LANCZOS), (x, 0))
        x += size
    save(strip, "graphics/icons/contract-chest.png")


def thumbnail():
    k = 4
    n = 144 * k
    im = Image.new("RGBA", (n, n), (38, 37, 37, 255))
    glow = Image.new("L", (n, n), 0)
    ImageDraw.Draw(glow).ellipse([n * .08, n * .12, n * .92, n * .96], fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(n * .13))
    im = Image.composite(Image.new("RGBA", (n, n), (150, 92, 30, 255)), im, glow)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, n - 1, n - 1], outline=(20, 19, 19, 255), width=2 * k)
    d.rectangle([2 * k, 2 * k, n - 1 - 2 * k, n - 1 - 2 * k], outline=(233, 160, 44, 255), width=2 * k)
    pile = fit(trimmed("gamble.png"), n * .88, n * .88)
    pos = ((n - pile.width) // 2, (n - pile.height) // 2)
    im.alpha_composite(drop_shadow(pile, im.size, pos, 5 * k, 220, 3 * k))
    im.alpha_composite(pile, pos)
    save(im.resize((144, 144), Image.LANCZOS).filter(ImageFilter.UnsharpMask(0.6, 60, 0)).convert("RGB"), "thumbnail.png")


technology()
luck()
contract_chest()
thumbnail()
