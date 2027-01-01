"""플레이어가 세우는 탑 셋과 뒤편의 성채를 짓는다. 탑의 앞은 -Y.
blender -b --factory-startup -P tools/gen3d/towers.py -- <models/built 폴더> [이름 ...]
"""
import math
import os
import random
import sys
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import castle
import rocks
from castle import Build
from plants import tube


def base(b, r=1.0, h=.95):
    """낮은 돌탑과 총안"""
    b.lathe((0, 0, 0), [(r * 1.16, 0), (r * 1.13, .16), (r, .26), (r * .97, h * .8), (r * 1.12, h * .9), (r * 1.12, h), (r * .8, h), (r * .8, h - .06), (0, h - .06)], "stone", 26)
    for i in range(9):
        a = math.tau * (i + .5) / 9
        b.box((math.cos(a) * r, math.sin(a) * r, h + .11), (.40, .26, .26), "stone", a + math.pi / 2, .04)
    random.seed(5)
    for _ in range(12):
        a, z = random.random() * math.tau, random.uniform(.36, h * .7)
        b.box((math.cos(a) * r * .97, math.sin(a) * r * .97, z), (.34, .12, .2), "stone", a + math.pi / 2, .03)


def beam(b, p, q, w, h, mat, cut=.02):
    """두 점을 잇는 각재"""
    p, q = Vector(p), Vector(q)
    d = (q - p)
    L = d.length
    d.normalize()
    side = d.cross(Vector((0, 0, 1)))
    side = side.normalized() if side.length > .01 else Vector((1, 0, 0))
    up = side.cross(d)
    m = Matrix((side, d, up)).transposed().to_4x4()
    m.translation = (p + q) / 2
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=(w, L, h), verts=bm.verts)
    if cut:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=cut, segments=2, affect="EDGES")
    bm.normal_update()
    k = castle.TILE.get(mat, 1)
    du = random.random()
    for f in bm.faces:
        n = f.normal
        pts = [v.co.copy() for v in f.verts]
        uv = [((v.x if abs(n.x) < .7 else v.z) / k + du, v.y / k) for v in pts]
        b.face([m @ v for v in pts], mat, uv)
    bm.free()


def ballista():
    b = Build("ballista")
    random.seed(1)
    base(b)
    b.lathe((0, 0, .88), [(.0, .0), (.34, .0), (.30, .12), (.18, .18), (.16, .52), (.26, .60), (0, .62)], "wood", 14)
    b.lathe((0, 0, 1.02), [(.31, 0), (.33, .05), (.31, .10)], "gold", 14)
    z = 1.60
    beam(b, (-.13, .95, z - .06), (-.13, -.85, z + .02), .12, .22, "wood")
    beam(b, (.13, .95, z - .06), (.13, -.85, z + .02), .12, .22, "wood")
    beam(b, (0, .9, z - .02), (0, -.95, z + .07), .13, .10, "iron")
    b.box((0, -.72, z + .02), (.62, .30, .40), "wood", 0, .05)
    b.box((0, -.90, z + .02), (.66, .06, .26), "gold", 0, .02)
    for s in (-1, 1):  # 활대: 바깥으로 갈수록 가늘고 뒤로 휜다
        pts = [(s * .20, -.74, z + .05), (s * .62, -.86, z + .08), (s * 1.02, -.78, z + .10), (s * 1.34, -.50, z + .11)]
        tube(b, pts, [.13, .115, .09, .05], "wood", 8)
        for q, r in ((pts[1], .135), (pts[2], .11)):
            tube(b, [(q[0] - s * .05, q[1] - .01, q[2]), (q[0] + s * .05, q[1] + .01, q[2])], [r, r], "gold", 10, cap=False)
        tube(b, [(s * 1.34, -.50, z + .11), (s * .03, .42, z + .12)], [.018, .018], "cream", 5, cap=False)
        b.lathe((s * .30, .62, z - .10), [(0, -.02), (.0, 0)], "iron", 3)
        for i in range(10):  # 톱니바퀴
            a = math.tau * i / 10
            b.box((s * .27, .62 + math.cos(a) * .22, z - .10 + math.sin(a) * .22), (.07, .10, .10), "iron", 0, .015)
        for i in range(12):
            a0, a1 = math.tau * i / 12, math.tau * (i + 1) / 12
            f = [(s * .30, .62, z - .1), (s * .30, .62 + math.cos(a0) * .2, z - .1 + math.sin(a0) * .2), (s * .30, .62 + math.cos(a1) * .2, z - .1 + math.sin(a1) * .2)]
            b.face(f if s > 0 else f[::-1], "gold" if i % 3 == 0 else "iron")
    # 얹힌 화살
    tube(b, [(0, .50, z + .15), (0, -1.05, z + .20)], [.035, .035], "wood", 7)
    b.lathe((0, 0, 0), [(0, 0), (0, 0)], "iron", 3)
    tip = Vector((0, -1.34, z + .21))
    for i in range(4):
        a0, a1 = math.tau * i / 4, math.tau * (i + 1) / 4
        r = lambda a: Vector((math.cos(a) * .10, -1.04, z + .20 + math.sin(a) * .10))
        b.face([r(a1), r(a0), tip], "iron")
        b.face([r(a0), r(a1), Vector((0, -.98, z + .2))], "iron")
    for a in (.5, 2.6, 4.7):
        d = Vector((math.cos(a), 0, math.sin(a))) * .12
        q = [Vector((0, .28, z + .16)), Vector((0, .50, z + .15)), Vector((0, .54, z + .15)) + d, Vector((0, .36, z + .16)) + d]
        b.face(q, "cloth", [(0, 0)] * 4); b.face(q[::-1], "cloth", [(0, 0)] * 4)
    for s in (-1, 1):  # 늘어진 천
        q = [(s * .30, -.90, z - .16), (s * .08, -.90, z - .16), (s * .08, -.93, z - .52), (s * .19, -.94, z - .42), (s * .30, -.93, z - .54)]
        q = [Vector(v) for v in q]
        b.face(q if s < 0 else q[::-1], "cloth", [(0, 0)] * 5); b.face(q[::-1] if s < 0 else q, "cloth", [(0, 0)] * 5)
    return b


def mortar():
    b = Build("mortar")
    random.seed(2)
    base(b)
    for s in (-1, 1):  # 받침 틀
        beam(b, (s * .40, .50, .92), (s * .40, -.06, 1.74), .16, .24, "wood")
        beam(b, (s * .40, -.62, .92), (s * .40, .0, 1.74), .16, .24, "wood")
        beam(b, (s * .40, .62, 1.00), (s * .40, -.70, 1.00), .18, .18, "wood")
    beam(b, (-.48, .52, 1.06), (.48, .52, 1.06), .14, .14, "wood")
    d = Vector((0, -.62, .78)).normalized()
    c = Vector((0, .0, 1.62))
    side = Vector((1, 0, 0)); up = d.cross(side)
    prof = [(0, -.66), (.20, -.64), (.36, -.52), (.42, -.34), (.42, -.10), (.37, .06), (.35, .55), (.37, .72), (.47, .78), (.48, .96), (.40, 1.0), (.29, .98), (.27, .5), (0, .45)]
    mats = ["bronze", "bronze", "bronze", "gold", "bronze", "gold", "bronze", "bronze", "gold", "gold", "bronze", "dark", "dark"]
    seg = 22
    at = lambda r, z, i: c + d * z + (side * math.cos(math.tau * i / seg) + up * math.sin(math.tau * i / seg)) * r
    for k in range(len(prof) - 1):
        (r0, z0), (r1, z1) = prof[k], prof[k + 1]
        for i in range(seg):
            if r0 < .001:
                q = [at(r0, z0, i), at(r1, z1, i + 1), at(r1, z1, i)]
            elif r1 < .001:
                q = [at(r0, z0, i), at(r0, z0, i + 1), at(r1, z1, i)]
            else:
                q = [at(r0, z0, i), at(r0, z0, i + 1), at(r1, z1, i + 1), at(r1, z1, i)]
            b.face(q, mats[k], [(0, 0)] * len(q))
    for s in (-1, 1):  # 축
        tube(b, [(s * .36, 0, 1.62), (s * .56, 0, 1.62)], [.13, .13], "iron", 12)
    for i in range(8):  # 포구 둘레의 못
        a = math.tau * i / 8
        p = c + d * .87 + (side * math.cos(a) + up * math.sin(a)) * .48
        b.box(p, (.08, .08, .08), "iron", 0, .02)
    tube(b, [c + d * -.5 + up * .30, c + d * -.55 + up * .46, c + d * -.42 + up * .58], [.025, .022, .02], "cream", 5)
    b.lathe(c + d * -.42 + up * .58, [(0, -.05), (.06, 0), (0, .09)], "lava", 7)
    for i, (x, y) in enumerate(((.72, .42), (.60, .62), (.80, .60))):  # 쌓인 포탄
        b.lathe((x * .82, y * .82, 1.02 + (.14 if i == 2 else 0)), [(0, -.11), (.08, -.08), (.11, 0), (.08, .08), (0, .11)], "iron", 10)
    for a in (-2.2, -.95):  # 붉은 천
        p = Vector((math.cos(a) * 1.10, math.sin(a) * 1.10, .84)); t = Vector((-math.sin(a), math.cos(a), 0)) * .17; o = Vector((math.cos(a), math.sin(a), 0)) * .03
        q = [p - t + o, p + t + o, p + t + o - Vector((0, 0, .44)), p + o * 1.5 - Vector((0, 0, .34)), p - t + o - Vector((0, 0, .44))]
        b.face(q[::-1], "red_cloth", [(0, 0)] * 5); b.face(q, "red_cloth", [(0, 0)] * 5)
    return b


def frost():
    b = Build("frost")
    random.seed(3)
    base(b)
    b.lathe((0, 0, .86), [(0, 0), (.58, 0), (.50, .14), (.34, .22), (.30, .34), (.44, .44), (.46, .52), (.38, .52), (.30, .44), (0, .42)], "silver", 18)
    for i in range(6):  # 갈고리 팔
        a = math.tau * i / 6
        c, s = math.cos(a), math.sin(a)
        tube(b, [(c * .42, s * .42, 1.34), (c * .66, s * .66, 1.56), (c * .62, s * .62, 1.90), (c * .44, s * .44, 2.06)], [.065, .06, .045, .012], "silver", 7)
    def gem(c, h, r, sides, seed, lean=(0, 0)):
        """위아래가 뾰족한 결정"""
        rnd = random.Random(seed)
        m = Matrix.Translation(c) @ Matrix.Rotation(lean[0], 4, "X") @ Matrix.Rotation(lean[1], 4, "Y")
        rim = [r * rnd.uniform(.9, 1.1) for _ in range(sides)]
        p = lambda i, k, z: m @ Vector((math.cos(math.tau * i / sides) * rim[i % sides] * k, math.sin(math.tau * i / sides) * rim[i % sides] * k, z))
        for i in range(sides):
            b.face([p(i, 1, -.12 * h), p(i + 1, 1, -.12 * h), p(i + 1, .86, .16 * h), p(i, .86, .16 * h)], "glowice", [(i / 3, 0), ((i + 1) / 3, 0), ((i + 1) / 3, .4), (i / 3, .4)])
            b.face([p(i, .86, .16 * h), p(i + 1, .86, .16 * h), m @ Vector((0, 0, h * .5))], "glowice", [(i / 3, .4), ((i + 1) / 3, .4), ((i + .5) / 3, 1)])
            b.face([p(i + 1, 1, -.12 * h), p(i, 1, -.12 * h), m @ Vector((0, 0, -h * .5))], "glowice", [((i + 1) / 3, 0), (i / 3, 0), ((i + .5) / 3, -.8)])
    gem((0, 0, 2.10), 1.55, .40, 7, 4)
    for i in range(3):
        a = math.tau * i / 3 + .4
        gem((math.cos(a) * .66, math.sin(a) * .66, 2.34 + .12 * i), .52, .12, 5, 10 + i, (math.sin(a) * .3, math.cos(a) * .3))
    for i in range(7):  # 성에
        a = math.tau * i / 7 + .2
        rocks.crystal(b, (math.cos(a) * .92, math.sin(a) * .92, .92), .44 + .14 * (i % 3), .09, "ice", 40 + i, (-math.sin(a) * .35, math.cos(a) * .35), 5)
    for i in range(5):
        a = math.tau * i / 5
        rocks.chunk(b, (math.cos(a) * 1.10, math.sin(a) * 1.10, .05), (.32, .30, .16), "ice", 60 + i, 9, top="snow", detail=2)
    return b


def keep():
    """성벽 너머로 보이는 본성"""
    b = Build("keep")
    random.seed(8)
    castle.round_tower(b, 0, 0, 3.6, 17, 7.5)
    castle.round_tower(b, 4.3, -1.4, 1.7, 13, 4.6)
    castle.round_tower(b, -4.2, -1.0, 1.9, 11, 4.8)
    castle.round_tower(b, 1.4, 3.6, 1.5, 20.5, 4.4)
    b.box((0, -2.2, 4.2), (10.5, 4.2, 8.4), "stone", 0, .12)
    castle.merlons(b, -5.2, 5.2, -4.2, 8.4, 8)
    for x, y, z in ((0, -3.62, 12.5), (-1.6, -3.3, 10.5), (1.6, -3.3, 10.5), (-2.4, -4.34, 5.2), (0, -4.34, 5.2), (2.4, -4.34, 5.2)):
        b.slit(x, y, z, 1.3)
    b.banner(0, -4.36, 4.0, 1.8, 3.0, out=.05)
    return b


ALL = dict(ballista=ballista, mortar=mortar, frost=frost, keep=keep)

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for name in args[1:] or ALL:
        ALL[name]().done(args[0], unit=True)
