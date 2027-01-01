#!/usr/bin/env python3
"""Draw the small effect and HUD shapes (assets/shapes/*.png).

They follow the art direction: flat cel shading, a dark outline, little glow.
Most are white so the game can tint one shape for every element.

    python tools/build_shapes.py      # needs numpy, Pillow
"""
import math
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "shapes")
SS = 4  # supersampling
TAU = math.tau


class Pad:
    """A canvas in final pixels that draws at 4x and composites with alpha."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w * SS, h * SS))

    def paint(self, mask, fill, clip=None):
        """fill: (r,g,b,a 0..1) or callable(y 0..1) -> rgb for vertical gradients"""
        if clip is not None:
            mask = ImageChops.multiply(mask, clip)
        if callable(fill):
            ys = np.linspace(0, 1, self.h * SS)
            row = np.array([fill(y) for y in ys])[:, None, :].repeat(self.w * SS, 1)
            layer = Image.fromarray(row.round().astype(np.uint8), "RGB").convert("RGBA")
            a = 1.0
        else:
            layer = Image.new("RGBA", self.im.size, tuple(fill[:3]) + (255,))
            a = fill[3] if len(fill) > 3 else 1.0
        layer.putalpha(mask.point(lambda v: round(v * a)))
        self.im = Image.alpha_composite(self.im, layer)

    def mask(self):
        return Image.new("L", self.im.size)

    def poly(self, pts, fill, clip=None):
        m = self.mask()
        ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in pts], fill=255)
        self.paint(m, fill, clip)
        return m

    def discs(self, blobs, fill, grow=0, dx=0, dy=0, clip=None):
        m = self.mask()
        d = ImageDraw.Draw(m)
        for x, y, r in blobs:
            r += grow
            d.ellipse([(x + dx - r) * SS, (y + dy - r) * SS, (x + dx + r) * SS, (y + dy + r) * SS], fill=255)
        self.paint(m, fill, clip)
        return m

    def ring(self, x, y, r, width, fill):
        m = self.mask()
        d = ImageDraw.Draw(m)
        o, i = r + width / 2, r - width / 2
        d.ellipse([(x - o) * SS, (y - o) * SS, (x + o) * SS, (y + o) * SS], fill=255)
        d.ellipse([(x - i) * SS, (y - i) * SS, (x + i) * SS, (y + i) * SS], fill=0)
        self.paint(m, fill)

    def save(self, name):
        a = np.asarray(self.im).astype(np.float64)
        al = a[..., 3:] / 255
        pm = np.concatenate([a[..., :3] * al, a[..., 3:]], 2)
        pm = pm.reshape(self.h, SS, self.w, SS, 4).mean((1, 3))
        rgb = np.where(pm[..., 3:] > 0.5, pm[..., :3] / np.maximum(pm[..., 3:] / 255, 1e-6), 255)
        write(name, np.concatenate([rgb, pm[..., 3:]], 2))


def write(name, arr):
    Image.fromarray(np.clip(arr, 0, 255).round().astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))


def radial(name, w, h, stops, rgb=(255, 255, 255)):
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.hypot((xx + 0.5) / w * 2 - 1, (yy + 0.5) / h * 2 - 1)
    a = np.interp(r, [s[0] for s in stops], [s[1] for s in stops], right=stops[-1][1])
    if stops[-1][1] == 0:
        a[r >= 1] = 0
    write(name, np.dstack([np.full((h, w), c, float) for c in rgb] + [a * 255]))


def gradient(*stops):
    pos = [s[0] for s in stops]
    cols = np.array([[int(s[1][i:i + 2], 16) for i in (1, 3, 5)] for s in stops], float)
    return lambda y: [np.interp(y, pos, cols[:, k]) for k in range(3)]


def hexa(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


GOLD = gradient((0, "#fff0b8"), (0.25, "#e9b94e"), (0.55, "#b87a22"), (0.8, "#f3cf6b"), (1, "#8a5514"))
INK = (10, 12, 26, 1)


def light():
    radial("shadow", 128, 128, [(0, .55), (.6, .4), (1, 0)], (8, 10, 24))
    radial("glow", 128, 128, [(0, 1), (.35, .5), (1, 0)])
    radial("bubble", 200, 200, [(0, .04), (.75, .14), (.93, .6), (.97, .75), (1, 0)])
    radial("flake", 24, 24, [(0, 1), (.55, .95), (.8, .25), (1, 0)])
    radial("scorch", 200, 80, [(0, .75), (.55, .5), (1, 0)], (26, 13, 9))
    yy, xx = np.mgrid[0:270, 0:480]
    a = np.clip((np.hypot(xx - 240, yy - 135) - 110) / 180, 0, 1) * .85
    write("vignette", np.dstack([np.full((270, 480), 255.)] * 3 + [a * 255]))
    x, y = np.linspace(-1, 1, 128)[None], np.linspace(0, 1, 512)[:, None]
    write("ray", np.dstack([np.full((512, 128), 255.)] * 3 + [np.clip(1 - np.abs(x), 0, 1) * .9 * (1 - y) * 255]))


def slash():
    """a blade's trail: a crescent that thickens towards the leading edge"""
    p = Pad(320, 320)
    lo, hi, n = -2.1, 1.0, 64
    for r0, thick, alpha, tail in ((150, 62, .35, .5), (150, 44, .75, .7), (149, 24, 1, .9)):
        outer, inner = [], []
        for i in range(n + 1):
            k = i / n
            a = lo + (hi - lo) * k
            r = r0 - thick * math.sin(min(1, k * 1.08) * math.pi * .94) * k ** tail
            outer.append((160 + math.cos(a) * r0, 160 + math.sin(a) * r0))
            inner.append((160 + math.cos(a) * r, 160 + math.sin(a) * r))
        p.poly(outer + inner[::-1], (255, 255, 255, alpha))
    p.save("slash")


def impact():
    p = Pad(200, 200)
    spikes = [1, .62, .9, .55, 1, .7, .85, .58]

    def star(out, inn, fill):
        pts = []
        for i, s in enumerate(spikes):
            a = i / 8 * TAU - .3
            b = a + TAU / 16
            pts += [(100 + math.cos(a) * out * s, 100 + math.sin(a) * out * s), (100 + math.cos(b) * inn, 100 + math.sin(b) * inn)]
        p.poly(pts, fill)
    star(97, 40, hexa("#7a3410"))
    star(88, 34, hexa("#ffb02e"))
    star(70, 25, hexa("#ffe36a"))
    star(46, 15, (255, 255, 255))
    p.save("impact")


def bits():
    p = Pad(128, 20)
    xs = np.linspace(0, 1, 40)
    half = 2 * xs * (1 - xs) * 10 * np.interp(xs, [0, .66, 1], [.6, 1.1, .9])
    p.poly([(x * 128, 10 - h) for x, h in zip(xs, half)] + [(x * 128, 10 + h) for x, h in zip(xs[::-1], half[::-1])], (255, 255, 255))
    p.save("streak")

    p = Pad(40, 40)
    body = [(8, 10), (26, 5), (35, 20), (24, 34), (7, 27)]
    grown = [(20 + (x - 20) * 1.16, 20 + (y - 20) * 1.16) for x, y in body]
    p.poly(grown, (40, 26, 20, .9))
    p.poly(body, (255, 255, 255))
    p.poly([(8, 10), (20, 18), (24, 34), (7, 27)], (0, 0, 0, .28))
    p.save("chip")

    p = Pad(128, 128)
    blobs = [(64, 62, 34), (38, 72, 24), (90, 72, 24), (50, 44, 22), (80, 44, 22), (64, 84, 26)]
    p.discs(blobs, (52, 38, 34, .55), 4)
    m = p.discs(blobs, hexa("#c9c4c2"))
    p.discs(blobs, (255, 255, 255), -2, -7, -9, clip=m)
    p.save("puff")

    p = Pad(32, 20)
    up = [(2 + 28 * t, 10 - 16 * t * (1 - t) * 2) for t in np.linspace(0, 1, 24)]
    dn = [(x, 20 - y) for x, y in up[::-1]]
    p.poly([(16 + (x - 16) * 1.06, 10 + (y - 10) * 1.2) for x, y in up + dn], (30, 40, 20, .5))
    p.poly(up + dn, (255, 255, 255))
    p.poly([(4, 9.4), (28, 9.4), (28, 10.6), (4, 10.6)], (30, 40, 20, .5))
    p.save("leaf")

    p = Pad(96, 96)
    # a wisp: three curls trailing around a hot core, so its spin reads
    for k in range(3):
        a = k / 3 * TAU
        curl = [(48 + math.cos(a + t * 2.2) * (20 + 25 * t), 48 + math.sin(a + t * 2.2) * (20 + 25 * t), 11 * (1 - t) + 1) for t in np.linspace(0, 1, 26)]
        p.discs(curl, hexa("#a2a2a2"))
        p.discs([(x, y, r - 2.5) for x, y, r in curl if r > 3], hexa("#dcdcdc"))
    p.discs([(48, 48, 29)], hexa("#8c8c8c"))
    p.discs([(48, 48, 25)], hexa("#cfcfcf"))
    p.discs([(46, 45, 18)], (255, 255, 255))
    p.save("orb")


def plate(x, y, w, h, cut):
    return [(x + cut, y), (x + w - cut, y), (x + w, y + cut), (x + w, y + h - cut), (x + w - cut, y + h), (x + cut, y + h), (x, y + h - cut), (x, y + cut)]


def diamond(x, y, r):
    return [(x, y - r), (x + r, y), (x, y + r), (x - r, y)]


def hud():
    for name, top, bottom, hot in (("card", "#24386f", "#101d47", False), ("card_on", "#3d62b8", "#1a2f70", True)):
        w, h = 304, 184
        p = Pad(w, h)
        p.poly(plate(3, 3, w - 6, h - 6, 16), INK)
        p.poly(plate(6, 6, w - 12, h - 12, 14), hexa("#fff3c0") if hot else GOLD)
        p.poly(plate(12, 12, w - 24, h - 24, 11), INK)
        p.poly(plate(15, 15, w - 30, h - 30, 10), gradient((0, top), (1, bottom)))
        for y in (8, h - 8):
            p.poly(diamond(w / 2, y, 11), INK)
            p.poly(diamond(w / 2, y, 7), (255, 255, 255) if hot else hexa("#7fd0ff"))
        p.save(name)

    p = Pad(148, 148)
    outer, hole = p.mask(), p.mask()
    for m, q in ((outer, plate(0, 0, 148, 148, 12)), (hole, plate(13, 13, 122, 122, 9))):
        ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in q], fill=255)
    frame = ImageChops.subtract(outer, hole)
    p.paint(frame, INK)
    outer2, hole2 = p.mask(), p.mask()
    for m, q in ((outer2, plate(3, 3, 142, 142, 11)), (hole2, plate(10, 10, 128, 128, 9))):
        ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in q], fill=255)
    p.paint(ImageChops.subtract(outer2, hole2), GOLD)
    p.save("face_frame")

    p = Pad(64, 200)
    p.poly([(0, 0), (64, 0), (64, 200), (0, 200)], gradient((0, "#1b2b5c"), (.15, "#14224c"), (1, "#080f28")))
    p.poly([(0, 0), (64, 0), (64, 12), (0, 12)], INK)
    p.poly([(0, 2), (64, 2), (64, 10), (0, 10)], gradient((0, "#fff0b8"), (.03, "#e9b94e"), (.05, "#8a5514")))
    p.save("base")

    p = Pad(300, 300)
    c = 150
    p.ring(c, c, 128, 42, INK)
    p.ring(c, c, 144, 8, GOLD)
    p.ring(c, c, 112, 8, GOLD)
    p.ring(c, c, 128, 22, hexa("#141a38"))
    p.discs([(c, c, 108)], gradient((.14, "#34509c"), (.86, "#0c1538")))
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        x, y = c + math.cos(a) * 142, c + math.sin(a) * 142
        q = lambda r: [(x - r, y - r), (x + r, y - r), (x + r, y + r), (x - r, y + r)]
        p.poly(q(12), INK)
        p.poly(q(8), hexa("#e9b94e"))
        p.poly([(x - 8, y - 8), (x + 8, y - 8), (x - 8, y + 8)], hexa("#fbe08e"))
    p.save("ult_ring")

    # bars are 9-patched in game, so keep the caps small
    for name, fill in (("bar_fill", gradient((0, "#ffffff"), (.42, "#f4f4f4"), (.5, "#c8c8c8"), (1, "#8e8e8e"))),
                       ("bar_back", gradient((0, "#05070f"), (1, "#232c4a")))):
        p = Pad(32, 32)
        m = p.mask()
        ImageDraw.Draw(m).rounded_rectangle([0, 0, 32 * SS - 1, 32 * SS - 1], 12 * SS, fill=255)
        p.paint(m, fill)
        p.save(name)

    p = Pad(64, 60)
    t = np.linspace(0, TAU, 90)
    hx, hy = 16 * np.sin(t) ** 3, -(13 * np.cos(t) - 5 * np.cos(2 * t) - 2 * np.cos(3 * t) - np.cos(4 * t))
    for grow, fill in ((1.78, hexa("#3a0810")), (1.5, gradient((.05, "#ff6a66"), (.95, "#c0142a")))):
        p.poly([(32 + x * grow, 28 + y * grow) for x, y in zip(hx, hy)], fill)
    m = p.mask()
    ImageDraw.Draw(m).ellipse([13 * SS, 11 * SS, 24 * SS, 26 * SS], fill=255)
    p.paint(m, (255, 255, 255, .6))
    p.save("heart")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    light(), slash(), impact(), bits(), hud()
    print(len(os.listdir(OUT)), "shapes")
