"""시안이 그려진 시점(방향·높이·원근·위치)을 실루엣으로 찾는다. CPU 만 쓴다.
python tools/gen3d/pose.py <오린 폴더> <모양 폴더> <출력.json> <모양=시안:시점> ...
시점: q(3/4), f(앞), s(옆), b(뒤)
"""
import json
import os
import sys
os.environ.update(OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1", MKL_NUM_THREADS="1")  # 프로세스마다 메모리를 크게 잡지 않게 한다
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import cv2
import numpy as np
from numba import njit
from scipy.optimize import minimize

N = 200
RANGE = {"q": (range(-75, 80, 10), range(0, 41, 8)), "f": (range(-20, 21, 5), range(-4, 25, 6)),
         "s": ([*range(-115, -64, 8), *range(65, 116, 8)], range(-4, 25, 6)), "b": (range(155, 206, 5), range(-4, 25, 6))}


def axes(az, el, roll):
    a, e, r = np.radians((az, el, roll))
    way = np.array([np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)])
    right = np.array([np.cos(a), np.sin(a), 0.])
    up = np.cross(way, right)
    return way, right * np.cos(r) + up * np.sin(r), up * np.cos(r) - right * np.sin(r)


def project(p, cam):
    """cam = 방향, 높이, 기울기, 원근(1/거리), 배율, x, y. 그림 좌표는 긴 변을 1로 본다. 셋째 값은 카메라 쪽으로 가까운 정도"""
    way, right, up = axes(*cam[:3])
    d = p @ way
    k = cam[4] / (1 - d * cam[3])
    return p @ right * k + cam[5], -(p @ up) * k + cam[6], d


@njit(cache=True)
def splat(x, y, n):
    m = np.zeros((n, n), np.uint8)
    for i in range(len(x)):
        a, b = int(x[i] * n), int(y[i] * n)
        if 0 <= a < n and 0 <= b < n:
            m[b, a] = 1
    return m


def target(path):
    a = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)[..., 3]
    n = max(a.shape)
    pad = np.zeros((n, n), np.uint8)
    pad[:a.shape[0], :a.shape[1]] = a
    m = cv2.resize(pad, (int(N * .84),) * 2, interpolation=cv2.INTER_AREA) > 127
    out = np.zeros((N, N), np.uint8)
    o = int(N * .08)
    out[o:o + len(m), o:o + len(m)] = m
    return out, o / N, len(m) / N


K3 = np.ones((3, 3), np.uint8)


def sil(p, cam):
    x, y, _ = project(p, cam)
    return cv2.morphologyEx(splat(x, y, N), cv2.MORPH_CLOSE, K3)


def fit(job):
    shape, image, view, cut, folder = job
    cv2.setNumThreads(1)
    v = np.load(Path(folder) / f"{shape}.npz")["v"].astype(np.float64)
    v = v[np.random.default_rng(0).choice(len(v), min(len(v), 160000), False)]
    few = v[:45000]
    goal, off, size = target(Path(cut) / f"{image}.png")
    ys, xs = np.where(goal)
    box = np.array([xs.min(), xs.max() + 1, ys.min(), ys.max() + 1]) / N
    dist_out = cv2.distanceTransform(1 - goal, cv2.DIST_L2, 5) / N
    dist_in = cv2.distanceTransform(goal, cv2.DIST_L2, 5) / N

    def seat(cam):
        """배율과 위치를 바깥 상자에 맞춘다"""
        cam = np.array([*cam[:4], 1, 0, 0], float)
        x, y, _ = project(few, cam)
        s = max(box[1] - box[0], box[3] - box[2]) / max(np.ptp(x), np.ptp(y))
        cam[4] = s
        cam[5] = (box[0] + box[1]) / 2 - s * (x.min() + x.max()) / 2
        cam[6] = (box[2] + box[3]) / 2 - s * (y.min() + y.max()) / 2
        return cam

    def loss(cam, p):
        if not 0 <= cam[3] < .75 or cam[4] <= 0:
            return 9.
        m = sil(p, cam)
        both, any_ = (m & goal).sum(), (m | goal).sum()
        # 크게 벗어난 곳일수록 더 나쁘게 본다
        far = (dist_out[(m == 1) & (goal == 0)].sum() + dist_in[(m == 0) & (goal == 1)].sum()) / goal.sum()
        return 1 - both / any_ + 6 * far

    starts = []
    for az in RANGE[view][0]:
        for el in RANGE[view][1]:
            for persp in (.08, .3):
                c = seat([az, el, 0, persp])
                starts.append((loss(c, few), tuple(c)))
    starts.sort()
    best = None
    span = np.array([6, 5, 2, .08, .03, .015, .015])
    for _, c in starts[:5]:
        r = minimize(loss, c, (few,), "Nelder-Mead", options={"initial_simplex": np.array([c] + [np.array(c) + span * (np.arange(7) == i) for i in range(7)]), "maxiter": 260})
        if best is None or r.fun < best.fun:
            best = r
    c = best.x
    r = minimize(loss, c, (v,), "Nelder-Mead", options={"initial_simplex": np.array([c] + [c + span * .3 * (np.arange(7) == i) for i in range(7)]), "maxiter": 220})
    m = sil(v, r.x)
    iou = (m & goal).sum() / (m | goal).sum()
    cam = r.x.copy()  # 여백을 뺀 시안 좌표(긴 변 = 1)로 되돌린다
    cam[4] /= size
    cam[5:7] = (cam[5:7] - off) / size
    return shape, image, view, [round(float(q), 5) for q in cam], round(float(iou), 4)


if __name__ == "__main__":
    cut, folder, out = sys.argv[1:4]
    jobs = []
    for a in sys.argv[4:]:
        shape, rest = a.split("=")
        for r in rest.split(","):
            image, view = r.split(":")
            jobs.append((shape, image, view, cut, folder))
    old = json.loads(Path(out).read_text("utf8")) if Path(out).exists() else {}
    with ProcessPoolExecutor(5) as pool:
        for shape, image, view, cam, iou in pool.map(fit, jobs):
            old.setdefault(shape, {})[image] = {"view": view, "cam": cam, "iou": iou}
            print(f"{shape} <- {image}: 겹침 {iou:.3f}, 방향 {cam[0]:.0f}, 높이 {cam[1]:.0f}, 기울기 {cam[2]:.1f}, 원근 {cam[3]:.2f}", flush=True)
    Path(out).write_text(json.dumps(old, ensure_ascii=False, indent=1), "utf8")
