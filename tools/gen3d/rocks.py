"""바위, 수정, 포털 같은 돌붙이를 깎는다. 무늬는 assets/ground 의 것을 실제 크기로 입힌다.
blender -b --factory-startup -P tools/gen3d/rocks.py -- <models/built 폴더> [이름 ...]
키를 1로 맞춰 내보내고, 게임은 Prop.make(이름, 키)로 세운다.
"""
import math
import os
import random
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector, noise
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import castle
from castle import Build

castle.TILE.update({"rock": 2.0, "violet": 2.0, "red": 3.4, "ice": 1.6, "basalt": 1.8, "moss": 1.6, "snow": 2.4, "cobble": 1.9, "bark": 1.6})


def chunk(b, c, size, mat, seed, cuts=13, tilt=(0, 0, 0), top=None, detail=3):
    """공을 여러 평면으로 깎아 모난 바위를 만든다. top 은 위를 덮는 재질(이끼, 눈)"""
    rnd = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1)
    planes = []
    for _ in range(cuts):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, .8))).normalized()
        planes.append((d, rnd.uniform(.62, .86)))
    for v in bm.verts:
        for d, k in planes:
            over = v.co.dot(d) - k
            if over > 0:
                v.co -= d * over
        v.co += v.co.normalized() * (noise.noise(v.co * 2.6 + Vector((seed, 0, 0))) * .05)
    m = Matrix.Translation(c) @ Matrix.Rotation(tilt[2], 4, "Z") @ Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[1], 4, "Y") @ Matrix.Diagonal((*size, 1))
    bm.transform(m)
    bm.normal_update()
    du, dv = rnd.random(), rnd.random()
    for f in bm.faces:
        pts = [v.co.copy() for v in f.verts]
        n = f.normal
        use = top if top and n.z > .58 + .25 * noise.noise(f.calc_center_median() * 2.2) else mat
        if min(p.z for p in pts) < -.35 * size[2] and c[2] <= size[2] * .5 and max(p.z for p in pts) < -.05:
            continue  # 땅속
        k = castle.TILE[use]
        a = max(range(3), key=lambda i: abs(n[i]))
        uv = [((p.y if a == 0 else p.x) / k + du, (p.y if a == 2 else p.z) / k + dv) for p in pts]
        b.face(pts, use, uv)
    bm.free()


def crystal(b, c, h, r, mat, seed, lean=(0, 0), sides=6):
    """끝이 뾰족한 기둥"""
    rnd = random.Random(seed)
    m = Matrix.Translation(c) @ Matrix.Rotation(lean[0], 4, "X") @ Matrix.Rotation(lean[1], 4, "Y") @ Matrix.Rotation(rnd.random() * 6, 4, "Z")
    rim = [r * rnd.uniform(.85, 1.15) for _ in range(sides)]
    knee = [h * rnd.uniform(.66, .8) for _ in range(sides)]
    ring = lambda k, z: [m @ Vector((math.cos(math.tau * i / sides) * rim[i] * k, math.sin(math.tau * i / sides) * rim[i] * k, z if z is not None else knee[i])) for i in range(sides)]
    low, mid, tip = ring(.72, -.2), ring(1.0, None), m @ Vector((rnd.uniform(-.1, .1) * r, rnd.uniform(-.1, .1) * r, h))
    k = castle.TILE.get(mat, 1)
    u = rnd.random()
    for i in range(sides):
        j = (i + 1) % sides
        w = (low[j] - low[i]).length / k
        b.face([low[i], low[j], mid[j], mid[i]], mat, [(u, 0), (u + w, 0), (u + w, knee[j] / k), (u, knee[i] / k)])
        b.face([mid[i], mid[j], tip], mat, [(u, knee[i] / k), (u + w, knee[j] / k), (u + w / 2, h / k)])
        u += w


def portal():
    b = Build("portal")
    rnd = random.Random(3)
    n, rx, rz, zc = 17, 2.62, 2.75, 2.95
    for i in range(n):
        a = math.tau * i / n - math.pi / 2
        s = rnd.uniform(.62, .95) * (1.15 if abs(math.cos(a)) > .5 else 1)
        chunk(b, (math.cos(a) * rx, rnd.uniform(-.12, .12), zc + math.sin(a) * rz), (s * 1.05, s * .95, s * .82), "violet", 20 + i, 15, (rnd.uniform(-.2, .2), -a + math.pi / 2, rnd.uniform(-.3, .3)), detail=3)
    for i, (x, y, s) in enumerate(((-2.9, -.5, 1.1), (2.9, -.4, 1.15), (-1.3, -.9, .75), (1.2, -1.0, .8), (-3.3, .6, .9), (3.4, .5, .85), (0, -1.1, .6))):
        chunk(b, (x, y, .12), (s * 1.1, s * .9, s * .62), "violet", 70 + i, 14, (0, 0, i))
    for i, (x, y, z, h, r, lx, ly) in enumerate(((-3.05, -.45, .6, 1.9, .26, .15, -.35), (-3.5, -.2, .4, 1.3, .2, .1, -.7), (3.1, -.45, .6, 2.1, .28, .2, .32), (3.55, -.1, .4, 1.3, .2, 0, .75), (-2.3, -.3, 5.0, 1.2, .2, .1, -.7),
                                               (2.3, -.3, 5.1, 1.35, .22, .1, .65), (.25, -.2, 5.95, 1.3, .24, .1, .12), (-.5, -.1, 5.9, .9, .17, .1, -.3), (-1.5, -1.0, .2, .8, .15, .4, -.2), (1.6, -1.1, .2, .9, .16, .45, .2))):
        crystal(b, (x, y, z), h, r, "crystal", 90 + i, (lx, ly))
    return b


def boulder():
    b = Build("boulder")
    chunk(b, (0, 0, .62), (1.05, .9, .85), "rock", 5, 12, (.1, .1, 0), "moss", 4)
    chunk(b, (.95, -.35, .2), (.42, .38, .34), "rock", 6, 11, top="moss")
    return b


def rocks():
    b = Build("rocks")
    for i, (x, y, s) in enumerate(((-.5, .1, .8), (.55, .2, .62), (.1, -.55, .5), (-.95, -.5, .34), (1.15, -.25, .3))):
        chunk(b, (x, y, s * .45), (s, s * .88, s * .78), "rock", 30 + i, 12, (0, 0, i * 1.3), "moss")
    return b


def mesa():
    """층층이 깎인 사암 기둥. 세로로는 같은 윤곽이 이어지고 층마다 들고 난다"""
    b = Build("mesa")
    rnd = random.Random(9)
    seg, K = 22, castle.TILE["red"]
    outline = [1 + .20 * math.sin(i * 1.13) + .13 * math.sin(i * 2.9 + 1) + rnd.uniform(-.07, .07) for i in range(seg)]
    rows, z, r = [(1.95, -.1), (1.75, .35)], .35, 1.55
    while z < 8.2:
        h = rnd.uniform(.55, 1.15)
        lip = rnd.uniform(.02, .16)
        rows += [(r + lip, z + .06), (r + lip * .9, z + h * .7), (r - .10, z + h)]
        z += h
        r = max(.95, r - rnd.uniform(-.06, .17))
    rows += [(r * .86, z + .12), (r * .5, z + .2)]
    at = lambda k, i: Vector((math.cos(math.tau * i / seg) * rows[k][0] * (1 + (outline[i % seg] - 1) * (1 + .25 * math.sin(k * 1.9 + i))),
                              math.sin(math.tau * i / seg) * rows[k][0] * (1 + (outline[i % seg] - 1) * (1 + .25 * math.sin(k * 1.9 + i))) * .88, rows[k][1]))
    for k in range(len(rows) - 1):
        for i in range(seg):
            q = [at(k, i), at(k, i + 1), at(k + 1, i + 1), at(k + 1, i)]
            uv = [(3 * (i + d) / seg, rows[k + e][1] / K) for d, e in ((0, 0), (1, 0), (1, 1), (0, 1))]
            b.face(q, "red", uv)
    top = len(rows) - 1
    for i in range(seg):
        b.face([at(top, i), at(top, i + 1), Vector((0, 0, rows[top][1] + .05))], "red")
    for i, (x, y, s) in enumerate(((1.9, -.7, .75), (-1.8, .6, .9), (-1.1, -1.6, .55), (1.2, 1.5, .5))):
        chunk(b, (x, y, s * .4), (s, s, s * .8), "red", 60 + i, 11)
    return b


def icerock():
    b = Build("icerock")
    chunk(b, (0, 0, .25), (1.0, .85, .5), "ice", 11, 12, top="snow")
    chunk(b, (.75, .35, .15), (.55, .5, .35), "ice", 12, 12, top="snow")
    for i, (x, y, h, r, lx, ly) in enumerate(((0, .05, 2.5, .36, .05, .05), (-.42, .0, 1.8, .28, .05, -.32), (.42, -.05, 1.9, .28, .1, .34), (.05, -.42, 1.3, .22, .5, .05), (-.6, -.3, 1.0, .18, .45, -.5), (.75, .25, 1.15, .2, -.2, .6), (-.15, .5, 1.5, .24, -.35, -.1))):
        crystal(b, (x, y, .15), h, r, "ice", 50 + i, (lx, ly))
    return b


def obsidian():
    b = Build("obsidian")
    chunk(b, (0, 0, .25), (1.05, .95, .5), "basalt", 14, 12)
    chunk(b, (-.8, .3, .2), (.5, .5, .4), "basalt", 15, 11)
    for i, (x, y, h, r, lx, ly) in enumerate(((0, 0, 4.2, .44, .03, .03), (-.45, .1, 3.0, .34, .0, -.2), (.5, .0, 3.3, .36, .05, .2), (.1, -.5, 2.0, .28, .3, .02), (-.7, -.3, 1.6, .24, .25, -.42), (.85, -.25, 1.8, .24, .2, .42), (.1, .55, 2.5, .3, -.24, .0))):
        crystal(b, (x, y, .1), h, r, "basalt", 80 + i, (lx, ly), 5)
    for i in range(9):  # 틈으로 비치는 용암
        a = math.tau * i / 9
        crystal(b, (math.cos(a) * .78, math.sin(a) * .7, .08), .34, .13, "lava", 120 + i, (math.sin(-a) * .8, math.cos(a) * .8), 4)
    return b


def pad():
    b = Build("pad")
    b.lathe((0, 0, 0), [(2.05, 0), (2.02, .22), (1.92, .30), (1.55, .30), (1.52, .24), (0, .24)], "cobble", 40)
    rnd = random.Random(2)
    for i in range(18):
        a = math.tau * i / 18
        b.box((math.cos(a) * 1.78, math.sin(a) * 1.78, .20 + rnd.uniform(-.02, .03)), (.57, .44, .34), "stone", a + math.pi / 2, .05)
    flat = lambda a, r, z=.255: (math.cos(a) * r, math.sin(a) * r, z)
    for r0, r1 in ((1.20, 1.30), (.62, .70)):
        for i in range(40):
            a0, a1 = math.tau * i / 40, math.tau * (i + 1) / 40
            b.face([flat(a0, r0), flat(a0, r1), flat(a1, r1), flat(a1, r0)], "gold")
    for i in range(8):
        a = math.tau * i / 8
        b.face([flat(a - .05, .70), flat(a - .03, 1.20), flat(a + .03, 1.20), flat(a + .05, .70)], "gold")
        b.face([flat(a + .39 - .12, .86), flat(a + .39, 1.10), flat(a + .39 + .12, .86), flat(a + .39, .74)][::-1], "gold")
    return b


def brazier():
    b = Build("brazier")
    b.lathe((0, 0, 0), [(0, 1.16), (.20, 1.14), (.44, 1.24), (.58, 1.42), (.62, 1.58), (.68, 1.60), (.68, 1.68), (.58, 1.68), (.50, 1.54), (0, 1.50)], "iron", 18)
    b.lathe((0, 0, 0), [(.60, 1.60), (.70, 1.61), (.70, 1.67), (.60, 1.68)], "gold", 18)
    b.lathe((0, 0, 0), [(0, .0), (.34, 0), (.36, .08), (.20, .16), (.10, .26), (.085, .6), (.15, .68), (.085, .76), (.10, 1.06), (.22, 1.16)], "iron", 12)
    for i in range(3):
        a = math.tau * i / 3 + .5
        b.box((math.cos(a) * .34, math.sin(a) * .34, .07), (.44, .15, .14), "iron", a, .03)
        b.lathe((math.cos(a) * .56, math.sin(a) * .56, .09), [(0, -.10), (.09, -.05), (.11, .0), (.08, .08), (0, .12)], "gold", 8)
    rnd = random.Random(1)
    for i in range(7):  # 타는 나무토막과 숯
        a = rnd.random() * 6.28
        b.box((math.cos(a) * .25, math.sin(a) * .25, 1.60), (.42, .13, .13), "wood" if i % 2 else "lava", a + .6, .03)
    return b


def stump():
    b = Build("stump")
    rnd = random.Random(6)
    seg = 22
    prof = [(1.15, 0), (.86, .14), (.70, .34), (.62, .70), (.64, 1.0), (.66, 1.06)]
    lump = [1 + .10 * math.sin(i * 1.7) + .07 * rnd.uniform(-1, 1) for i in range(seg)]
    root = [1 + .55 * max(0, math.sin(i / seg * math.tau * 2.5)) for i in range(seg)]
    at = lambda k, i: ((prof[k][0] * lump[i % seg] * (root[i % seg] if k == 0 else 1 + (root[i % seg] - 1) * .4 if k == 1 else 1)) * math.cos(math.tau * i / seg),
                       (prof[k][0] * lump[i % seg] * (root[i % seg] if k == 0 else 1 + (root[i % seg] - 1) * .4 if k == 1 else 1)) * math.sin(math.tau * i / seg), prof[k][1])
    for k in range(len(prof) - 1):
        for i in range(seg):
            b.face([at(k, i), at(k, i + 1), at(k + 1, i + 1), at(k + 1, i)], "bark", [(i * 3 / seg, prof[k][1]), ((i + 1) * 3 / seg, prof[k][1]), ((i + 1) * 3 / seg, prof[k + 1][1]), (i * 3 / seg, prof[k + 1][1])])
    top = [Vector(at(len(prof) - 1, i)) for i in range(seg)]
    c = Vector((0, 0, 1.04))
    for i in range(seg):
        p, q = top[i], top[(i + 1) % seg]
        uv = lambda v: (v.x * .5 + .5, v.y * .5 + .5)
        b.face([c, p, q], "rings", [uv(c), uv(p), uv(q)])
    for i, (x, y, z, s) in enumerate(((.62, -.30, .55, .30), (.72, -.05, .36, .22), (-.2, .25, 1.05, .22), (-.66, -.28, .62, .24))):  # 버섯
        b.lathe((x, y, z), [(.05 * s * 4, 0), (.045 * s * 4, .5 * s)], "cream", 8)
        b.lathe((x, y, z + .42 * s), [(.0, .0), (.55 * s, .02 * s), (.58 * s, .12 * s), (.42 * s, .38 * s), (0, .52 * s)], "cap", 12)
    return b


ALL = dict(portal=portal, boulder=boulder, rocks=rocks, mesa=mesa, icerock=icerock, obsidian=obsidian, pad=pad, brazier=brazier, stump=stump)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for name in args[1:] or ALL:
        ALL[name]().done(args[0], unit=True)
