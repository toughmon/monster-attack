"""모양을 시안과 나란히 그려 본다 (점토 색, 3/4·앞·옆·뒤).
python tools/gen3d/look.py <오린 폴더> <모양 폴더> <그림.jpg> [color] [cpu] <이름> ...
"""
import sys
from pathlib import Path
import cv2
import numpy as np
import torch

S = 560


def normals(v, f):
    n = torch.zeros_like(v)
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    k = torch.cross(b - a, c - a, dim=-1)
    for i in range(3):
        n.index_add_(0, f[:, i], k)
    return torch.nn.functional.normalize(n, dim=-1)


def draw(v, n, turn, lift=8.0, size=S, k=1, rgb=None):
    """정점을 찍어 깊이 버퍼로 가린다. 정점이 화소보다 촘촘해서 빈틈이 없다"""
    a, e = np.radians(turn), np.radians(lift)
    way = torch.tensor([np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)], dtype=torch.float32, device=v.device)
    right = torch.tensor([np.cos(a), np.sin(a), 0], dtype=torch.float32, device=v.device)
    up = torch.linalg.cross(way, right)
    w = size * k
    mid = (v.amax(0) + v.amin(0)) / 2
    p = v - mid
    x = (p @ right * .46 + .5) * w
    y = (.5 - p @ up * .46) * w
    d = -(p @ way)
    i = (y.long().clamp(0, w - 1) * w + x.long().clamp(0, w - 1))
    z = torch.full((w * w,), 1e9, device=v.device).scatter_reduce_(0, i, d, "amin")
    hit = d <= z[i] + 1e-6
    img = torch.full((w * w, 3), .56, device=v.device)
    nn = n[hit]
    key = torch.nn.functional.normalize(way * .55 + up * .8 - right * .6, dim=0)
    rim = torch.nn.functional.normalize(-way * .3 + up * .3 + right, dim=0)
    lum = .16 + .62 * (nn @ key).clamp(0) + .22 * (nn @ rim).clamp(0) + .1 * (nn @ up).clamp(0)
    if rgb is None:
        img[i[hit]] = lum[:, None] * torch.tensor([.93, .97, 1.0], device=v.device)
    else:
        img[i[hit]] = rgb[hit].flip(-1) ** 2.2 * (.55 + 1.05 * lum[:, None])
    # 가려진 틈의 어두움을 깊이 차로 흉내 낸다
    zz = z.view(1, 1, w, w).clone()
    empty = zz > 1e8
    zz[empty] = zz[~empty].max()
    blur = torch.nn.functional.avg_pool2d(torch.nn.functional.pad(zz, (14,) * 4, mode="replicate"), 29, 1)
    ao = (1 - (zz - blur).clamp(0, .12) * 5.5).view(-1, 1)
    img = torch.where(empty.view(-1, 1), img, img * ao).clamp(0, 1) ** (1 / (1.6 if rgb is None else 2.2))
    out = (img.view(w, w, 3).cpu().numpy() * 255).astype(np.uint8)
    return cv2.resize(out, (size, size), interpolation=cv2.INTER_AREA)


def concept(path, size=S):
    im = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    k = size * .92 / max(im.shape[:2])
    im = cv2.resize(im, None, fx=k, fy=k, interpolation=cv2.INTER_AREA)
    out = np.full((size, size, 3), 150, np.uint8)
    y, x = (size - im.shape[0]) // 2, (size - im.shape[1]) // 2
    a = im[..., 3:] / 255
    s = np.s_[y:y + im.shape[0], x:x + im.shape[1]]
    out[s] = im[..., :3] * a + out[s] * (1 - a)
    return out


if __name__ == "__main__":
    cut, shape, out = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
    rows = []
    names = sys.argv[4:]
    color, dev = "color" in names, "cpu" if "cpu" in names else "cuda"
    for name in (k for k in names if k not in ("color", "cpu")):
        z = np.load(shape / f"{name}.npz")
        v, f = torch.from_numpy(z["v"]).to(dev), torch.from_numpy(z["f"]).long().to(dev)
        rgb = torch.from_numpy(np.load(shape / "paint" / f"{name}.npz")["rgb"]).to(dev) if color else None
        n = normals(v, f)
        base = name.split("_s")[0] if name.split("_s")[-1].isdigit() else name
        row = [concept(cut / f"{base}.png")] + [draw(v, n, t, l, rgb=rgb) for t, l in ((-35, 12), (0, 8), (90, 8), (180, 12), (215, 35))]
        cv2.putText(row[0], name, (10, 28), 0, .8, (255, 255, 255), 2)
        rows.append(np.hstack(row))
    cv2.imwrite(out, np.vstack(rows), [cv2.IMWRITE_JPEG_QUALITY, 90])
