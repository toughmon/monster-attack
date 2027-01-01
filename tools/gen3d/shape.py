"""오려 낸 시안 한 장을 3D 모양으로 바꾼다 (TripoSG, MIT).
D:/seoul-attack-work/triposg/env/Scripts/python tools/gen3d/shape.py <오린 폴더> <출력 폴더> <이름[:씨앗]> ...
출력: <이름>.npz (v: 정점, f: 삼각형). 좌표는 Blender 와 같은 Z 위쪽, -Y 정면으로 바꿔 저장한다.
메모리를 아끼려고 잠재값을 먼저 모두 구해 latent/ 에 두고, 모델을 내린 뒤 해독한다. 있는 잠재값은 다시 쓴다.
"""
import ctypes
import gc
import os
import shutil
import sys
import time
from pathlib import Path

ROOT = Path("D:/seoul-attack-work")  # 모델 가중치와 파이썬 환경을 함께 쓴다
WORK = Path("D:/monster-attack-work")
os.environ.update(HF_HOME=str(ROOT / "cache/hf"), HF_HUB_OFFLINE="1", TMP=str(WORK / "tmp"), TEMP=str(WORK / "tmp"))
sys.path.insert(0, str(ROOT / "triposg/code"))
import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image
from skimage.measure import marching_cubes
from triposg.models.autoencoders import TripoSGVAEModel
from triposg.pipelines.pipeline_triposg import TripoSGPipeline

BOUND = 1.005


def square(path, pad=.1):
    """흰 배경 정사각 그림으로 만든다"""
    im = Image.open(path).convert("RGBA")
    n = int(max(im.size) / (1 - 2 * pad))
    out = Image.new("RGBA", (n, n), (255, 255, 255, 255))
    out.alpha_composite(im, ((n - im.width) // 2, (n - im.height) // 2))
    return out.convert("RGB").resize((1024, 1024), Image.LANCZOS)


def room(need):
    """윈도우 약정 메모리가 모자라면 페이지 파일이 C 드라이브를 채운다. 여유가 생길 때까지 기다린다"""
    class M(ctypes.Structure):
        _fields_ = [("n", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(k, ctypes.c_ulonglong) for k in ("tp", "ap", "tc", "ac", "tv", "av", "x")]
    for _ in range(60):
        m = M(n=ctypes.sizeof(M))
        ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
        grow = max(0, shutil.disk_usage("C:/").free / 2**30 - 30)  # C 에 30GB 는 늘 남긴다
        if m.ac / 2**30 + min(grow, 12) > need:
            return
        time.sleep(5)
    sys.exit("약정 메모리가 모자라 멈춤")


class Field:
    """잠재값에서 공간의 안팎 값을 읽는다. 좌표와 주파수는 32비트, 어텐션만 16비트로 계산한다"""

    def __init__(self, vae, z):
        self.vae = vae
        self.z = vae.post_quant(z.to(vae.dtype))
        self.kv = None

    def __call__(self, p, step=60000):
        out = []
        for i in range(0, len(p), step):
            q = self.vae.embedder(p[None, i:i + step].float()).to(self.z.dtype)
            r, self.kv = self.vae.decoder(self.z, q, self.kv)
            out.append(r[0, :, 0].float())
        return torch.cat(out)


def field_grid(read, base=160, levels=2):
    """성긴 격자에서 시작해 표면 근처만 두 배씩 촘촘하게 다시 읽는다"""
    n = base
    ax = torch.linspace(-BOUND, BOUND, n + 1, device="cuda")
    g = read(torch.stack(torch.meshgrid(ax, ax, ax, indexing="ij"), -1).view(-1, 3)).view(n + 1, n + 1, n + 1)
    for k in range(levels):
        s = (g > 0).half()[None, None]
        r = 2 if k == 0 else 1
        near = (F.max_pool3d(s, 2 * r + 1, 1, r) != -F.max_pool3d(-s, 2 * r + 1, 1, r))[0, 0]
        n *= 2
        g = F.interpolate(g[None, None], size=(n + 1,) * 3, mode="trilinear", align_corners=True)[0, 0]
        near = near.repeat_interleave(2, 0).repeat_interleave(2, 1).repeat_interleave(2, 2)[:n + 1, :n + 1, :n + 1]
        idx = near.nonzero()
        del near, s
        g[idx[:, 0], idx[:, 1], idx[:, 2]] = read(idx.float() * (2 * BOUND / n) - BOUND)
        del idx
        torch.cuda.empty_cache()
    return g.cpu().numpy()


def surface(g):
    v, f, _, _ = marching_cubes(g, 0)
    v = v * (2 * BOUND / (g.shape[0] - 1)) - BOUND
    return np.stack([v[:, 0], -v[:, 2], v[:, 1]], -1).astype(np.float32), f.astype(np.int32)


class Done(Exception):
    pass


def latents(jobs, src, out):
    pipe = TripoSGPipeline.from_pretrained(str(ROOT / "triposg/half"), vae=None, torch_dtype=torch.float16).to("cuda")
    pipe.set_progress_bar_config(disable=True)
    for name, seed, stem in jobs:
        room(2)
        t = time.time()

        def grab(p, i, step, kw):
            if i == p.num_timesteps - 1:  # 해독은 따로 한다
                np.save(out / f"{stem}.npy", kw["latents"].float().cpu().numpy())
                raise Done
            return kw

        try:
            pipe(square(src / f"{name}.png"), generator=torch.Generator("cuda").manual_seed(seed),
                 num_inference_steps=50, guidance_scale=7.0, callback_on_step_end=grab)
        except Done:
            print(f"{stem}: 잠재값 {time.time() - t:.0f}초", flush=True)


if __name__ == "__main__":
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    lat = out / "latent"
    lat.mkdir(parents=True, exist_ok=True)
    jobs = []
    for a in sys.argv[3:]:
        name, _, seed = a.partition(":")
        jobs.append((name, int(seed or 7), name + (f"_s{seed}" if seed else "")))
    room(8)
    with torch.no_grad():
        todo = [j for j in jobs if not (lat / f"{j[2]}.npy").exists()]
        if todo:
            latents(todo, src, lat)
            gc.collect()
            torch.cuda.empty_cache()
        vae = TripoSGVAEModel.from_pretrained(str(ROOT / "triposg/half/vae"), torch_dtype=torch.float16).to("cuda").eval()
        for _, _, stem in jobs:
            room(5)
            t = time.time()
            g = field_grid(Field(vae, torch.from_numpy(np.load(lat / f"{stem}.npy")).cuda()))
            torch.cuda.empty_cache()
            t1 = time.time()
            v, f = surface(g)
            del g
            np.savez(out / f"{stem}.npz", v=v, f=f)
            print(f"{stem}: 정점 {len(v):,}, 삼각형 {len(f):,}, 해독 {t1 - t:.0f}초 + 표면 {time.time() - t1:.0f}초, VRAM {torch.cuda.max_memory_allocated() / 2**30:.1f}GB", flush=True)
