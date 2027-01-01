"""입자 그림판(assets/fx/particles.png)을 만든다. 낱장 그림과 효과 아틀라스를 4x4 칸에 모은다.
python tools/build_particles.py
칸 순서는 game/fx.gd의 Cell과 같아야 한다.
"""
import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
N = 256
PAD = 6


def shape(name):
    return Image.open(os.path.join(ROOT, "shapes", name + ".png")).convert("RGBA")


def fx(name):
    page, x, y, w, h = json.load(open(os.path.join(ROOT, "fx", "fx.json")))[name][:5]
    return Image.open(os.path.join(ROOT, "fx", f"fx-{page}.webp")).convert("RGBA").crop((x, y, x + w, y + h))


def ring():
    im = Image.new("RGBA", (N, N))
    ImageDraw.Draw(im).ellipse((14, 14, N - 14, N - 14), outline=(255, 255, 255, 255), width=20)
    return im.filter(ImageFilter.GaussianBlur(3))


def shard():
    im = Image.new("RGBA", (N, N))
    d = ImageDraw.Draw(im)
    d.polygon([(40, 150), (110, 40), (220, 90), (190, 210), (80, 220)], fill=(40, 30, 40, 255))
    d.polygon([(56, 148), (114, 58), (204, 96), (178, 196), (88, 206)], fill=(190, 190, 190, 255))
    d.polygon([(56, 148), (114, 58), (130, 130)], fill=(255, 255, 255, 255))
    return im


CELLS = [shape("puff"), shape("impact"), shape("streak"), shape("glow"),
         shape("orb"), shape("leaf"), shape("flake"), shard(),
         fx("fx-explosion"), fx("fx-flame"), fx("fx-fireball"), ring(),
         fx("fx-lightning"), fx("fx-ice"), shape("heart"), shape("ray")]

sheet = Image.new("RGBA", (N * 4, N * 4))
for i, im in enumerate(CELLS):
    k = (N - PAD * 2) / max(im.size)
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    sheet.paste(im, (i % 4 * N + (N - im.width) // 2, i // 4 * N + (N - im.height) // 2))
# 투명한 곳의 색을 가장자리 색으로 채워 줄였을 때 검은 테가 생기지 않게 한다
a = np.asarray(sheet).astype(np.float32)
soft = np.asarray(sheet.filter(ImageFilter.GaussianBlur(6))).astype(np.float32)
empty = a[..., 3] < 4
a[empty, :3] = soft[empty, :3] / np.maximum(soft[empty, 3:4], 1) * 255
Image.fromarray(a.clip(0, 255).astype(np.uint8)).save(os.path.join(ROOT, "fx", "particles.png"))
print("particles.png")
