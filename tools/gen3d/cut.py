"""라인업 원화에서 캐릭터를 하나씩 배경 없이 오려 낸다. 3D 로 바꿀 때 쓰는 원본이다.
python tools/gen3d/cut.py D:/monster-attack-work/cut
"""
import os
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import matte

ART = os.path.join(os.path.dirname(__file__), "..", "..", "art", "concept")
# 시트: (바닥 그림자 띠, {이름: 몸 위의 한 점})
SHEETS = {
    "heroes-lineup-v1": ([(628, 690), (1232, 1290)], {
        "swordsman": (265, 400), "paladin": (610, 420), "mage": (1150, 420), "elf-archer": (1540, 380),
        "dwarf-cannoneer": (250, 1080), "assassin": (680, 1030), "priestess": (1120, 1060), "druid": (1530, 1040)}),
    "monsters-lineup-v1": ([(405, 470), (825, 885), (1262, 1322)], {
        "slime": (250, 300), "goblin": (650, 300), "skeleton": (1050, 330), "orc": (1500, 250), "harpy": (210, 620), "mimic": (640, 750),
        "dark-mage": (1060, 700), "golem": (1500, 640), "wyvern": (240, 1190), "lich": (620, 1100), "hydra": (1060, 1150), "shadow-knight": (1500, 1080)}),
}


def save(out, name, rgba):
    a = rgba[..., 3]
    y, x = np.where(a > 20)
    Image.fromarray(rgba[y.min():y.max() + 1, x.min():x.max() + 1]).save(os.path.join(out, name + ".png"))
    print(name, x.max() - x.min() + 1, y.max() - y.min() + 1)


def main(out):
    for sheet, (ground, seeds) in SHEETS.items():
        rgb = matte.load(os.path.join(ART, sheet + ".png"))
        col, alpha, *_ = matte.cut_beige(rgb, ground, loose="monsters" in sheet)
        lab, n = ndi.label(alpha > .4, np.ones((3, 3)))
        own = {name: lab[y, x] for name, (x, y) in seeds.items()}
        # 지팡이 보석처럼 떨어진 조각은 가장 가까운 몸에 붙인다
        size = ndi.sum(alpha > .4, lab, np.arange(n + 1))
        far = {name: ndi.distance_transform_edt(lab != k) for name, k in own.items()}
        part = {name: lab == k for name, k in own.items()}
        for k in range(1, n + 1):
            if k in own.values() or size[k] < 60:
                continue
            where = lab == k
            near = min(far, key=lambda q: far[q][where].min())
            if far[near][where].min() < 40:
                part[near] |= where
        for name, m in part.items():
            soft = ndi.binary_dilation(m, iterations=2) & ~np.any([q for o, q in part.items() if o != name], 0)
            save(out, name, np.dstack([col, np.where(soft, alpha, 0) * 255]).clip(0, 255).round().astype(np.uint8))
    rgb = matte.load(os.path.join(ART, "boss-and-ui-v1.png"))[120:1185, :775]
    cut = matte.cut_solid(rgb, shadow_band=(950, 1065))
    save(out, "boss", np.dstack([cut[0], cut[1] * 255]).clip(0, 255).round().astype(np.uint8))


main(sys.argv[1])
