"""시안을 모델에 투영해 정점마다 색을 입힌다. CPU 만 쓴다.
python tools/gen3d/paint.py <오린 폴더> <모양 폴더> <pose.json> <이름> ...
출력: <모양 폴더>/paint/<이름>.npz (rgb: 정점 색 sRGB 0~1, seen: 시안에서 직접 받은 정도)
views.py 로 그린 여섯 방향 그림이 있으면(views/<이름>.npz) 시안에 없는 면은 그 그림에서 받는다.
"""
import json
import os
import sys
import time
from pathlib import Path
import cv2
import numpy as np
from numba import njit, prange
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pose import axes, project

W = 760


@njit(cache=True)
def zbuffer(x, y, d, f, w):
    """가까울수록 큰 d 를 남긴다"""
    z = np.full((w, w), -1e9, np.float32)
    for t in range(len(f)):
        a, b, c = f[t]
        ax, ay, bx, by, cx, cy = x[a] * w, y[a] * w, x[b] * w, y[b] * w, x[c] * w, y[c] * w
        x0, x1 = int(np.floor(min(ax, bx, cx))), int(np.ceil(max(ax, bx, cx)))
        y0, y1 = int(np.floor(min(ay, by, cy))), int(np.ceil(max(ay, by, cy)))
        area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if abs(area) < 1e-9:
            continue
        for j in range(max(y0, 0), min(y1 + 1, w)):
            for i in range(max(x0, 0), min(x1 + 1, w)):
                u = ((bx - i) * (cy - j) - (by - j) * (cx - i)) / area
                v = ((cx - i) * (ay - j) - (cy - j) * (ax - i)) / area
                s = 1 - u - v
                if u >= -.02 and v >= -.02 and s >= -.02:
                    q = u * d[a] + v * d[b] + s * d[c]
                    if q > z[j, i]:
                        z[j, i] = q
    return z


@njit(cache=True)
def vertex_normals(v, f):
    n = np.zeros_like(v)
    for t in range(len(f)):
        a, b, c = f[t]
        k = np.cross(v[b] - v[a], v[c] - v[a])
        n[a] += k
        n[b] += k
        n[c] += k
    for i in range(len(n)):
        s = np.sqrt((n[i] ** 2).sum())
        if s > 0:
            n[i] /= s
    return n


def bleed(rgb, a):
    """개체 바깥으로 가장자리 색을 번지게 해 배경 회색이 묻지 않게 한다"""
    core = cv2.erode(a, np.ones((5, 5), np.uint8)) > 250
    _, lab = cv2.distanceTransformWithLabels((~core).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ids = np.zeros(lab.max() + 1, np.int64)
    ids[lab[core]] = np.flatnonzero(core)
    return rgb.reshape(-1, 3)[ids[lab]].reshape(rgb.shape)


def contour_warp(sil, goal, w):
    """모델 실루엣을 시안 실루엣에 맞추는 부드러운 이동량. 가장자리의 어긋남을 안쪽으로 퍼뜨린다"""
    def rim(m):
        c, _ = cv2.findContours(m, cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE)
        pts, nor = [], []
        for q in c:
            q = q[:, 0].astype(np.float32)
            if len(q) < 40:
                continue
            t = np.roll(q, -6, 0) - np.roll(q, 6, 0)
            t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-6
            pts.append(q)
            nor.append(np.stack([t[:, 1], -t[:, 0]], 1))
        return np.concatenate(pts), np.concatenate(nor)
    p, pn = rim(sil)
    q, qn = rim(goal)
    tree = cKDTree(np.c_[q, qn * w * .05])
    dist, i = tree.query(np.c_[p, pn * w * .05])
    move = q[i] - p
    ok = (dist < w * .07) & ((pn * qn[i]).sum(1) > .4)
    small = 8
    n = w // small + 1
    acc, wei = np.zeros((n, n, 2), np.float32), np.zeros((n, n), np.float32)
    ij = (p[ok] / small).astype(int)
    np.add.at(acc, (ij[:, 1], ij[:, 0]), move[ok])
    np.add.at(wei, (ij[:, 1], ij[:, 0]), 1)
    out, tot = np.zeros_like(acc), np.zeros_like(wei)
    for s in (1.2, 2.5, 5, 10, 20):  # 가까운 가장자리일수록 강하게 따른다
        g = cv2.GaussianBlur(wei, (0, 0), s)
        a = cv2.GaussianBlur(acc, (0, 0), s)
        k = np.clip(g * 1.2, 0, 1) * (1 - np.clip(tot, 0, 1))
        out += a / (g[..., None] + 1e-5) * k[..., None]
        tot += k
    out /= tot[..., None] + 1e-3
    return cv2.GaussianBlur(cv2.resize(out, (w, w), interpolation=cv2.INTER_CUBIC), (0, 0), 6), float(np.abs(move[ok]).mean())


def sample(img, x, y):
    return cv2.remap(img, x.astype(np.float32).reshape(1, -1), y.astype(np.float32).reshape(1, -1), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)[0] \
        if len(x) < 32000 else np.concatenate([sample(img, x[i:i + 31000], y[i:i + 31000]) for i in range(0, len(x), 31000)])


def look_from(v, n, f, path, cam):
    """한 시점의 시안에서 정점 색과 믿을 만한 정도를 얻는다"""
    im = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    side = max(im.shape[:2])
    rgb = bleed(im[..., 2::-1].copy(), im[..., 3])
    pad = np.zeros((side, side, 3), np.uint8)
    pad[:im.shape[0], :im.shape[1]] = rgb
    alpha = np.zeros((side, side), np.uint8)
    alpha[:im.shape[0], :im.shape[1]] = im[..., 3]
    m = .06  # 그림 둘레 여백
    px, py, d = project(v.astype(np.float64), cam)
    px, py = (px + m) / (1 + 2 * m), (py + m) / (1 + 2 * m)
    z = zbuffer(px, py, d, f, W)
    sil = cv2.morphologyEx((z > -1e8).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3)))
    goal = np.zeros((W, W), np.uint8)
    k = int(round(W / (1 + 2 * m)))
    o = (W - k) // 2
    goal[o:o + k, o:o + k] = cv2.resize(alpha, (k, k), interpolation=cv2.INTER_AREA) > 127
    flow, gap = contour_warp(sil, goal, W)
    # 깊이가 갑자기 바뀌는 곳 근처는 뒤쪽 물체에 앞 물체 색이 묻기 쉽다
    zz = np.where(z > -1e8, z, z[z > -1e8].min() - .3).astype(np.float32)
    near = cv2.dilate(zz, np.ones((9, 9))) - zz
    ix, iy = (px * W).clip(0, W - 1), (py * W).clip(0, W - 1)
    front = sample(cv2.dilate(zz, np.ones((3, 3))), ix, iy)
    lip = sample(near, ix, iy)
    seen = np.clip(1 - (front - d - .012) / .012, 0, 1) * np.clip(1 - (lip - .05) / .06, .06, 1)
    cam_at = axes(*cam[:3])[0] / max(cam[3], 1e-3)
    to = cam_at - v
    to /= np.linalg.norm(to, axis=1, keepdims=True)
    face = (n * to).sum(1)
    mv = sample(flow, ix, iy)
    u, w = (ix + mv[:, 0]) / W * (1 + 2 * m) - m, (iy + mv[:, 1]) / W * (1 + 2 * m) - m
    col = sample(pad, u * side, w * side).astype(np.float32) / 255
    inside = ((u >= 0) & (w >= 0) & (u < 1) & (w < 1)) * sample(alpha, u * side, w * side) / 255.
    return col, seen * np.clip((face - .08) / .5, 0, 1) ** 1.5 * (.25 + .75 * inside), gap


def fill(v, n, col, seen):
    """시안에 안 보이는 곳: 좌우 대칭인 곳에서 먼저 가져오고, 나머지는 높이와 방향이 비슷한 곳의 무늬를 잇는다"""
    good = seen > .25
    src = np.flatnonzero(good)
    rng = np.random.default_rng(1)
    if len(src) > 700000:
        src = np.sort(rng.choice(src, 700000, False))
    out, wt = col * seen[:, None], seen.copy()
    # 대칭
    flip = np.array([-1, 1, 1], np.float32)
    dst = np.flatnonzero(seen < .6)
    tree = cKDTree(np.c_[v[src], n[src] * .06])
    dist, i = tree.query(np.c_[v[dst] * flip, n[dst] * flip * .06], workers=6, distance_upper_bound=.09)
    ok = np.isfinite(dist)
    a = np.clip(1.3 - dist[ok] / .06, 0, 1) * (1 - np.clip(seen[dst[ok]] / .6, 0, 1))
    out[dst[ok]] += col[src[i[ok]]] * a[:, None]
    wt[dst[ok]] += a
    # 나머지
    left = np.flatnonzero(wt < .5)
    if len(left):
        def key(k):
            return np.c_[np.abs(v[k, 0]) * 1.0, v[k, 1] * .45, v[k, 2] * 1.6, np.abs(n[k, 0]) * .10, n[k, 2] * .16]
        have = np.flatnonzero(wt > .6)
        if len(have) > 700000:
            have = np.sort(rng.choice(have, 700000, False))
        base = out[have] / wt[have, None]
        _, i = cKDTree(key(have)).query(key(left), workers=6)
        b = (.5 - wt[left]) * 2
        out[left] += base[i] * b[:, None]
        wt[left] += b
    return out / np.maximum(wt, 1e-6)[:, None]


def six_colors(v, n, f, rgb, col, seen):
    """여섯 방향 그림에서 정점 색을 받는다. 시안 색과 겹치는 곳에서 색조를 맞춘다"""
    from views import FRAMES, SPAN, unit
    mid, k = unit(v)
    p = (v - mid) * k
    w = rgb.shape[1]
    out, tot = np.zeros((len(v), 3), np.float32), np.zeros(len(v), np.float32)
    pick = seen > .6
    for i, (way, right, up) in enumerate(np.array(FRAMES, np.float32)):
        x, y, d = p @ right / SPAN / 2 + .5, -(p @ up) / SPAN / 2 + .5, p @ way
        z = zbuffer(x.astype(np.float64), y.astype(np.float64), d.astype(np.float64), f, w)
        zz = np.where(z > -1e8, z, -1).astype(np.float32)
        near = cv2.dilate(zz, np.ones((5, 5))) - zz
        ix, iy = (x * w - .5).clip(0, w - 1), (y * w - .5).clip(0, w - 1)
        see = np.clip(1 - (sample(cv2.dilate(zz, np.ones((3, 3))), ix, iy) - d - .007) / .008, 0, 1)
        see *= np.clip(1 - (sample(near, ix, iy) - .03) / .05, .08, 1)
        solid = cv2.erode((z > -1e8).astype(np.uint8) * 255, np.ones((3, 3), np.uint8))
        pic = bleed(rgb[i], solid)
        c = sample(pic, ix, iy).astype(np.float32) / 255
        g = see * np.clip((n @ way - .05) / .6, 0, 1) ** 2.5 * (.55 if i > 3 else 1)
        both = pick & (g > .3)
        if both.sum() > 3000:  # 밝기와 색조를 시안에 맞춘다
            m0, s0 = c[both].mean(0), c[both].std(0) + .02
            m1, s1 = col[both].mean(0), col[both].std(0) + .02
            c = np.clip((c - m0) * np.clip(s1 / s0, .75, 1.35) + m1, 0, 1)
        out += c * g[:, None] ** 2
        tot += g ** 2
    return out / np.maximum(tot, 1e-9)[:, None], np.sqrt(tot)


def cape_red(v, n, c):
    """생성기가 검사의 망토 뒷면을 회색 안감으로 그렸다. 시안의 빨강으로 되돌린다"""
    light = c.max(1)
    gray = np.clip((.32 - (light - c.min(1)) / np.maximum(light, .05)) / .12, 0, 1) * np.clip((c[:, 0] - c[:, 2] + .30) / .1, 0, 1)
    back = np.clip((v[:, 1] - .09) / .03, 0, 1) * np.clip((n[:, 1] + .3) / .3, 0, 1) * np.clip((.70 - v[:, 2]) / .02, 0, 1) * np.clip((v[:, 2] - .11) / .02, 0, 1)
    k = (gray * back * np.clip((light - .06) / .05, 0, 1))[:, None]
    red = np.clip(light * 1.28, 0, 1)[:, None] * np.array([.93, .17, .13])
    return c * (1 - k) + red * k


FIX = {"swordsman": cape_red}


def paint(name, cut, shapes, poses):
    t = time.time()
    z = np.load(shapes / f"{name}.npz")
    v, f = z["v"], z["f"]
    n = vertex_normals(v, f)
    col, tot, gaps = np.zeros((len(v), 3), np.float32), np.zeros(len(v), np.float32), []
    best = max(p["iou"] for p in poses[name].values())
    for image, p in poses[name].items():
        if p["iou"] < min(best, .845):  # 자세가 다른 시안을 억지로 붙이면 얼룩이 된다
            continue
        c, w, gap = look_from(v, n, f, cut / f"{image}.png", p["cam"])
        gaps.append(f"{image} {gap:.1f}px")
        w = (w ** 3 * (1.6 if p["view"] == "q" else 1)).astype(np.float32)  # 가장 잘 보이는 시안이 이기게 한다
        col += c * w[:, None]
        tot += w
    seen = np.clip(tot ** (1 / 3), 0, 1)
    col /= np.maximum(tot, 1e-9)[:, None]
    drawn = shapes / "views" / f"{name}.npz"
    if drawn.exists():
        c, w = six_colors(v, n, f, np.load(drawn)["rgb"], col, seen)
        if name in FIX:
            from grid import unit as stand
            c = FIX[name](stand(v), n, c)
        a = np.clip((seen - .15) / .3, 0, 1)
        a = (a * a * (3 - 2 * a))[:, None]
        rgb = fill(v, n, col * a + c * (1 - a), np.maximum(a[:, 0], np.clip(w * 3, 0, 1)))
    else:
        rgb = fill(v, n, col, seen)
    (shapes / "paint").mkdir(exist_ok=True)
    np.savez(shapes / "paint" / f"{name}.npz", rgb=rgb.astype(np.float32), seen=seen.astype(np.float32))
    print(f"{name}: 직접 보인 곳 {100 * (seen > .25).mean():.0f}%, 가장자리 보정 {', '.join(gaps)}, {time.time() - t:.0f}초", flush=True)


if __name__ == "__main__":
    cut, shapes = Path(sys.argv[1]), Path(sys.argv[2])
    poses = json.loads(Path(sys.argv[3]).read_text("utf8"))
    for name in sys.argv[4:]:
        paint(name, cut, shapes, poses)
