"""나무와 풀숲을 짓는다.
blender -b --factory-startup -P tools/gen3d/plants.py -- <models/built 폴더> [이름 ...]
"""
import math
import os
import random
import sys
import bmesh
from mathutils import Matrix, Vector, noise
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: F401
import castle
import rocks
from castle import Build

castle.TILE.update({"leaf": 2.4, "needle": 2.6, "bark": 1.8})


def tube(b, pts, rad, mat, seg=9, twist=0.0, cap=True):
    """점을 잇는 굵기가 변하는 가지"""
    pts = [Vector(p) for p in pts]
    k = castle.TILE.get(mat, 1)
    rings, run = [], 0.0
    side = Vector((1, 0, 0))
    wrap = max(1, round(math.tau * max(rad) / k))
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = (side - d * side.dot(d)).normalized()
        up = d.cross(side)
        if i:
            run += (p - pts[i - 1]).length / k
        rings.append(([p + (side * math.cos(math.tau * j / seg + twist * i) + up * math.sin(math.tau * j / seg + twist * i)) * rad[i] for j in range(seg)], run))
    for (r0, v0), (r1, v1) in zip(rings, rings[1:]):
        for j in range(seg):
            n = (j + 1) % seg
            b.face([r0[j], r0[n], r1[n], r1[j]], mat, [(wrap * j / seg, v0), (wrap * (j + 1) / seg, v0), (wrap * (j + 1) / seg, v1), (wrap * j / seg, v1)])
    if cap:
        r, v = rings[-1]
        for j in range(seg):
            b.face([r[j], r[(j + 1) % seg], pts[-1] + (pts[-1] - pts[-2]).normalized() * rad[-1] * .6], mat, [(0, v), (.1, v), (.05, v + .1)])


def clump(b, c, size, mat, seed, bits=70, bit=.24, detail=3, rough=.20):
    """잎 뭉치: 울퉁불퉁한 공과, 윤곽을 흩뜨리는 낱잎"""
    rnd = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1)
    for v in bm.verts:
        n = v.co.normalized()
        v.co += n * (noise.noise(n * 2.0 + Vector((seed * 1.7, 0, 0))) * rough + abs(noise.noise(n * 4.3 + Vector((0, seed, 0)))) * rough * .6)
        if v.co.z < 0:
            v.co.z *= .72
    bm.transform(Matrix.Translation(c) @ Matrix.Diagonal((*size, 1)))
    bm.normal_update()
    k = castle.TILE[mat]
    du, dv = rnd.random(), rnd.random()
    faces = list(bm.faces)
    for f in faces:
        pts = [v.co.copy() for v in f.verts]
        n = f.normal
        a = max(range(3), key=lambda i: abs(n[i]))
        b.face(pts, mat, [((p.y if a == 0 else p.x) / k + du, (p.y if a == 2 else p.z) / k + dv) for p in pts])
    for _ in range(bits):
        f = rnd.choice(faces)
        p, n = f.calc_center_median(), f.normal
        t = n.cross(Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1)))).normalized()
        d = (n * .75 + t * .8 + Vector((0, 0, -.15))).normalized()
        e = d.cross(n).normalized() * bit * .30
        L = bit * rnd.uniform(.8, 1.3)
        u, w = rnd.random(), rnd.random()
        q = [p - n * .03, p + d * L * .5 + e, p + d * L, p + d * L * .5 - e]
        uv = [(u, w), (u + .03, w + .02), (u, w + .05), (u - .03, w + .02)]
        b.face(q, mat, uv)
        b.face(q[::-1], mat, uv[::-1])
    bm.free()


def roots(b, r, n, seed, mat="bark"):
    rnd = random.Random(seed)
    for i in range(n):
        a = math.tau * i / n + rnd.uniform(-.25, .25)
        L = r * rnd.uniform(1.7, 2.5)
        c, s = math.cos(a), math.sin(a)
        tube(b, [(c * r * .35, s * r * .35, r * 1.5), (c * r * .95, s * r * .95, r * .55), (c * L * .75, s * L * .75, .10), (c * L, s * L, -.10)], [r * .46, r * .38, r * .24, r * .10], mat, 7)


def oak():
    b = Build("oak")
    tube(b, [(0, 0, -.1), (.05, 0, .9), (-.10, .05, 1.9), (.05, 0, 2.9), (0, 0, 3.6)], [.62, .46, .40, .36, .26], "bark", 12)
    roots(b, .55, 6, 1)
    for i, (x, y, z) in enumerate(((1.35, .2, 4.0), (-1.4, -.2, 3.9), (.2, 1.3, 4.1), (-.2, -1.3, 4.0))):
        tube(b, [(x * .05, y * .05, 2.35), (x * .5, y * .5, 3.0), (x, y, z)], [.25, .19, .11], "bark", 8)
    for i, (x, y, z, s) in enumerate(((0, 0, 5.35, 1.55), (1.45, .25, 4.45, 1.25), (-1.5, -.2, 4.4, 1.3), (.2, 1.45, 4.5, 1.2), (-.15, -1.45, 4.45, 1.25), (1.0, -1.05, 5.1, 1.0), (-1.05, 1.0, 5.15, 1.05), (.9, 1.0, 5.55, .9), (-.95, -.9, 5.5, .95))):
        clump(b, (x, y, z), (s, s, s * .82), "leaf", i + 1, 80, .30)
    return b


def bush():
    b = Build("bush")
    for i, (x, y, z, s) in enumerate(((0, 0, .55, .72), (.62, .12, .38, .52), (-.6, .1, .40, .55), (.1, -.55, .36, .5), (-.05, .55, .38, .5))):
        clump(b, (x, y, z), (s, s, s * .85), "leaf", 20 + i, 50, .2, 3)
    rnd = random.Random(4)
    for _ in range(26):  # 흰 꽃
        a, e = rnd.random() * math.tau, rnd.uniform(.1, 1.3)
        p = Vector((math.cos(a) * math.cos(e) * 1.0, math.sin(a) * math.cos(e) * .95, .45 + math.sin(e) * .82))
        n = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e) + .3)).normalized()
        t = n.cross(Vector((0, 0, 1))).normalized(); w = n.cross(t)
        for k in range(5):
            g = math.tau * k / 5
            d, s = t * math.cos(g) + w * math.sin(g), t * -math.sin(g) + w * math.cos(g)
            b.face([p, p + d * .06 - s * .035, p + d * .11, p + d * .06 + s * .035], "cream", [(0, 0)] * 4)
        b.face([p + n * .012 + (t * math.cos(g) + w * math.sin(g)) * .025 for g in (0, 1.57, 3.14, 4.71)], "gold", [(0, 0)] * 4)
    return b


def conifer(name, snow):
    b = Build(name)
    tube(b, [(0, 0, -.1), (0, 0, 1.2), (0, 0, 7.6)], [.42, .30, .08], "bark", 10)
    roots(b, .36, 5, 3)
    rnd = random.Random(12)
    tiers = 7
    for t in range(tiers):
        k = t / (tiers - 1)
        r, z, h = 2.15 * (1 - k) ** .9 + .34, 1.35 + 5.6 * k, 1.9 - .75 * k
        lobes = 9 - int(k * 4)
        seg = lobes * 4
        turn, lean = rnd.random() * 6, rnd.uniform(-.04, .04)
        wave = [1 + .17 * math.cos(math.tau * i / 4) + rnd.uniform(-.04, .04) for i in range(seg)]
        ring = lambda q, zz, amp, drop: [Vector((math.cos(math.tau * i / seg + turn) * r * q * (1 + (wave[i] - 1) * amp), math.sin(math.tau * i / seg + turn) * r * q * (1 + (wave[i] - 1) * amp), z + zz - (wave[i] - 1) * drop + lean * r * q * math.cos(math.tau * i / seg))) for i in range(seg)]
        rows = [ring(.05, h, 0, 0), ring(.42, h * .50, .5, .2), ring(.76, h * .18, .9, .5), ring(1.0, -.06, 1.3, 1.1), ring(.80, -.02, .9, .6), ring(.10, .30, 0, 0)]
        mats = ["snow", "snow", "needle", "needle", "needle"] if snow else ["needle"] * 5
        K, run = 2.6, 0.0
        n = max(2, round(math.tau * r / K))
        for a in range(5):
            step = (rows[a + 1][0] - rows[a][0]).length / K
            for i in range(seg):
                j = (i + 1) % seg
                uv = [(n * i / seg, -run), (n * i / seg, -run - step), (n * (i + 1) / seg, -run - step), (n * (i + 1) / seg, -run)]
                b.face([rows[a][i], rows[a + 1][i], rows[a + 1][j], rows[a][j]], mats[a], uv)
            run += step
    return b


def pine():
    return conifer("pine", False)


def snowpine():
    return conifer("snowpine", True)


def deadtree():
    b = Build("deadtree")
    rnd = random.Random(21)
    roots(b, .5, 6, 7)

    def grow(p, d, r, L, depth):
        pts, rad = [Vector(p)], [r]
        n = 4
        for i in range(n):
            d = (d + Vector((rnd.gauss(0, .26), rnd.gauss(0, .26), rnd.gauss(.02, .16)))).normalized()
            pts.append(pts[-1] + d * L / n)
            rad.append(r * (1 - .42 * (i + 1) / n))
        tube(b, pts, rad, "bark", 9 if depth < 2 else 6)
        if depth >= 3:
            return
        kids = 3 if depth == 0 else 2 if depth == 1 else 2
        for k in range(kids + (depth == 0)):
            a = math.tau * k / (kids + (depth == 0)) + rnd.uniform(-.4, .4)
            side = Vector((math.cos(a), math.sin(a), 0))
            i = -1 if k < kids else -2
            grow(pts[i], (d * .55 + side * .85 + Vector((0, 0, .25))).normalized(), rad[i] * .74, L * rnd.uniform(.6, .78), depth + 1)
    grow((0, 0, -.1), Vector((.08, 0, 1)), .46, 2.6, 0)
    return b


def cactus():
    b = Build("cactus")

    def rib(pts, rad):
        pts = [Vector(p) for p in pts]
        seg = 20
        rings, run, side = [], 0.0, Vector((1, 0, 0))
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = (side - d * side.dot(d)).normalized(); up = d.cross(side)
            run += (p - pts[i - 1]).length if i else 0
            rings.append(([p + (side * math.cos(math.tau * j / seg) + up * math.sin(math.tau * j / seg)) * rad[i] * (1 if j % 2 == 0 else .84) for j in range(seg)], run))
        for (r0, v0), (r1, v1) in zip(rings, rings[1:]):
            for j in range(seg):
                n = (j + 1) % seg
                b.face([r0[j], r0[n], r1[n], r1[j]], "cactus", [(j / 4, v0 * 2), ((j + 1) / 4, v0 * 2), ((j + 1) / 4, v1 * 2), (j / 4, v1 * 2)])
        rnd = random.Random(len(pts))
        for (r0, v0) in rings[1:-1]:  # 가시
            for j in range(0, seg, 2):
                p = r0[j]; c = sum(r0, Vector()) / seg; n = (p - c).normalized()
                t = Vector((0, 0, 1)) if abs(n.z) < .8 else Vector((1, 0, 0))
                e = n.cross(t).normalized() * .02
                q = [p - e, p + e, p + n * .11 + t * rnd.uniform(-.05, .05)]
                b.face(q, "cream", [(0, 0)] * 3); b.face(q[::-1], "cream", [(0, 0)] * 3)
    dome = lambda x, y, z, r: [(x, y, z + r * .55), (x, y, z + r * .9), (x, y, z + r * 1.05)]
    rib([(0, 0, -.1), (0, 0, .5), (0, 0, 1.2), (0, 0, 1.9), (0, 0, 2.5), (0, 0, 2.9), *dome(0, 0, 2.9, .4)], [.40, .44, .46, .45, .43, .40, .30, .17, .02])
    rib([(.3, 0, 1.15), (.75, 0, 1.15), (1.0, 0, 1.35), (1.05, 0, 1.8), (1.05, 0, 2.2), *dome(1.05, 0, 2.2, .28)], [.26, .27, .28, .28, .27, .20, .11, .02])
    rib([(-.3, .05, 1.6), (-.68, .05, 1.62), (-.86, .05, 1.8), (-.9, .05, 2.2), *dome(-.9, .05, 2.2, .24)], [.22, .23, .24, .23, .17, .09, .02])
    for (x, y, z, s) in ((0, 0, 3.28, .34), (1.05, 0, 2.46, .22)):  # 꽃
        for k in range(16):
            a = math.tau * k / 8 + (.39 if k >= 8 else 0)
            e = .5 if k >= 8 else .15
            d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e) + .1)); w = Vector((-math.sin(a), math.cos(a), 0)) * s * .22
            p = Vector((x, y, z))
            q = [p, p + d * s * .6 - w, p + d * s, p + d * s * .6 + w]
            b.face(q, "petal", [(0, 0)] * 4); b.face(q[::-1], "petal", [(0, 0)] * 4)
        b.lathe((x, y, z), [(0, 0), (s * .2, .03), (s * .18, .08), (0, .11)], "gold", 8)
    for i, (x, y, s) in enumerate(((.55, -.35, .3), (-.5, -.3, .34), (.1, .6, .3), (-.2, -.62, .22))):
        rocks.chunk(b, (x, y, s * .35), (s, s, s * .7), "red", 300 + i, 10, detail=2)
    return b


ALL = dict(oak=oak, bush=bush, pine=pine, snowpine=snowpine, deadtree=deadtree, cactus=cactus)

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for name in args[1:] or ALL:
        ALL[name]().done(args[0], unit=True)
