"""기와, 널빤지, 나무껍질, 나뭇잎 무늬를 칠한다. 이어 붙여도 이음새가 없다.
python tools/build_patterns.py      → assets/ground/ 의 roof, planks, bark, rings, leaf, needle
"""
import os
import cv2
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "ground")
S = 1024
rng = np.random.default_rng(8)


def noise(cells, blur=0):
    """이어지는 얼룩"""
    small = rng.random((cells[1], cells[0])).astype(np.float32)
    tile = np.tile(small, (3, 3))
    big = cv2.resize(tile, (S * 3, S * 3), interpolation=cv2.INTER_CUBIC)[S:2 * S, S:2 * S]
    return big


def strokes(along, across):
    """붓결: 한쪽으로 길게 늘인 얼룩"""
    return noise((across, along)) * .5 + noise((across * 2, along * 2)) * .3 + noise((across * 4, along * 3)) * .2


def save(name, rgb):
    cv2.imwrite(os.path.join(OUT, name + ".webp"), (np.clip(rgb, 0, 1) * 255).round().astype(np.uint8)[..., ::-1], [cv2.IMWRITE_WEBP_QUALITY, 90])
    print(name)


def roof():
    rows, cols = 8, 8
    y, x = np.mgrid[0:S, 0:S] / S
    out = np.zeros((S, S, 3), np.float32)
    done = np.zeros((S, S), bool)
    brush = strokes(6, 40)
    # 아래 줄이 위 줄에 덮이므로 위에 오는 것부터 칠하고 남은 곳만 채운다
    for r in range(rows):
        shift = .5 * (r % 2)
        tone = rng.normal(0, .11, cols)
        hue = rng.normal(0, .05, cols)
        v = (y * rows - r) % rows          # 0 = 기와의 위쪽
        u = (x * cols + shift) % cols
        k = u.astype(int) % cols
        fu = u - u.astype(int)
        tip = .84 + .16 * np.sqrt(np.clip(1 - (2 * fu - 1) ** 2, 0, 1))  # 둥근 끝
        on = (v < tip * 1.12) & ~done
        t = v / (tip * 1.12)
        c = np.stack([.20 + hue[k], .36 + hue[k] * .6, .66 + tone[k] * .4], -1) * (1 + tone[k])[..., None]
        c = c * (.62 + .50 * t)[..., None]                                  # 위쪽은 윗기와 그늘
        edge = np.minimum(np.minimum(fu, 1 - fu) * 1.1, (1 - t) * .9)
        c = np.where((edge < .035)[..., None], c * .30, np.where((edge < .085)[..., None] & (t > .5)[..., None], c * 1.38 + .04, c))
        c = c * (.84 + .34 * brush)[..., None]
        out[on] = c[on]
        done |= on & (v < tip * 1.12) & (v < 1.0)
    save("roof", out)


def planks():
    n = 5
    y, x = np.mgrid[0:S, 0:S] / S
    u = x * n
    k = u.astype(int) % n
    fu = u - u.astype(int)
    tone = rng.normal(0, .10, n)
    grain = np.zeros((S, S), np.float32)
    for i in range(n):
        g = strokes(5, 90)
        wave = .012 * np.sin(2 * np.pi * (y * (1 + i % 2) + i * .3))
        xi = ((x + wave) % 1 * S).astype(int) % S
        grain = np.where(k == i, g[(y * S).astype(int), xi], grain)
    lines = np.abs(((grain * 9) % 1) - .5) * 2
    c = np.array([.56, .36, .20], np.float32) * (1 + tone[k])[..., None] * (.66 + .62 * grain)[..., None]
    c = np.where((lines < .14)[..., None], c * .62, c)
    edge = np.minimum(fu, 1 - fu)
    c = np.where((edge < .03)[..., None], c * .25, np.where((edge < .075)[..., None], c * 1.28, c))
    for i in range(n):  # 옹이
        cy, cx = rng.random(), (i + .3 + .4 * rng.random()) / n
        dy = np.abs(y - cy); dy = np.minimum(dy, 1 - dy)
        d = np.hypot((x - cx) * 1.9, dy)
        c = np.where((d < .030)[..., None], c * (.45 + d * 12)[..., None], c)
    save("planks", c)


def bark():
    """세로로 갈라진 껍질"""
    y, x = np.mgrid[0:S, 0:S] / S
    warp = (noise((6, 3)) - .5) * .10 + (noise((14, 6)) - .5) * .04
    u = ((x + warp) * 9) % 9
    k = u.astype(int) % 9
    fu = u - u.astype(int)
    tone = rng.normal(0, .10, 9)
    cut = np.abs(((y * (3 + k % 3) + tone[k] * 9 + (noise((8, 8)) - .5) * .35) % 1) - .5) * 2   # 가로로 끊긴 틈
    brush = strokes(5, 60)
    c = np.array([.44, .30, .20], np.float32) * (1 + tone[k])[..., None] * (.60 + .74 * brush)[..., None]
    edge = np.minimum(np.minimum(fu, 1 - fu) * 1.0, (1 - cut) * .6)
    c = np.where((edge < .07)[..., None], c * .34, np.where((edge < .16)[..., None] & (fu < .5)[..., None], c * 1.35, c))
    save("bark", c)


def rings():
    """나이테"""
    y, x = np.mgrid[0:S, 0:S] / S - .5
    r = np.hypot(x, y) + (noise((5, 5)) - .5) * .045
    a = np.arctan2(y, x)
    line = np.abs(((r * 17) % 1) - .5) * 2
    c = np.array([.80, .60, .36], np.float32) * (.80 + .34 * strokes(20, 20))[..., None]
    c = np.where((line < .26)[..., None], c * .74, c)
    for t in (.4, 2.1, 3.9):  # 갈라진 금
        c = np.where((np.abs(np.angle(np.exp(1j * (a - t)))) * r < .006 + .012 * r)[..., None] & (r > .08)[..., None], c * .5, c)
    save("rings", np.where((r > .455)[..., None], np.array([.34, .23, .15]), c))


def leaves(name, count, length, width, base, spread, pointed):
    """잎을 어두운 것부터 겹겹이 그린다. 잎마다 먹선과 밝은 잎맥이 있다"""
    im = np.zeros((S, S, 3), np.float32) + np.array(base) * .30
    for n in range(count):
        k = n / count
        at = rng.random(2) * S
        ang = rng.normal(np.pi / 2, .5) if pointed else rng.random() * 2 * np.pi
        L, W = length * rng.uniform(.8, 1.2), width * rng.uniform(.8, 1.2)
        t = np.linspace(0, 1, 10)
        half = W * np.sin(np.pi * t ** (.75 if not pointed else .6)) * (1 if not pointed else (1 - t * .4))
        d, e = np.array([np.cos(ang), np.sin(ang)]), np.array([-np.sin(ang), np.cos(ang)])
        up = [t[i] * L * d + half[i] * e for i in range(10)]
        dn = [t[i] * L * d - half[i] * e for i in range(9, -1, -1)]
        tone = (.46 + .66 * k) * rng.uniform(.88, 1.12)
        c = np.array(base) * tone * (1 + rng.normal(0, spread, 3))
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                o = at + (ox, oy)
                if not (-L < o[0] < S + L and -L < o[1] < S + L):
                    continue
                q = lambda pts: [np.round((np.array(pts) + o) * 16).astype(np.int32)]
                cv2.fillPoly(im, q(up + dn), (c * .36).tolist(), cv2.LINE_AA, 4)
                inner = [p * .5 + t_ for p, t_ in zip([x * 1.0 for x in up + dn], [(x * .5) for x in up + dn])]
                small = [(p - .5 * L * d) * .84 + .5 * L * d for p in up + dn]
                cv2.fillPoly(im, q(small), c.tolist(), cv2.LINE_AA, 4)
                lit = [(p - .5 * L * d) * .80 + .5 * L * d for p in up] + [(t[i] * L * d - .5 * L * d) * .80 + .5 * L * d for i in range(9, -1, -1)]
                cv2.fillPoly(im, q(lit), np.minimum(c * 1.22 + .02, 1).tolist(), cv2.LINE_AA, 4)
    save(name, im)


roof()
planks()
bark()
rings()
leaves("leaf", 900, 92, 30, (.46, .66, .22), .06, False)
leaves("needle", 1500, 120, 13, (.26, .46, .28), .05, True)
