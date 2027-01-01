"""성문과 성벽을 짓는다. 돌 무늬(assets/ground/wall.webp)를 실제 크기로 입히고, 틈 그늘은 꼭짓점 색으로 굽는다.
blender -b --factory-startup -P tools/gen3d/castle.py -- <models/castle 폴더>
앞은 -Y. 재질 이름(stone, roof, wood, iron, gold, cloth, dark)을 게임(game/castle.gd)이 보고 무늬를 입힌다.
"""
import math
import random
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector

TILE = {"stone": 3.2, "roof": 2.6, "wood": 2.4}
random.seed(4)


class Build:
    def __init__(self, name):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.name, self.bm = name, bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("uv")
        self.mats = []

    def mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def face(self, pts, mat, uvs=None):
        vs = [self.bm.verts.new(p) for p in pts]
        f = self.bm.faces.new(vs)
        f.material_index = self.mat(mat)
        if uvs is None:  # 면이 보는 쪽에 맞춰 실제 크기로 펼친다
            f.normal_update()
            n = f.normal
            k = TILE.get(mat, 1)
            if abs(n.z) > .7:
                uvs = [(p[0] / k, p[1] / k) for p in pts]
            else:
                side = Vector((0, 0, 1)).cross(n).normalized()
                uvs = [(Vector(p).dot(side) / k, p[2] / k) for p in pts]
        for l, u in zip(f.loops, uvs):
            l[self.uv].uv = u
        return f

    def box(self, c, s, mat, turn=0.0, cut=.0, shift=None):
        """모서리를 깎은 상자. shift 는 무늬를 밀어 똑같은 돌이 되풀이되지 않게 한다"""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=s, verts=bm.verts)
        if cut:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=cut, segments=2, affect="EDGES", profile=.6)
        bm.transform(Matrix.Translation(c) @ Matrix.Rotation(turn, 4, "Z"))
        k = TILE.get(mat, 1)
        du, dv = (random.random(), random.random()) if shift is None else shift
        bm.normal_update()
        for f in bm.faces:
            n = f.normal
            pts = [v.co.copy() for v in f.verts]
            if abs(n.z) > .7:
                uvs = [(p.x / k + du, p.y / k + dv) for p in pts]
            else:
                flat = Vector((n.x, n.y, 0)).normalized()
                side = Vector((0, 0, 1)).cross(flat)
                uvs = [(p.dot(side) / k + du, p.z / k + dv) for p in pts]
            self.face(pts, mat, uvs)
        bm.free()

    def lathe(self, c, rings, mat, seg=28, start=0.0, arc=math.tau):
        """(반지름, 높이) 목록을 돌려 만든다"""
        k = TILE.get(mat, 1)
        rim = max(r for r, _ in rings) * arc
        n = max(1, round(rim / k))
        run = [0.0]
        for (r0, z0), (r1, z1) in zip(rings, rings[1:]):
            run.append(run[-1] + math.hypot(r1 - r0, z1 - z0) / k)
        at = lambda r, z, i: (c[0] + r * math.cos(start + arc * i / seg), c[1] + r * math.sin(start + arc * i / seg), c[2] + z)
        for a in range(len(rings) - 1):
            (r0, z0), (r1, z1) = rings[a], rings[a + 1]
            for i in range(seg):
                u0, u1 = n * i / seg, n * (i + 1) / seg
                if r1 < .001:
                    self.face([at(r0, z0, i), at(r0, z0, i + 1), at(r1, z1, i)], mat, [(u0, run[a]), (u1, run[a]), ((u0 + u1) / 2, run[a + 1])])
                elif r0 < .001:
                    self.face([at(r0, z0, i), at(r1, z1, i + 1), at(r1, z1, i)], mat, [((u0 + u1) / 2, run[a]), (u1, run[a + 1]), (u0, run[a + 1])])
                else:
                    self.face([at(r0, z0, i), at(r0, z0, i + 1), at(r1, z1, i + 1), at(r1, z1, i)], mat, [(u0, run[a]), (u1, run[a]), (u1, run[a + 1]), (u0, run[a + 1])])

    def banner(self, x, y, top, w, h, turn=0.0, out=.0):
        """끝이 갈라진 깃발. 금색 테두리와 해 무늬"""
        m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z")
        sway = lambda u, v: -.05 - .07 * math.sin(v * 5 + u * 2) * v - out
        cols, rows = 8, 12
        def p(u, v, lift=0.0, grow=0.0):
            drop = h * v
            if v > .99:
                drop -= (.5 - abs(u - .5)) * h * -.16
            return m @ Vector(((u - .5) * (w + grow), sway(u, v) - lift, top - drop + grow * .5 * (1 - 2 * v)))
        for i in range(cols):
            for j in range(rows):
                q = [(i / cols, (j + 1) / rows), ((i + 1) / cols, (j + 1) / rows), ((i + 1) / cols, j / rows), (i / cols, j / rows)]
                self.face([p(*a) for a in q], "cloth", [(a[0], a[1]) for a in q])
                self.face([p(*a, -.05, .22) for a in q], "gold", [(a[0], a[1]) for a in q])
                self.face([p(*a, -.055, .22) for a in reversed(q)], "cloth", [(a[0], a[1]) for a in q])
        c = (.5, .36)
        for i in range(24):  # 해: 둥근 가운데와 빛살
            a0, a1 = math.tau * i / 24, math.tau * (i + 1) / 24
            r = lambda a, k: (c[0] + math.cos(a) * k * .24, c[1] + math.sin(a) * k * .24 * w / h)
            spike = .95 if i % 3 == 0 else .62
            self.face([p(*c, .03), p(*r(a1, .5), .03), p(*r(a0, .5), .03)], "gold")
            if i % 3 == 0:
                mid = (a0 + a1) / 2
                self.face([p(*r(mid - .16, .56), .03), p(*r(mid, spike), .03), p(*r(mid + .16, .56), .03)][::-1], "gold")
        self.box(m @ Vector((0, -.06 - out, top + .06)), (w + .5, .13, .13), "wood", turn, .03)
        for s in (-1, 1):
            self.lathe(m @ Vector((s * (w / 2 + .3), -.06 - out, top + .06)), [(0, -.13), (.10, -.08), (.13, 0), (.10, .08), (0, .13)], "gold", 10)

    def slit(self, x, y, z, h, turn=0.0):
        """활 쏘는 틈과 돌 테두리"""
        m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z")
        self.box(m @ Vector((0, -.03, z)), (.26, .12, h), "dark", turn)
        for s in (-1, 1):
            self.box(m @ Vector((s * .25, -.05, z)), (.24, .24, h + .1), "stone", turn, .04)
        self.box(m @ Vector((0, -.06, z + h / 2 + .13)), (.78, .28, .26), "stone", turn, .05)
        self.box(m @ Vector((0, -.07, z - h / 2 - .1)), (.78, .32, .2), "stone", turn, .05)

    def done(self, out, unit=False):
        """그늘을 굽고 내보낸다. unit 이면 키를 1로 줄인다"""
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        for n in self.mats:
            me.materials.append(bpy.data.materials.new(n))
        ob = bpy.data.objects.new(self.name, me)
        sc = bpy.context.scene
        sc.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
        floor = bpy.data.meshes.new("floor")
        floor.from_pydata([(-40, -40, 0), (40, -40, 0), (40, 40, 0), (-40, 40, 0)], [], [(0, 1, 2, 3)])
        sc.collection.objects.link(bpy.data.objects.new("floor", floor))
        col = me.color_attributes.new("ao", "BYTE_COLOR", "CORNER")
        me.color_attributes.active_color = col
        sc.render.engine = "CYCLES"
        sc.cycles.device = "CPU"
        sc.cycles.samples = 32
        sc.render.threads_mode, sc.render.threads = "FIXED", 4
        sc.world = bpy.data.worlds.new("w")
        sc.world.light_settings.distance = 2.2
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        for d in col.data:
            v = .34 + .66 * min(1, d.color[0] * 1.15)
            d.color = (v, v, v, 1)
        if unit:
            k = 1 / max(v.co.z for v in me.vertices)
            me.transform(Matrix.Scale(k, 4))
        ob.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f"{out}/{self.name}.glb", use_selection=True, export_format="GLB", export_materials="EXPORT", export_vertex_color="ACTIVE",
                                  export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_yup=True, export_animations=False)
        print(self.name, "삼각형", sum(len(p.vertices) - 2 for p in me.polygons), "크기", [round(x, 2) for x in ob.dimensions], flush=True)


def loose_stones(b, n, spot):
    """벽에서 조금 튀어나온 돌. 밋밋한 면과 윤곽을 깬다"""
    for _ in range(n):
        x, y, z, turn = spot()
        w, h = random.uniform(.5, .95), random.uniform(.26, .46)
        b.box((x, y, z), (w, .30, h), "stone", turn, .07)


def merlons(b, x0, x1, y, z, n, depth=.55):
    step = (x1 - x0) / n
    for i in range(n):
        x = x0 + step * (i + .5)
        b.box((x, y, z + .5), (step * .58, depth, 1.0), "stone", 0, .06)
        b.box((x, y, z + 1.06), (step * .68, depth + .14, .18), "stone", 0, .05)


def round_tower(b, x, y, r, h, roof):
    b.lathe((x, y, 0), [(r * 1.16, 0), (r * 1.12, .5), (r * 1.02, 1.3), (r, 2.0), (r * .98, h * .82), (r * 1.02, h * .86), (r * 1.17, h * .92), (r * 1.17, h)], "stone")
    b.lathe((x, y, 0), [(r * 1.17, h), (r * .9, h), (r * .9, h - .6), (0, h - .6)], "stone")
    for i in range(14):  # 받침돌
        a = math.tau * i / 14
        b.box((x + math.cos(a) * r * 1.10, y + math.sin(a) * r * 1.10, h * .89), (.24, .34, .42), "stone", a - math.pi / 2, .05)
    for i in range(10):
        a = math.tau * (i + .5) / 10
        b.box((x + math.cos(a) * r * 1.05, y + math.sin(a) * r * 1.05, h + .36), (r * .40, .42, .78), "stone", a - math.pi / 2, .06)
    if roof:
        R = r * 1.34
        b.lathe((x, y, h + .62), [(R * .93, -.14), (R, 0), (R * .97, .10), (R * .68, roof * .30), (R * .40, roof * .58), (R * .17, roof * .84), (.07, roof)], "roof", 24)
        b.lathe((x, y, h + .62), [(0, -.14), (R * .93, -.14)], "wood", 24)
        b.lathe((x, y, h + .62 + roof), [(0, -.08), (.09, -.04), (.07, .10), (.20, .22), (.23, .36), (.16, .52), (.04, .62), (0, .95)], "gold", 12)
    def spot():
        while True:
            a = random.uniform(math.pi * 1.0, math.pi * 2.0)
            z = random.uniform(.6, h * .78)
            if abs(a - math.pi * 1.5) > .62 or not 1.0 < z < 6.2:  # 깃발과 창을 뚫고 나오지 않게
                break
        q = r * (1.0 if z > 2 else 1.06) - .02
        return x + math.cos(a) * q, y + math.sin(a) * q, z, a + math.pi / 2
    loose_stones(b, 26, spot)


def gatehouse(out):
    b = Build("gatehouse")
    R, X, H = 1.95, 4.35, 7.6
    for s in (-1, 1):
        round_tower(b, s * X, -.2, R, H, 3.9)
        b.slit(s * X, -.2 - R, 5.3, 1.1)
        b.slit(s * X + s * R * .72, -.2 - R * .70, 3.5, .9, s * math.radians(45))
        b.banner(s * X, -.2 - R - .02, 4.35, 1.5, 2.7, out=.04)
    # 가운데: 아치를 뺀 벽
    w, top, half, spring, depth = X - R * .8, 6.1, 2.0, 2.55, 1.5
    arch = [(half * math.cos(a), spring + half * math.sin(a)) for a in [math.pi * i / 20 for i in range(21)]]
    for side, y in ((1, -depth), (-1, depth)):
        ring = [(half, 0.0), *arch, (-half, 0.0)]
        for i in range(len(ring) - 1):
            (x0, z0), (x1, z1) = ring[i], ring[i + 1]
            a0, a1 = (w, z0) if i == 0 else None, None
            hi0, hi1 = (x0, top), (x1, top)
            if i == 0:
                pts = [(half, y, 0), (w, y, 0), (w, y, spring), (half, y, spring)]
                self_pts = [pts, [(half, y, spring), (w, y, spring), (w, y, top), (half, y, top)]]
            elif i == len(ring) - 2:
                self_pts = [[(-w, y, 0), (-half, y, 0), (-half, y, spring), (-w, y, spring)], [(-w, y, spring), (-half, y, spring), (-half, y, top), (-w, y, top)]]
            else:
                self_pts = [[(x1, y, z1), (x0, y, z0), (x0, y, top), (x1, y, top)]]
            for pts in self_pts:
                b.face(pts if side > 0 else pts[::-1], "stone")
    ring = [(half, 0.0), *arch, (-half, 0.0)]
    for (x0, z0), (x1, z1) in zip(ring, ring[1:]):  # 통로 안쪽
        b.face([(x0, -depth, z0), (x1, -depth, z1), (x1, depth, z1), (x0, depth, z0)], "stone")
    # 아치 둘레 돌
    for i in range(13):
        a = math.pi * (i + .5) / 13
        m = Matrix.Translation((math.cos(a) * (half + .2), -depth - .06, spring + math.sin(a) * (half + .2))) @ Matrix.Rotation(-(a - math.pi / 2), 4, "Y")
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=(.50, .46, .66 if i == 6 else .54 + .05 * (i % 2)), verts=bm.verts)
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.055, segments=2, affect="EDGES")
        du, dv = random.random(), random.random()
        bm.normal_update()
        for f in bm.faces:
            pts = [v.co.copy() for v in f.verts]; n = f.normal
            uv = [((p.x if abs(n.x) < .7 else p.y) / 3.2 + du, (p.z if abs(n.z) < .7 else p.y) / 3.2 + dv) for p in pts]
            b.face([m @ p for p in pts], "stone", uv)
        bm.free()
    for s in (-1, 1):
        for k in range(5):
            b.box((s * (half + .2), -depth - .06, .26 + k * .51), (.52 + .08 * (k % 2), .46, .48), "stone", 0, .055)
    # 문: 널빤지, 쇠띠, 못, 고리
    boards = 10
    for i in range(boards):
        x = -half + (i + .5) * 2 * half / boards
        h = spring + math.sqrt(max(.02, half * half - (abs(x) + .08) ** 2)) - .03
        b.box((x, -.62 + random.uniform(-.025, .025), h / 2), (2 * half / boards - .035, .2, h), "wood", 0, .03)
    b.box((0, -.70, spring * .5 + .95), (.13, .16, spring + 1.9), "iron", 0, .03)
    for z in (.55, 1.75, 2.95):
        for s in (-1, 1):
            reach = half - .12 if z < spring else math.sqrt(half * half - (z - spring) ** 2) - .12
            b.box((s * reach / 2, -.75, z), (reach - .1, .08, .26), "iron", 0, .025)
            b.box((s * (reach * .55), -.755, z), (.34, .09, .46), "iron", math.radians(0), .04)
            for k in range(5):
                b.lathe((s * (.25 + k * (reach - .45) / 4), -.80, z), [(0, -.05), (.05, -.03), (.065, 0), (.05, .03), (0, .05)], "gold", 8)
    for s in (-1, 1):
        for i in range(12):
            a0, a1 = math.tau * i / 12, math.tau * (i + 1) / 12
            a = (a0 + a1) / 2
            b.box((s * .42 + math.cos(a) * .17, -.84, 2.28 + math.sin(a) * .17), (.07, .07, .10), "gold", 0, .02)
    # 위: 처마돌, 흉벽
    b.box((0, -depth + .9, top + .12), (2 * w, 2 * depth + .5 - 1.0, .34), "stone", 0, .06)
    for i in range(9):
        b.box((-w + .55 + i * (2 * w - 1.1) / 8, -depth - .12, top - .18), (.28, .46, .40), "stone", 0, .05)
    b.face([(-w, -depth, top), (w, -depth, top), (w, depth, top), (-w, depth, top)], "stone")
    merlons(b, -w + .3, w - .3, -depth + .02, top + .25, 5)
    # 문 위의 큰 문장
    b.lathe((0, 0, 0), [(0, 0)] * 2, "gold", 3) if False else None
    for r, y, mat in ((.62, -.16, "gold"), (.52, -.22, "cloth")):
        n = 28
        for i in range(n):
            a0, a1 = math.tau * i / n, math.tau * (i + 1) / n
            c = (0, -depth + y, 5.33)
            p = lambda a, k, d=0: (c[0] + math.cos(a) * k, c[1] + d, c[2] + math.sin(a) * k)
            b.face([c, p(a0, r), p(a1, r)], mat)
            b.face([p(a0, r), p(a0, r * 1.02, .3), p(a1, r * 1.02, .3), p(a1, r)], mat)
    for i in range(16):
        a = math.tau * i / 16
        c, k = (0, -depth - .26, 5.33), .42 if i % 2 == 0 else .30
        p = lambda a, k: (c[0] + math.cos(a) * k, c[1], c[2] + math.sin(a) * k)
        b.face([c, p(a - .2, .2), p(a, k), p(a + .2, .2)], "gold")
    def spot():
        while True:
            x, z = random.uniform(-w, w), random.uniform(.4, top - .6)
            if math.hypot(x, max(0, z - spring)) > half + .85 and math.hypot(x, z - 5.33) > 1.1:
                return x, -depth - .01, z, 0
    loose_stones(b, 9, spot)
    b.done(out)


def rampart(out, name, seed, flag):
    random.seed(seed)
    b = Build(name)
    L, H, D = 8.0, 5.0, 1.2
    b.face([(-L / 2, -D, 0), (L / 2, -D, 0), (L / 2, -D + .12, H), (-L / 2, -D + .12, H)], "stone")
    b.face([(L / 2, D, 0), (-L / 2, D, 0), (-L / 2, D, H), (L / 2, D, H)], "stone")
    b.face([(-L / 2, -D, H), (L / 2, -D, H), (L / 2, D, H), (-L / 2, D, H)], "stone")
    b.box((0, -D + .0, .32), (L, .5, .66), "stone", 0, .08)  # 밑동
    b.box((0, -D - .02, H - .05), (L, .46, .30), "stone", 0, .06)
    for i in range(12):
        b.box((-L / 2 + (i + .5) * L / 12, -D - .05, H - .36), (.26, .42, .36), "stone", 0, .05)
    merlons(b, -L / 2, L / 2, -D + .06, H + .1, 6)
    for x in (-L / 2 + .6, L / 2 - .6) if not flag else (0,):
        b.slit(x * .55 if not flag else 2.6, -D + .07, 2.9, 1.0)
    if flag:
        b.slit(-2.6, -D + .07, 2.9, 1.0)
        b.banner(0, -D + .02, 4.25, 1.7, 2.9, out=.06)
    else:  # 버팀벽
        b.box((0, -D - .22, 1.7), (1.3, .9, 3.4), "stone", 0, .10)
        b.box((0, -D - .14, 3.55), (1.1, .7, .5), "stone", 0, .12)
    def spot():
        while True:
            x, z = random.uniform(-L / 2 + .5, L / 2 - .5), random.uniform(.9, H - .8)
            if abs(x) > 1.15:
                return x, -D + .05, z, 0
    loose_stones(b, 16, spot)
    b.done(out)


if __name__ == "__main__":
    out = sys.argv[sys.argv.index("--") + 1]
    gatehouse(out)
    rampart(out, "rampart_a", 11, True)
    rampart(out, "rampart_b", 23, False)
