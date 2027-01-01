"""모양에서 떨어진 부스러기와 발밑 원판(시안에 남은 그림자가 변한 것)을 잘라 낸다.
python tools/gen3d/trim.py <모양 폴더> <이름> ...
"""
import shutil
import sys
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components


def keep(v, f, good):
    f = f[good[f].all(1)]
    used = np.zeros(len(v), bool)
    used[f] = True
    new = np.cumsum(used) - 1
    return v[used], new[f].astype(np.int32)


def pieces(v, f, least):
    n, lab = connected_components(coo_matrix((np.ones(len(f) * 2, bool), (np.r_[f[:, 0], f[:, 1]], np.r_[f[:, 1], f[:, 2]])), (len(v),) * 2), directed=False)
    size = np.bincount(lab)
    return keep(v, f, (size > least * len(v))[lab]), int((size <= least * len(v)).sum())


def disc_top(v, f):
    """바닥에서 올라가며 수평 단면의 너비를 재서, 원판처럼 넓다가 갑자기 좁아지는 높이를 찾는다"""
    lo, high = v[:, 2].min(), np.ptp(v[:, 2])
    step = .004
    area = []
    for k in range(14):
        z = lo + (k + .5) * step * high
        s = v[np.abs(v[:, 2] - z) < step * high * .5]
        area.append(len(np.unique((s[:, :2] / (high * .006)).astype(int), axis=0)) if len(s) else 0)
    a = np.array(area, float)
    best, most = None, 1.5
    for k in range(1, 9):  # 두 칸 사이에 급히 줄면 원판이고, 발은 서서히 줄어든다
        drop = a[:k].max() / max(np.median(a[k + 1:k + 4]), 1)
        near = a[k - 1] / max(a[k + 1], 1)
        if near > 1.35 and drop > most:
            best, most = k + 1, drop
    return lo + best * step * high if best else None


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    for name in sys.argv[2:]:
        raw = folder / "raw" / f"{name}.npz"  # 원본은 남겨 둔다
        raw.parent.mkdir(exist_ok=True)
        if not raw.exists():
            shutil.move(folder / f"{name}.npz", raw)
        z = np.load(raw)
        v, f = z["v"], z["f"]
        z.close()
        (v, f), n1 = pieces(v, f, .002)
        top = None if name in ("gun", "missile", "cryo", "mortar") else disc_top(v, f)
        note = ""
        if top is not None:
            cut = 100 * (top - v[:, 2].min()) / np.ptp(v[:, 2])
            v, f = keep(v, f, v[:, 2] > top)
            (v, f), _ = pieces(v, f, .002)
            note = f", 바닥 원판 {cut:.1f}% 자름"
        np.savez(folder / f"{name}.npz", v=v, f=f)
        print(f"{name}: 부스러기 {n1}개{note}, 삼각형 {len(f):,}", flush=True)
