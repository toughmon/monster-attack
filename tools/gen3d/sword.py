"""검사의 칼만 떼어 궁극기에 쓰는 거대한 검 모델을 만든다. 칼끝이 아래를 본다.
python tools/gen3d/sword.py <bake 폴더> <models/props 폴더>
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from rig import weights, write_static
from skeletons import SKELETONS

src, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(exist_ok=True, parents=True)
z = np.load(src / "swordsman_low.npz")
v, n, uv, f = z["v"], z["n"], z["uv"].reshape(-1, 3, 2), z["f"]
bones = SKELETONS["swordsman"]
k = [b[0] for b in bones].index("weapon")
ok = (weights(v, f, bones)[2] == k)[f].all(1)
down = np.array(bones[k][3], float) - bones[k][2]
down /= np.linalg.norm(down)
side = np.cross(down, [0, 1, 0])
side /= np.linalg.norm(side)
turn = np.stack([side, np.cross(-down, side), -down])
used, new = np.unique(f[ok], return_inverse=True)
p = v[used] @ turn.T
lo, hi = p.min(0), p.max(0)
p = (p - [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]) / (hi[2] - lo[2])
write_static(out / "sword.glb", p, n[used] @ turn.T, uv[ok].reshape(-1, 2), new.reshape(-1, 3))
Image.open(src / "swordsman.png").convert("RGB").save(out / "sword.png", optimize=True)
print(f"꼭짓점 {len(p):,}, 삼각형 {ok.sum():,}")
