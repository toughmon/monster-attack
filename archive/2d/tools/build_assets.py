#!/usr/bin/env python3
"""Turn art/concept/*.png into game-ready atlases under assets/.

    python tools/build_assets.py            # needs numpy, scipy, Pillow

Every unit frame carries a foot pivot so poses of different sizes line up on
the lane without any per-pose code in the game.
"""
import json
import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

import matte
import rigs

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art", "concept")
OUT = os.path.join(ROOT, "assets")
ORIGIN = {}  # frame name -> top-left corner on its source sheet
UNIT_SCALE = 1.0  # keep the sheets' native resolution: units are shown at 200-260px on desktop


def art(name):
    return os.path.join(ART, name + "-v1.png")


# ---------------------------------------------------------------- characters

HERO_POSES = ["idle", "attack", "skill", "hurt"]
MON_POSES = ["move", "attack", "hurt"]
SHEETS = {
    "heroes-action-a": dict(
        prefix="hero-", rows=["swordsman", "paladin", "mage", "elf-archer"], poses=HERO_POSES,
        row_edges=[0, 326, 650, 985, 1344], ground=[(296, 326), (618, 652), (955, 982), (1290, 1320)],
        keep_pockets=[(180, 140, 300, 232), (600, 140, 730, 245), (1060, 140, 1180, 245), (1490, 140, 1620, 245),
                      (0, 330, 1792, 655)]),
    "heroes-action-b": dict(
        prefix="hero-", rows=["dwarf-cannoneer", "assassin", "priestess", "druid"], poses=HERO_POSES,
        row_edges=[0, 345, 655, 978, 1344], ground=[(312, 342), (622, 655), (945, 978), (1275, 1305)],
        keep_pockets=[(0, 655, 1792, 978)], loose_boxes=[(880, 360, 1320, 650), (1350, 980, 1792, 1344)]),
    "monsters-action-a": dict(
        prefix="monster-", rows=["slime", "goblin", "skeleton", "orc", "harpy", "mimic"], poses=MON_POSES,
        row_edges=[0, 212, 428, 660, 894, 1122, 1344],
        ground=[(180, 214), (398, 430), (632, 662), (868, 896), (1095, 1142), (1298, 1342)], loose=True,
        # eyes and bone are the colour of the backdrop
        keep_pockets=[(290, 1115, 400, 1175), (800, 1128, 930, 1190), (285, 435, 392, 560), (865, 435, 975, 560),
                      (1400, 435, 1530, 545)]),
    "monsters-action-b": dict(
        prefix="monster-", rows=["dark-mage", "golem", "wyvern", "lich", "hydra", "shadow-knight"], poses=MON_POSES,
        row_edges=[0, 310, 630, 908, 1208, 1458, 1760],
        ground=[(282, 312), (590, 632), (880, 910), (1175, 1210), (1415, 1458), (1705, 1740)], loose=True,
        keep_pockets=[(60, 25, 142, 112), (480, 62, 572, 150), (1268, 32, 1348, 122)]),
}
LINEUPS = {
    "heroes-lineup": dict(
        prefix="hero-", grid=(4, 2), names=["swordsman", "paladin", "mage", "elf-archer",
                                            "dwarf-cannoneer", "assassin", "priestess", "druid"],
        row_edges=[0, 690, 1344], ground=[(630, 690), (1235, 1300)], keep_pockets=[(440, 60, 900, 690)]),
    "monsters-lineup": dict(
        prefix="monster-", grid=(4, 3), names=["slime", "goblin", "skeleton", "orc", "harpy", "mimic", "dark-mage",
                                               "golem", "wyvern", "lich", "hydra", "shadow-knight"],
        row_edges=[0, 466, 876, 1344], ground=[(410, 468), (830, 878), (1260, 1310)], loose=True),
}

# Poses that are wrong in the sheets and get replaced or dropped. Missing poses
# fall back to idle/move in the game, which adds its own recoil.
DROP = {
    "hero-paladin-skill",   # opaque aura; the game casts from the attack pose
    "hero-paladin-hurt",    # shield turned blue, ears turned elven
    "monster-harpy-hurt",   # painted with an orc's body
    "monster-hydra-move",   # only two heads -> lineup drawing
    "monster-slime-move",   # same silhouette as attack -> lineup drawing
}
FROM_LINEUP = {"monster-hydra-move": ("monster-hydra", 0.80), "monster-slime-move": ("monster-slime", 0.72)}

# sheet x of the body centre where the painted shadow is hidden by the robe/staff
PIVOT_X = {"hero-mage-attack": 655, "hero-mage-skill": 1100, "hero-mage-hurt": 1560, "hero-swordsman-hurt": 1540}

# druid's bear leaked into two priestess poses (sheet coordinates)
BEAR_IDLE = [(284, 200), (284, 400), (290, 440), (275, 482), (215, 547), (180, 575), (180, 780), (720, 780), (720, 120), (430, 120)]
BEAR_HURT = [(318, 185), (322, 262), (338, 300), (338, 380), (344, 440), (300, 497), (240, 547), (212, 570), (200, 780), (740, 780), (740, 120), (430, 120)]
ERASE = {
    # the broken harpy's wing touches the orc above it; drop the harpy outright
    "monsters-action-a": [[(1225, 893), (1338, 893), (1338, 862), (1414, 862), (1414, 893), (1700, 893), (1700, 1145), (1225, 1145)]],
    "heroes-action-b": [[(250 + x / 6, 840 + y / 6) for x, y in BEAR_IDLE],
                        [(1590 + x / 6, 840 + y / 6) for x, y in BEAR_HURT]],
}


# effects painted into attack poses; the game animates its own (sheet polygons, pale pixels only)
FROZEN_FX = {
    "heroes-action-a": [[(772, 120), (850, 120), (850, 300), (742, 300), (700, 300), (690, 285), (730, 262), (770, 225), (790, 190)],
                        [(822, 360), (890, 360), (890, 490), (836, 490), (832, 455), (826, 420), (808, 392)]],
}


def poly_mask(shape, pts, feather=0.0):
    im = Image.new("L", (shape[1] * 2, shape[0] * 2), 0)
    ImageDraw.Draw(im).polygon([(x * 2, y * 2) for x, y in pts], fill=255)
    m = np.asarray(im.resize((shape[1], shape[0]), Image.LANCZOS)).astype(np.float64) / 255
    return ndi.gaussian_filter(m, feather) if feather else m


def matte_sheet(name, cfg):
    rgb = matte.load(art(name))
    out, alpha, shadow, dist = matte.cut_beige(
        rgb, cfg["ground"], cfg.get("keep_pockets", ()), cfg.get("loose", False), cfg.get("loose_boxes", ()))
    for pts in ERASE.get(name, []):
        alpha *= 1 - poly_mask(alpha.shape, pts)
    if name in FROZEN_FX:
        lab = matte.to_lab(rgb)
        pale = ndi.binary_dilation((lab[..., 0] > 62) & (np.hypot(lab[..., 1], lab[..., 2]) < 24), iterations=2)
        for pts in FROZEN_FX[name]:
            alpha *= 1 - poly_mask(alpha.shape, pts) * pale
    return out, alpha, shadow, dist


def split(alpha, dist, row_edges, cols):
    """Assign every connected piece to a cell: big pieces own the cell they sit
    in, loose bits (arrows, leaves, gems) follow the nearest big piece."""
    lab, n = ndi.label(alpha > 0.5)
    idx = np.arange(1, n + 1)
    area = ndi.sum(np.ones_like(alpha), lab, idx)
    contrast = ndi.mean(dist, lab, idx)
    com = ndi.center_of_mass(alpha > 0.5, lab, idx)
    w = alpha.shape[1]
    owner = np.full(n + 1, -1)
    for i, a, (cy, cx) in zip(idx, area, com):
        if a > 6000:
            r = int(np.searchsorted(row_edges, cy, side="right") - 1)
            owner[i] = r * cols + min(int(cx // (w / cols)), cols - 1)
    big = np.isin(lab, np.nonzero(owner >= 0)[0])
    gap, (iy, ix) = ndi.distance_transform_edt(~big, return_indices=True)
    near = lab[iy, ix]
    boxes = ndi.find_objects(lab)
    for i, a, c in zip(idx, area, contrast):
        if owner[i] >= 0:
            continue
        sl = boxes[i - 1]
        m = lab[sl] == i
        if a < 24 or (c < 24 and a < 900):  # pale impact/speed lines, specks
            continue
        g = np.where(m, gap[sl], 1e9)
        k = np.unravel_index(np.argmin(g), g.shape)
        if g[k] < 70:
            owner[i] = owner[near[sl][k]]
    return owner[lab] * (lab > 0) - (lab == 0)


def foot_pivot(alpha, shadow, box):
    """Pivot x = middle of the painted ground shadow (body centre), y = soles."""
    x0, y0, x1, y1 = box
    body = alpha[y0:y1, x0:x1] > 0.5
    ys = np.nonzero(body.any(1))[0]
    bottom = ys.max()
    sh = shadow[max(y0, y1 - 46):y1 + 30, x0:x1]
    cols = np.nonzero(sh.sum(0) >= 2)[0]
    if len(cols) > 60:
        px = (np.percentile(cols, 2) + np.percentile(cols, 98)) / 2
    else:
        px = np.median(np.nonzero(body[int(bottom * 0.8):])[1])
    return px, bottom - 3


def drop_crumbs(m):
    """Forget specks: leftovers of ground shadow and backdrop, not loose props."""
    lab, n = ndi.label(m, np.ones((3, 3)))
    if n < 2:
        return m
    idx = np.arange(1, n + 1)
    area = ndi.sum(m, lab, idx)
    keep = np.isin(lab, idx[area > 130])
    return keep


def cells(name, cfg, labels):
    rgb, alpha, shadow, dist = matte_sheet(name, cfg)
    cols = len(labels) // (len(cfg["row_edges"]) - 1)
    own = split(alpha, dist, np.array(cfg["row_edges"]), cols)
    result = {}
    for i, label in enumerate(labels):
        if cfg["prefix"] + label in DROP:
            continue
        m = own == i
        m = ndi.binary_dilation(drop_crumbs(m), iterations=2) & (alpha > 0.02) & ((own == i) | (own < 0))
        ys, xs = np.nonzero(m)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        a = np.where(m, alpha, 0)
        px, py = foot_pivot(a, shadow, (x0, y0, x1, y1))
        px = PIVOT_X.get(cfg["prefix"] + label, px + x0) - x0
        ORIGIN[cfg["prefix"] + label] = (int(x0), int(y0))
        result[cfg["prefix"] + label] = (matte.rgba(rgb, a).crop((x0, y0, x1, y1)), px, py)
    return result


def scaled(frame, s):
    im, px, py = frame
    return premul_resize(im, (max(1, round(im.width * s)), max(1, round(im.height * s)))), px * s, py * s


def premul_resize(im, size):
    a = np.asarray(im).astype(np.float64)
    a[..., :3] *= a[..., 3:] / 255
    ch = [np.asarray(Image.fromarray(a[..., k].astype(np.float32), "F").resize(size, Image.LANCZOS)) for k in range(4)]
    al = np.clip(ch[3], 0, 255)
    rgb = [np.clip(c / np.maximum(al, 1) * 255, 0, 255) for c in ch[:3]]
    return Image.fromarray(np.dstack(rgb + [al]).round().astype(np.uint8), "RGBA")


def cut_sheet(name):
    """One worker per sheet: matting dominates the build time."""
    cfg = SHEETS.get(name) or LINEUPS[name]
    labels = cfg.get("names") or [f"{r}-{p}" for r in cfg["rows"] for p in cfg["poses"]]
    return name, cells(name, cfg, labels), dict(ORIGIN)


def build_units(sheets):
    frames, line = {}, {}
    for name, cut, origin in sheets:
        ORIGIN.update(origin)
        if name in LINEUPS:
            line.update(cut)
        else:
            frames.update({k: scaled(f, UNIT_SCALE) for k, f in cut.items()})
    for k, (src, s) in FROM_LINEUP.items():
        frames[k] = scaled(line[src], s * UNIT_SCALE)
    frames["hero-druid-bear"] = scaled(bear(line["hero-druid"]), 0.9)
    frames["monster-boss"] = boss()
    return frames, line


def bear(frame):
    """The cub at the druid's feet (lineup drawing) doubles as the summon."""
    im, _, _ = frame
    ox, oy = ORIGIN["hero-druid"]
    left = [(1656, 1086), (1642, 1085), (1631, 1090), (1625, 1100), (1627, 1113), (1624, 1128), (1624, 1146), (1628, 1162),
            (1620, 1176), (1612, 1194), (1607, 1214), (1607, 1232), (1612, 1246), (1624, 1254), (1640, 1257)]
    pts = left + [(1660, 1262), (1745, 1262), (1740, 1094), (1726, 1092), (1725, 1066), (1655, 1066)]
    a = np.asarray(im).copy()
    a[..., 3] = a[..., 3] * poly_mask(a.shape[:2], [(x - ox, y - oy) for x, y in pts], 0.6)
    c = Image.fromarray(a)
    # his back is hidden by the druid's boot: redraw the outline where we cut
    ImageDraw.Draw(c).line([(x - ox + 1, y - oy) for x, y in left], fill=(58, 32, 14, 255), width=4, joint="curve")
    c = c.crop(c.getbbox())
    return c, c.width / 2, c.height - 4


def boss():
    rgb = matte.load(art("boss-and-ui"))[120:1200, 0:780]
    out, alpha = matte.cut_solid(rgb, tol=5.0, pocket_mean=1.6, pocket_area=150, shadow_band=(960, 1080))
    lab, n = ndi.label(alpha > 0.05)
    keep = 1 + np.argmax(ndi.sum(lab > 0, lab, np.arange(1, n + 1)))
    im = matte.rgba(out, np.where(lab == keep, alpha, 0))
    box = im.getbbox()
    im = im.crop(box).transpose(Image.FLIP_LEFT_RIGHT)  # monsters face the gate (left)
    px = im.width - (455 - box[0])
    return scaled((im, px, im.height - 8), 0.55)


# ------------------------------------------------------------------- effects

FX = {  # name: (box, mode)
    "holy-sword": ((40, 20, 430, 450), "glow"), "sanctuary": ((480, 100, 885, 430), "glow"),
    "meteor": ((935, 40, 1340, 430), "solid"), "arrow-rain": ((1365, 60, 1740, 440), "solid"),
    "explosion": ((0, 495, 480, 885), "solid"), "shadow-slash": ((495, 490, 870, 870), "solid"),
    "resurrection": ((930, 470, 1275, 890), "glow"), "roots": ((1320, 485, 1770, 885), "solid"),
    "fireball": ((55, 920, 415, 1285), "glow"), "lightning": ((510, 915, 815, 1295), "glow"),
    "ice": ((905, 935, 1275, 1290), "glow"), "poison": ((1310, 940, 1765, 1290), "solid"),
}


def build_fx():
    sheet = matte.load(art("effects-sheet"))
    frames = {}
    for name, ((x0, y0, x1, y1), mode) in FX.items():
        part = sheet[y0:y1, x0:x1]
        rgb, a = matte.cut_glow(part) if mode == "glow" else matte.cut_solid(part)
        if name == "holy-sword":  # leather grip is as dark as the backdrop
            g = poly_mask(a.shape, [(236, 60), (256, 60), (248, 128), (228, 126)], 1)
            a, rgb = np.maximum(a, g), np.where((g > a)[..., None], part, rgb)
        im = matte.rgba(rgb, a)
        im = im.crop(im.getbbox())
        frames["fx-" + name] = (im, im.width / 2, im.height * (0.92 if name not in ("fireball", "shadow-slash", "arrow-rain", "explosion", "meteor") else 0.5))
    # one arrow out of the volley, turned to fly right
    rgb, a = matte.cut_solid(sheet[85:270, 1525:1700])
    lab, n = ndi.label(a > 0.05)
    a = np.where(lab == 1 + np.argmax(ndi.sum(a > 0.05, lab, np.arange(1, n + 1))), a, 0)
    im = matte.rgba(rgb, a).rotate(133, Image.BICUBIC, expand=True)
    im = im.crop(im.getbbox())
    frames["fx-arrow"] = scaled((im, im.width / 2, im.height / 2), 0.6)
    hb = matte.load(art("heroes-action-b"))[88:188, 1247:1347]
    yy, xx = np.mgrid[0:100, 0:100]
    im = matte.rgba(hb, np.clip(44.5 - np.hypot(xx - 50, yy - 51), 0, 1))
    im = im.crop(im.getbbox())
    frames["fx-cannonball"] = scaled((im, im.width / 2, im.height / 2), 0.6)
    ui = matte.load(art("boss-and-ui"))
    for name, box in {"heal": (1125, 990, 1290, 1175), "flame": (790, 990, 965, 1175)}.items():
        rgb, a = matte.cut_glow(ui[box[1]:box[3], box[0]:box[2]])
        im = matte.rgba(rgb, a)
        im = im.crop(im.getbbox())
        frames["fx-" + name] = (im, im.width / 2, im.height * 0.9)
    return frames


# ------------------------------------------------------------------------ UI

ICON_X, ICON_Y = [(815, 1028), (1054, 1268), (1294, 1508), (1535, 1749)], [(155, 382), (426, 652), (695, 920)]
ICONS = ["coins", "crystal", "shard", "upgrade", "shield", "potion", "chest", "star", "pause", "forward", "skull", "gate"]
PORTRAITS = {
    "swordsman": (150, 72, 392, (150, 40, 34)), "paladin": (498, 78, 742, (150, 128, 74)),
    "mage": (1000, 74, 1276, (40, 74, 150)), "elf-archer": (1400, 98, 1652, (44, 104, 52)),
    "dwarf-cannoneer": (128, 758, 392, (168, 92, 36)), "assassin": (558, 722, 800, (84, 56, 128)),
    "priestess": (984, 742, 1228, (70, 150, 134)), "druid": (1404, 730, 1650, (104, 98, 44)),
}
PORTAL = [(1662, 303), (1674, 294), (1682, 264), (1684, 250), (1689, 240), (1696, 252), (1712, 241), (1722, 235), (1734, 231),
          (1748, 244), (1759, 231), (1773, 219), (1773, 250), (1791, 236), (1790, 268), (1798, 290), (1804, 310), (1810, 340),
          (1812, 370), (1808, 395), (1797, 408), (1789, 430), (1775, 442), (1762, 434), (1752, 441), (1743, 454), (1728, 456),
          (1722, 464), (1700, 464), (1684, 458), (1680, 446), (1664, 438), (1650, 436), (1635, 432), (1622, 437), (1609, 424),
          (1617, 397), (1634, 411), (1634, 385), (1642, 363), (1663, 393), (1666, 385), (1663, 362), (1667, 345), (1665, 320)]
PEDESTAL = [(193, 597), (205, 600), (220, 618), (240, 642), (248, 661), (245, 690), (241, 700), (250, 698), (256, 705),
            (268, 708), (275, 720), (275, 730), (269, 740), (272, 750), (279, 758), (295, 766), (298, 773), (310, 778),
            (312, 788), (309, 800), (301, 808), (288, 820), (270, 838), (255, 850), (250, 858), (222, 868), (210, 866),
            (190, 861), (150, 852), (115, 842), (107, 836), (87, 826), (87, 818), (98, 806), (98, 795), (115, 780),
            (122, 768), (127, 757), (120, 738), (122, 726), (130, 717), (141, 707), (150, 702), (143, 680), (146, 668),
            (159, 640), (163, 628), (179, 608)]


def cut_poly(src, pts, feather=0.7):
    a = poly_mask(src.shape[:2], pts, feather)
    im = matte.rgba(src, a)
    return im.crop(im.getbbox()), im.getbbox()


def build_ui(line):
    frames = {}
    sheet = matte.load(art("boss-and-ui"))
    for i, name in enumerate(ICONS):
        (x0, x1), (y0, y1) = ICON_X[i % 4], ICON_Y[i // 4]
        part = sheet[y0 - 8:y1 + 8, x0 - 8:x1 + 8]
        if name in ("pause", "forward"):
            rgb, a = matte.cut_solid(part, pocket_area=0)
            im = matte.rgba(rgb, a)
            im = im.crop(im.getbbox())
            frames["btn-" + name] = scaled((im, im.width / 2, im.height / 2), 0.5)
        if name == "pause":
            frames.update(panels(im))
        if name in ("pause", "forward", "upgrade", "shard"):
            continue
        rgb, a = matte.cut_solid(part[36:-36, 34:-34], tol=8, pocket_mean=5, pocket_area=80)
        im = matte.rgba(rgb, a)
        im = im.crop(im.getbbox())
        frames["icon-" + name] = scaled((im, im.width / 2, im.height / 2), 0.55)

    for name, (x0, y0, x1, tone) in PORTRAITS.items():
        im, _, _ = line["hero-" + name]
        size = x1 - x0
        ox, oy = ORIGIN["hero-" + name]
        yy, xx = np.mgrid[0:size, 0:size] / size
        glow = np.clip(1.15 - np.hypot(xx - 0.5, yy - 0.42) * 0.9, 0.3, 1.15)[..., None]
        bg = Image.fromarray(np.clip(np.array(tone) * glow, 0, 255).astype(np.uint8)).convert("RGBA")
        bg.alpha_composite(im.crop((x0 - ox, y0 - oy, x0 - ox + size, y0 - oy + size)))
        frames["face-" + name] = (bg.resize((168, 168), Image.LANCZOS), 84, 84)

    scene = matte.load(art("ingame-screen"))
    im, box = cut_poly(scene, PORTAL)
    frames["portal"] = (im, 1729 - box[0], 452 - box[1])
    # colourless swirl laid over the portal and tinted per wave
    yy, xx = np.mgrid[0:scene.shape[0], 0:scene.shape[1]]
    r = np.hypot((xx - 1729) / 47, (yy - 363) / 93)
    lum = np.clip(scene.max(-1) / 205, 0, 1) ** 0.9 * 255
    sw = matte.rgba(np.dstack([lum] * 3), np.clip((1.0 - r) * 14, 0, 1))
    b = sw.getbbox()
    frames["portal-swirl"] = (sw.crop(b), 1729 - b[0], 452 - b[1])
    im, _ = cut_poly(scene, PEDESTAL)
    frames["pedestal"] = (im, im.width / 2, im.height - 14)
    frames["logo"] = logo()
    return frames


def panels(frame_im):
    """Blank 9-slice panels from the painted icon frame."""
    a = np.asarray(frame_im).copy()
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    inset = 21
    dx, dy = np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)
    inner = (dx >= inset) & (dy >= inset) & (dx + dy >= inset * 2 + 16)
    soft = ndi.gaussian_filter(inner.astype(float), 1.0)[..., None]
    out = {}
    for name, top, bottom in [("panel", (16, 36, 82), (10, 24, 60)), ("btn-blue", (48, 112, 206), (24, 66, 150)),
                              ("btn-green", (96, 178, 62), (52, 124, 38)), ("btn-gold", (238, 176, 58), (196, 118, 28)),
                              ("btn-gray", (88, 96, 116), (58, 64, 82))]:
        t = (yy / h)[..., None]
        fill = np.array(top) * (1 - t) + np.array(bottom) * t
        b = a.astype(float)
        b[..., :3] = b[..., :3] * (1 - soft) + fill * soft
        im = premul_resize(Image.fromarray(b.round().astype(np.uint8), "RGBA"), (round(w * 0.6), round(h * 0.6)))
        out[name] = (im, im.width / 2, im.height / 2)
    return out


def logo():
    a, b = matte.load(art("main-screen")), matte.load(art("main-background"))
    x0, y0, x1, y1 = 725, 20, 1330, 275
    a, b = a[y0:y1, x0:x1], b[y0:y1, x0:x1]
    d = np.sqrt(((matte.to_lab(a) - matte.to_lab(b)) ** 2).sum(-1))
    lab, n = ndi.label(d > 22)
    size = ndi.sum(d > 22, lab, np.arange(1, n + 1))
    m = np.isin(lab, 1 + np.nonzero(size > 350)[0])
    hole, n = ndi.label(ndi.binary_fill_holes(m) & ~m)
    small = 1 + np.nonzero(ndi.sum(hole > 0, hole, np.arange(1, n + 1)) < 50)[0]  # larger gaps are sky
    m |= np.isin(hole, small)
    m = ndi.binary_opening(m, iterations=1)
    im = matte.rgba(a, ndi.gaussian_filter(m.astype(float), 0.8))
    im = im.crop(im.getbbox())
    return im, im.width / 2, im.height / 2


# ------------------------------------------------------------------- packing

def pack(name, frames, size=2048, pad=2):
    pages, order = [], sorted(frames, key=lambda k: -frames[k][0].height)
    for k in order:
        im = frames[k][0]
        w, h = im.width + pad * 2, im.height + pad * 2
        for p in pages:
            spot = next((s for s in p["shelves"] if s[1] >= h and s[2] + w <= size), None)
            if spot is None and p["y"] + h <= size:
                spot = [p["y"], h, 0]
                p["shelves"].append(spot)
                p["y"] += h
            if spot:
                break
        else:
            spot = [0, h, 0]
            p = dict(im=Image.new("RGBA", (size, size)), shelves=[spot], y=h, frames=[])
            pages.append(p)
        x, y = spot[2] + pad, spot[0] + pad
        spot[2] += w
        p["im"].paste(im, (x, y))
        full = dict(x=0, y=0, w=im.width, h=im.height)
        p["frames"].append(dict(filename=k, frame=dict(x=x, y=y, w=im.width, h=im.height), rotated=False, trimmed=False,
                                spriteSourceSize=full, sourceSize=dict(w=im.width, h=im.height),
                                pivot=dict(x=round(frames[k][1] / im.width, 4), y=round(frames[k][2] / im.height, 4))))
    atlas = {}
    for i, p in enumerate(pages):
        folder = os.path.join(OUT, name)
        os.makedirs(folder, exist_ok=True)
        p["im"].crop((0, 0, size, p["y"])).save(os.path.join(folder, f"{name}-{i}.webp"), quality=92, alpha_quality=96, method=6)
        for f in p["frames"]:
            q = f["frame"]
            # page, x, y, w, h, pivot x, pivot y (pixels)
            atlas[f["filename"]] = [i, q["x"], q["y"], q["w"], q["h"], round(f["pivot"]["x"] * q["w"], 1), round(f["pivot"]["y"] * q["h"], 1)]
    with open(os.path.join(OUT, name, name + ".json"), "w") as f:
        json.dump(atlas, f, separators=(",", ":"))
    print(name, len(frames), "frames,", len(pages), "page(s)")


def crisp(im):
    """Sharpen an enlarged painting the way anime upscalers do: pull pixels
    towards line centres (warp sharpening), which thins blurry outlines without
    the halos an unsharp mask would add."""
    a = np.asarray(im).astype(np.float64)
    lum = ndi.gaussian_filter(a @ np.array([0.3, 0.59, 0.11]), 0.8)
    edge = np.hypot(ndi.sobel(lum, 0), ndi.sobel(lum, 1))
    edge = ndi.gaussian_filter(np.minimum(edge / 170, 1), 1.5)
    gy, gx = np.gradient(edge)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]].astype(np.float64)
    k = 11.0
    at = [yy - np.clip(gy * k, -2.4, 2.4), xx - np.clip(gx * k, -2.4, 2.4)]
    out = np.dstack([ndi.map_coordinates(a[..., c], at, order=1, mode="nearest") for c in range(3)])
    soft = np.dstack([ndi.gaussian_filter(out[..., c], 1.6) for c in range(3)])
    return Image.fromarray(np.clip(out + (out - soft) * 0.55, 0, 255).round().astype(np.uint8))


def one_background(job):
    i, name = job
    sheet = Image.open(art("stages-sheet")).convert("RGB")
    w, h = sheet.width // 2, sheet.height // 2
    x, y = (i % 2) * w, (i // 2) * h
    im = sheet.crop((x + 4, y + 4, x + w - 4, y + h - 4))  # 4px seam between quadrants
    im = crisp(im.resize((2420, round(2420 * im.height / im.width)), Image.LANCZOS))
    edge = np.array(im)
    edge[:10] = edge[10]  # the sheet's dark frame survives on the top rows
    Image.fromarray(edge).save(os.path.join(OUT, "bg", f"{name}.webp"), quality=90, method=6)


def backgrounds():
    Image.open(art("main-background")).convert("RGB").save(
        os.path.join(OUT, "bg", "title.webp"), quality=90, method=6)


def main():
    for folder in ("bg", "units", "fx", "ui"):
        os.makedirs(os.path.join(OUT, folder), exist_ok=True)
    with ProcessPoolExecutor(max_workers=min(6, os.cpu_count() or 1)) as pool:
        bgs = [pool.submit(one_background, job) for job in enumerate(["grassland", "canyon", "snow", "lava"])]
        bg, fx = pool.submit(backgrounds), pool.submit(build_fx)
        units, line = build_units(pool.map(cut_sheet, [*SHEETS, *LINEUPS]))
        with open(os.path.join(OUT, "units", "rigs.json"), "w") as f:
            alphas = {k: np.asarray(units[k][0])[..., 3] / 255 for k in rigs.RIGS}
            skins = pool.map(rigs.skin, alphas.values(), rigs.RIGS.values())
            json.dump(dict(zip(alphas, skins)), f, separators=(",", ":"))
        packs = [pool.submit(pack, "units", units), pool.submit(pack, "ui", build_ui(line)), pool.submit(pack, "fx", fx.result())]
        for job in [bg, *bgs, *packs]:
            job.result()


if __name__ == "__main__":
    main()
