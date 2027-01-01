"""줄인 모델에 뼈대를 심어 glb로 만든다. 뼈의 기본 방향을 모두 축에 맞춰 두어 게임이 식으로 자세를 잡기 쉽다.
python tools/gen3d/rig.py <bake 폴더> <models 폴더> <이름> ...      관절 위치는 skeletons.py에 있다.
"""
import json
import shutil
import struct
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix, diags
from scipy.sparse.csgraph import connected_components
from skeletons import RIGID, SKELETONS, SPLIT, kind, radius


def segment_distance(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1)


def reach(v, bone):
    """뼈까지의 거리를 굵기로 나눈 값"""
    parts = [(bone[2], bone[3]), *(bone[5] if len(bone) > 5 else [])]
    return np.min([segment_distance(v, np.array(a, float), np.array(b, float)) for a, b in parts], 0) / radius(bone)


def weights(v, f, bones, split=None):
    """가장 가까운 뼈로 나눈 뒤, 몸에서 떨어진 조각은 이웃에게 돌려주고, 관절 둘레만 부드럽게 섞는다.
    칼이 다리 옆을 지나도 이어져 있지 않으면 다리를 따라가지 않는다."""
    if split:
        lab = split(v)
        return np.tile(np.arange(4), (len(v), 1)) * 0 + lab[:, None] * np.array([1, 0, 0, 0]), np.tile([1., 0, 0, 0], (len(v), 1)), lab
    d = np.stack([reach(v, b) for b in bones], 1)
    lab = d.argmin(1)
    e = np.unique(np.sort(np.r_[f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]], 1), axis=0)
    n = len(v)
    adj = coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    for _ in range(6):
        same = lab[e[:, 0]] == lab[e[:, 1]]
        g = coo_matrix((np.ones(same.sum()), (e[same, 0], e[same, 1])), (n, n))
        _, comp = connected_components(g, directed=False)
        size = np.bincount(comp)
        keep = np.zeros(len(size), bool)
        for k in range(len(bones)):
            own = np.flatnonzero(lab == k)
            if len(own):
                c = comp[own]
                best = np.bincount(c, np.exp(-d[own, k] * 2)).argmax()
                keep[best] = True
                keep[np.unique(c)[size[np.unique(c)] > .25 * size[best]]] |= kind(bones[k][0]) in ("cape", "robe", "flame", "body", "sack", "weapon")
        stray = ~keep[comp]
        if not stray.any():
            break
        one = np.eye(len(bones))[lab]
        one[stray] = 0
        for _ in range(60):
            s = adj @ one
            have = s.sum(1) > 0
            todo = stray & have & (one.sum(1) == 0)
            if not todo.any():
                break
            one[todo] = np.eye(len(bones))[s[todo].argmax(1)]
        lab = np.where(one.sum(1) > 0, one.argmax(1), lab)
    w = np.eye(len(bones))[lab]
    hard = np.isin(lab, [i for i, b in enumerate(bones) if kind(b[0]) in RIGID])
    step = diags(1 / np.maximum(np.asarray(adj.sum(1)).ravel(), 1)) @ adj
    for _ in range(10):
        nw = .5 * w + .5 * (step @ w)
        nw[hard] = w[hard]
        w = nw
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    top = np.argsort(-w, 1)[:, :4]
    tw = np.take_along_axis(w, top, 1)
    tw[tw < .03] = 0
    if top.shape[1] < 4:  # 뼈가 넷보다 적어도 glb 는 네 칸을 채워야 한다
        gap = ((0, 0), (0, 4 - top.shape[1]))
        top, tw = np.pad(top, gap), np.pad(tw, gap)
    return top, tw / tw.sum(1, keepdims=True), lab


def loosen(v, f, lab, bones):
    """무기가 몸에 닿아 붙어 버린 곳을 뗀다. 손 말고 다른 살과 이어진 삼각형을 지운다"""
    names = [b[0] for b in bones]
    bad = np.zeros(len(f), bool)
    for i, b in enumerate(bones):
        if kind(b[0]) not in ("weapon", "shield"):
            continue
        hand = names.index(b[1])
        mine = lab[f] == i
        ok = mine | (lab[f] == hand)
        # 팔뚝에 잘못 붙은 살까지 봐주지 않도록 손에서 먼 곳은 팔뚝도 뗀다
        far = np.linalg.norm(v[f].mean(1) - np.array(b[2]), axis=1) > .16
        bad |= mine.any(1) & (~ok.all(1) | (far & ~mine.all(1)))
    return ~bad


def to_gltf(p):
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)


def pack(path, doc, blob):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as o:
        o.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        o.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def write_static(path, v, n, uv, f):
    """뼈 없는 모델"""
    key = np.c_[f.ravel(), (uv * 65535).round().astype(np.int64)]
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vi = f.ravel()[first]
    parts = [to_gltf(v[vi]).astype(np.float32), to_gltf(n[vi]).astype(np.float32), np.c_[uv[first][:, 0], 1 - uv[first][:, 1]].astype(np.float32), inv.reshape(-1).astype(np.uint32)]
    blob, views = b"", []
    for i, a in enumerate(parts):
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": 34963 if i == 3 else 34962})
        blob += raw + b"\0" * (-len(raw) % 4)
    acc = [{"bufferView": i, "componentType": c, "type": t, "count": len(parts[i])} for i, (c, t) in enumerate([(5126, "VEC3"), (5126, "VEC3"), (5126, "VEC2"), (5125, "SCALAR")])]
    acc[0].update(min=parts[0].min(0).tolist(), max=parts[0].max(0).tolist())
    pack(path, {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": Path(path).stem, "mesh": 0}],
                "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
                "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}, blob)


def write_glb(path, v, n, uv, f, joints, weight, bones):
    """꼭짓점을 (자리, UV)가 같은 것끼리 묶어 적는다"""
    key = np.c_[f.ravel(), (uv * 65535).round().astype(np.int64)]
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vi = f.ravel()[first]
    idx = inv.reshape(-1).astype(np.uint32)
    heads = to_gltf(np.array([b[2] for b in bones], np.float32))
    names = [b[0] for b in bones]
    parent = [names.index(b[1]) if b[1] else -1 for b in bones]
    bind = np.tile(np.eye(4, dtype=np.float32), (len(bones), 1, 1))
    bind[:, 3, :3] = -heads  # 열 우선
    parts = [to_gltf(v[vi]).astype(np.float32), to_gltf(n[vi]).astype(np.float32), np.c_[uv[first][:, 0], 1 - uv[first][:, 1]].astype(np.float32),
             joints[vi].astype(np.uint8), weight[vi].astype(np.float32), idx, bind]
    blob, views = b"", []
    for i, a in enumerate(parts):
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), **({"target": 34963 if i == 5 else 34962} if i < 6 else {})})
        blob += raw + b"\0" * (-len(raw) % 4)
    acc = [(5126, "VEC3"), (5126, "VEC3"), (5126, "VEC2"), (5121, "VEC4"), (5126, "VEC4"), (5125, "SCALAR"), (5126, "MAT4")]
    accessors = [{"bufferView": i, "componentType": c, "type": t, "count": len(parts[i])} for i, (c, t) in enumerate(acc)]
    accessors[0].update(min=parts[0].min(0).tolist(), max=parts[0].max(0).tolist())
    nodes = [{"name": "mesh", "mesh": 0, "skin": 0}]  # 뼈와 이름이 겹치면 고도가 뼈 이름을 바꾼다
    for i, name in enumerate(names):
        at = heads[i] - (heads[parent[i]] if parent[i] >= 0 else 0)
        node = {"name": name, "translation": [float(q) for q in at]}
        kids = [k + 1 for k, p in enumerate(parent) if p == i]
        if kids:
            node["children"] = kids
        nodes.append(node)
    nodes.append({"name": Path(path).stem, "children": [0] + [i + 1 for i, p in enumerate(parent) if p < 0]})
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes,
           "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "JOINTS_0": 3, "WEIGHTS_0": 4}, "indices": 5}]}],
           "skins": [{"inverseBindMatrices": 6, "joints": list(range(1, len(bones) + 1)), "skeleton": 1}],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    pack(path, doc, blob)


def preview(path, v, lab, bones):
    """앞과 옆에서 본 뼈 나누기 그림"""
    import cv2
    rng = np.random.default_rng(3)
    col = rng.integers(70, 255, (len(bones), 3))
    tiles = []
    for right, way in ((np.array([1, 0, 0.]), np.array([0, -1, 0.])), (np.array([0, 1, 0.]), np.array([1, 0, 0.])), (np.array([-1, 0, 0.]), np.array([0, 1, 0.]))):
        img = np.full((700, 700, 3), 30, np.uint8)
        x, y = ((v @ right + .65) / 1.3 * 700).astype(int), (670 - v[:, 2] / 1.3 * 700).astype(int)
        for i in np.argsort(v @ way):
            cv2.circle(img, (int(x[i]), int(y[i])), 4, col[lab[i]].tolist(), -1)
        for b in bones:
            a, c = np.array(b[2]), np.array(b[3])
            q = [(int((p @ right + .65) / 1.3 * 700), int(670 - p[2] / 1.3 * 700)) for p in (a, c)]
            cv2.line(img, q[0], q[1], (255, 255, 255), 2)
            cv2.circle(img, q[0], 5, (0, 0, 255), -1)
            cv2.putText(img, b[0], (q[0][0] + 5, q[0][1]), 0, .42, (255, 255, 255), 1)
        tiles.append(img)
    cv2.imwrite(str(path), np.hstack(tiles))


if __name__ == "__main__":
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(exist_ok=True)
    for name in sys.argv[3:]:
        z = np.load(src / f"{name}_low.npz")
        v, n, uv, f = z["v"], z["n"], z["uv"], z["f"]
        bones = SKELETONS[name]
        j, w, lab = weights(v, f, bones, SPLIT.get(name))
        keep = loosen(v, f, lab, bones)
        f, uv = f[keep], uv.reshape(-1, 3, 2)[keep].reshape(-1, 2)
        # 무기의 방향과 총구 자리를 게임이 알 수 있게 끝점을 빈 뼈로 남긴다
        bones = bones + [(b[0] + "_tip", b[0], b[3], b[3]) for b in bones if b[0] in ("weapon", "shield")]
        write_glb(out / f"{name}.glb", v, n, uv, f, j, w, bones)
        Image.open(src / f"{name}.png").convert("RGB").save(out / f"{name}.png", optimize=True)
        preview(src / f"{name}_rig.jpg", v, lab, bones)
        print(f"{name}: 뼈 {len(bones)}, 꼭짓점 {len(v):,}, 삼각형 {len(f):,}", flush=True)
