"""고해상도 모양과 정점 색을 게임용으로 줄인다: 삼각형을 줄이고, UV를 펴고, 색과 틈 그늘을 굽는다.
blender -b --factory-startup -P tools/gen3d/bake.py -- <모양 폴더> <출력 폴더> <이름>[:삼각형 수[:텍스처]] ...
출력: <이름>_low.npz (v, n, uv, f: 모서리마다 따로), <이름>.png
"""
import math
import os
import sys
import time
import bpy
import numpy as np


def mesh_of(name, v, f):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", v.astype(np.float32).ravel())
    me.loops.add(len(f) * 3)
    me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
    me.polygons.add(len(f))
    me.polygons.foreach_set("loop_start", np.arange(0, len(f) * 3, 3, dtype=np.int32))
    me.update()
    me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def only(*obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]


def unit(v):
    """grid.py와 같은 좌표: 키 1, 발바닥 가운데가 원점"""
    h = np.ptp(v[:, 2])
    foot = v[v[:, 2] < v[:, 2].min() + h * .06]
    mid = np.array([(foot[:, 0].min() + foot[:, 0].max()) / 2, (foot[:, 1].min() + foot[:, 1].max()) / 2, v[:, 2].min()])
    return ((v - mid) / h).astype(np.float32)


def one(src, out, name, tris, size):
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    z, c = np.load(f"{src}/{name}.npz"), np.load(f"{src}/paint/{name}.npz")
    v, f = unit(z["v"]), z["f"]
    high = mesh_of("high", v, f)
    a = high.data.attributes.new("paint", "FLOAT_COLOR", "POINT")
    lin = np.clip(c["rgb"], 0, 1)
    lin = np.where(lin <= .04045, lin / 12.92, ((lin + .055) / 1.055) ** 2.4)
    a.data.foreach_set("color", np.c_[lin, np.ones(len(v))].astype(np.float32).ravel())
    m = bpy.data.materials.new("paint"); m.use_nodes = True
    nt = m.node_tree
    at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "paint"
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(at.outputs["Color"], em.inputs[0])
    nt.links.new(em.outputs[0], nt.nodes["Material Output"].inputs[0])
    high.data.materials.append(m)

    low = mesh_of(name, v, f)
    only(low)
    d = low.modifiers.new("d", "DECIMATE")
    d.ratio = tris / len(f)
    d.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="d")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.dissolve_degenerate(threshold=1e-5)
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.0, area_weight=.2)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=3 / size, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    low.data.polygons.foreach_set("use_smooth", np.ones(len(low.data.polygons), bool))

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    b = sc.render.bake
    b.use_selected_to_active = True
    b.cage_extrusion = float(np.ptp(v, 0).max()) * .012
    b.max_ray_distance = b.cage_extrusion * 2.5
    b.margin = 8
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    low.data.materials.clear(); low.data.materials.append(mat)
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    mat.node_tree.nodes.active = node
    only(high, low)
    color = bpy.data.images.new("color", size, size, alpha=False)
    node.image = color
    sc.cycles.samples = 4
    bpy.ops.object.bake(type="EMIT")
    b.use_selected_to_active = False
    only(low)
    high.hide_render = True
    sc.cycles.samples = 24
    sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = .12
    ao = bpy.data.images.new("ao", size, size, alpha=False, is_data=True)
    node.image = ao
    bpy.ops.object.bake(type="AO")
    p, q = np.empty(size * size * 4, np.float32), np.empty(size * size * 4, np.float32)
    color.pixels.foreach_get(p); ao.pixels.foreach_get(q)
    p, q = p.reshape(-1, 4), q.reshape(-1, 4)
    dark = np.clip(.55 + .5 * q[:, :1], 0, 1)
    p[:, :3] *= dark ** np.array([.85, 1.0, .8])  # 틈의 그늘은 살짝 보라로
    color.pixels.foreach_set(p.ravel())
    color.filepath_raw = os.path.abspath(f"{out}/{name}.png")
    color.file_format = "PNG"
    color.save()

    me = low.data
    n = len(me.loops)
    vi = np.empty(n, np.int32); me.loops.foreach_get("vertex_index", vi)
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co)
    nor = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("normal", nor)
    uv = np.empty(n * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv)
    np.savez(f"{out}/{name}_low.npz", v=co.reshape(-1, 3), n=nor.reshape(-1, 3), uv=uv.reshape(-1, 2), f=vi.reshape(-1, 3))
    print(f"완료 {name}: 삼각형 {len(me.polygons):,}, {time.time() - t0:.0f}초", flush=True)


args = sys.argv[sys.argv.index("--") + 1:]
os.makedirs(args[1], exist_ok=True)
for a in args[2:]:
    part = a.split(":") + ["", ""]
    one(args[0], args[1], part[0], int(part[1] or 9000), int(part[2] or 1024))
