"""관절 위치를 눈으로 잡기 위해 모델을 앞·옆·위에서 눈금과 함께 그린다.
python tools/gen3d/grid.py <모양 폴더> <그림 폴더> <이름> ...
눈금 한 칸은 키의 0.1. x는 그림 오른쪽(캐릭터의 왼손 쪽)이 +, y는 뒤쪽이 +, z는 위.
"""
import sys
from pathlib import Path
import cv2
import numpy as np

S = 760


def unit(v):
    """키를 1로 맞추고 발바닥 가운데를 원점에 둔다"""
    h = np.ptp(v[:, 2])
    foot = v[v[:, 2] < v[:, 2].min() + h * .06]
    mid = np.array([(foot[:, 0].min() + foot[:, 0].max()) / 2, (foot[:, 1].min() + foot[:, 1].max()) / 2, v[:, 2].min()])
    return (v - mid) / h


def view(p, c, right, up, way, title):
    a, b, d = p @ right, p @ up, p @ way
    lo = np.array([-.75, -.06])
    span = 1.5
    w = S
    x, y = ((a - lo[0]) / span * w).astype(int), ((1 - (b - lo[1]) / span * 1.0) * w - w * .28).astype(int)
    ok = (x >= 0) & (x < w) & (y >= 0) & (y < w)
    o = np.argsort(d[ok])
    img = np.full((w, w, 3), 235, np.uint8)
    img[y[ok][o], x[ok][o]] = c[ok][o]
    for k in range(-7, 12):
        u = int((k / 10 - lo[0]) / span * w)
        t = int((1 - (k / 10 - lo[1]) / span) * w - w * .28)
        col = (60, 60, 220) if k == 0 else (255, 120, 40) if k == 5 else (150, 150, 150)
        for q, vert in ((u, True), (t, False)):
            if 0 <= q < w:
                over = img.copy()
                cv2.line(over, (q, 0) if vert else (0, q), (q, w) if vert else (w, q), col, 1)
                img = cv2.addWeighted(over, .55, img, .45, 0)
                cv2.putText(img, f"{k / 10:.1f}", (q + 2, w - 6) if vert else (2, q - 2), 0, .38, (0, 0, 180), 1)
    cv2.putText(img, title, (10, 18), 0, .6, (0, 0, 0), 2)
    return img


if __name__ == "__main__":
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(exist_ok=True, parents=True)
    X, Y, Z = np.eye(3)
    for name in sys.argv[3:]:
        z = np.load(src / f"{name}.npz")
        v = unit(z["v"])
        c = (np.load(src / "paint" / f"{name}.npz")["rgb"][:, ::-1] * 255).astype(np.uint8)
        cv2.imwrite(str(out / f"{name}.jpg"), np.hstack([view(v, c, X, Z, -Y, name + " front"), view(v, c, Y, Z, X, "side (front is left)"), view(v, c, -X, Z, Y, "back")]))
        print(name, np.round(np.ptp(v, 0), 2))
