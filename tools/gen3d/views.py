"""시안에 없는 면을 그린다 (SDXL + MV-Adapter). 여섯 방향을 한꺼번에 그리되 시안에서 이미 아는 면은 고정한다.
D:/seoul-attack-work/triposg/env/Scripts/python tools/gen3d/views.py <오린 폴더> <모양 폴더> <이름[=시안]> ...
출력: <모양 폴더>/views/<이름>.npz (rgb: 6방향 그림, 앞·+X·뒤·-X·위·아래), <이름>.jpg
8GB 에 맞추려고 가중치를 채널별 8비트로 두고 쓸 때마다 16비트로 편다.
"""
import gc
import json
import os
import struct
import sys
import time
from pathlib import Path

ROOT = Path("D:/seoul-attack-work")  # 모델 가중치와 파이썬 환경을 함께 쓴다
WORK = Path("D:/monster-attack-work")
os.environ.update(HF_HOME=str(ROOT / "cache/hf"), HF_HUB_OFFLINE="1", TMP=str(WORK / "tmp"), TEMP=str(WORK / "tmp"), NUMBA_NUM_THREADS="6")
sys.path.insert(0, str(ROOT / "mvadapter/code"))
sys.path.insert(1, os.path.dirname(os.path.abspath(__file__)))
import cv2
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from numba import njit, prange
from PIL import Image

torch.cuda.set_per_process_memory_fraction(.70)  # 화면용 프로그램과 겹쳐 넘치면 열 배 느려진다. 남는 것을 쥐고 있지 않게 한다
SDXL, ADAPTER = ROOT / "mvadapter/sdxl", ROOT / "mvadapter/adapter/mvadapter_ig2mv_sdxl.safetensors"
S = 768
SPAN = .55
#         카메라 쪽        그림 오른쪽     그림 위쪽
FRAMES = [((0, -1, 0), (1, 0, 0), (0, 0, 1)), ((1, 0, 0), (0, 1, 0), (0, 0, 1)), ((0, 1, 0), (-1, 0, 0), (0, 0, 1)),
          ((-1, 0, 0), (0, -1, 0), (0, 0, 1)), ((0, 0, 1), (-1, 0, 0), (0, -1, 0)), ((0, 0, -1), (-1, 0, 0), (0, 1, 0))]
WHAT = {
    "swordsman": "a young hero boy with messy brown hair, long flowing red cape covering his whole back, white tunic, blue pants, brown leather boots and gloves, steel sword, round blue shield",
    "paladin": "a blonde girl knight with a ponytail, white and gold plate armor, white cape on her back, huge white and gold shield",
    "mage": "a wizard girl with long dark navy hair down her back, tall blue pointed wizard hat with gold trim, blue robe with gold trim, wooden staff with a blue crystal",
    "elf-archer": "an elf girl archer with a green hood, long green cape covering her back, brown leather arrow quiver strapped on her back, green tunic, brown boots, wooden bow",
    "dwarf-cannoneer": "a stout dwarf with bright orange red hair and big braided beard, goggles on his head, brown leather vest over blue shirt, brown trousers, steel toe boots, hand cannon",
    "assassin": "a hooded assassin in dark purple, long purple cape and hood covering the back, black leather outfit, two daggers",
    "priestess": "a priestess girl with long mint green hair, white and mint green dress with gold trim, golden bell staff",
    "druid": "an elf boy druid with brown hair, olive green scarf and cape, brown leather vest and shorts, wooden staff with leaves, a small brown bear cub",
    "slime": "a round glossy green slime blob with two green leaves and a short stem on top, plain green back",
    "goblin": "a green skinned goblin thief with a brown hood, purple scarf, ragged brown clothes, a big beige sack full of gold coins on its back, dagger",
    "skeleton": "a skeleton warrior with cream colored bones, rusty dark steel helmet, rusty sword, battered dark steel shield, brown boots",
    "orc": "a muscular green skinned orc with a black topknot, brown fur shoulder pad, brown leather belt and fur loincloth, big wooden club",
    "harpy": "a harpy bird warrior with teal and dark blue feathers, large teal feathered wings, tan skin legs with yellow talons, brown belt",
    "mimic": "a wooden treasure chest monster with dark iron bands and gold lock, sharp white teeth, pink tongue, brown clawed feet",
    "dark-mage": "a dark mage in a tattered black hooded robe with purple trim, skull topped purple staff",
    "golem": "a gray stone golem with green moss patches and glowing orange lava cracks",
    "wyvern": "a red wyvern with crimson scales, red leathery wings, cream colored horns and belly, spiked tail",
    "lich": "a lich king skeleton in a tattered dark purple robe with gold trim, golden crown with green gems, green ghost fire",
    "hydra": "a three headed teal hydra dragon with teal scales, cream colored belly, fins on the heads, spiked tail",
    "shadow-knight": "a knight in spiked black plate armor with a horned helmet, tattered black cape on the back, huge dark greatsword",
    "boss": "a demon general in jagged black armor with glowing red runes, huge curved black horns, tattered dark red and navy cape, enormous black greatsword with red cracks",
}


@njit(cache=True, parallel=True)
def raster(x, y, d, f, att, w):
    """여섯 방향을 나란히 그린다. att 를 보간한 그림과 깊이를 돌려준다"""
    n, c = x.shape[0], att.shape[1]
    img = np.zeros((n, w, w, c), np.float32)
    zz = np.full((n, w, w), -1e9, np.float32)
    for k in prange(n):
        for t in range(len(f)):
            i0, i1, i2 = f[t]
            ax, ay, bx, by, cx, cy = x[k, i0], y[k, i0], x[k, i1], y[k, i1], x[k, i2], y[k, i2]
            area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
            if abs(area) < 1e-9:
                continue
            for j in range(max(int(np.ceil(min(ay, by, cy) - .02)), 0), min(int(np.floor(max(ay, by, cy) + .02)) + 1, w)):
                for i in range(max(int(np.ceil(min(ax, bx, cx) - .02)), 0), min(int(np.floor(max(ax, bx, cx) + .02)) + 1, w)):
                    u = ((bx - i) * (cy - j) - (by - j) * (cx - i)) / area
                    v = ((cx - i) * (ay - j) - (cy - j) * (ax - i)) / area
                    s = 1 - u - v
                    if u >= -.03 and v >= -.03 and s >= -.03:
                        q = u * d[k, i0] + v * d[k, i1] + s * d[k, i2]
                        if q > zz[k, j, i]:
                            zz[k, j, i] = q
                            for a in range(c):
                                img[k, j, i, a] = u * att[i0, a] + v * att[i1, a] + s * att[i2, a]
    return img, zz


def unit(v):
    """모델이 배운 크기로 맞춘다: 가운데로 옮기고 가장 먼 축이 0.5"""
    mid = (v.max(0) + v.min(0)) / 2
    k = .5 / np.abs(v - mid).max()
    return mid, k


def six(v, f, att, w=S):
    mid, k = unit(v)
    p = (v - mid) * k
    fr = np.array(FRAMES, np.float32)
    x = (p @ fr[:, 1].T).T / SPAN * w / 2 + w / 2 - .5
    y = -(p @ fr[:, 2].T).T / SPAN * w / 2 + w / 2 - .5
    return raster(x.astype(np.float32), y.astype(np.float32), (p @ fr[:, 0].T).T.astype(np.float32), f, att.astype(np.float32), w)


# ---- 8비트 가중치 ----
class Packed:
    def __init__(self, w):
        w = w.float()
        flat = w.flatten(1)
        self.s = (flat.abs().amax(1) / 127).clamp(min=1e-12).view(-1, *[1] * (w.ndim - 1)).half()
        self.q = (w / self.s.float()).round().clamp(-127, 127).to(torch.int8)

    def open(self):
        return self.q.to(torch.float16) * self.s


def pack(m, w):
    m.packed = Packed(w)
    del m._parameters["weight"]
    m.weight = torch.empty(0, dtype=torch.float16, device=w.device)  # 자료형을 물어보는 코드가 있다
    if isinstance(m, nn.Linear):
        m.forward = lambda x: F.linear(x, m.packed.open(), m.bias)
    else:
        m.forward = lambda x: F.conv2d(x, m.packed.open(), m.bias, m.stride, m.padding, m.dilation, m.groups)


class Tensors:
    """safetensors 를 한 덩어리씩만 읽는다"""

    def __init__(self, path):
        with open(path, "rb") as f:
            n = struct.unpack("<Q", f.read(8))[0]
            self.head = json.loads(f.read(n))
        self.head.pop("__metadata__", None)
        self.path, self.start = path, 8 + n  # 외장 디스크에서는 memmap 이 아주 느리다

    def __contains__(self, k):
        return k in self.head

    def get(self, k):
        t = self.head[k]
        a, b = t["data_offsets"]
        x = np.fromfile(self.path, {"F16": np.float16, "F32": np.float32}[t["dtype"]], (b - a) // {"F16": 2, "F32": 4}[t["dtype"]], offset=self.start + a).reshape(t["shape"])
        return torch.from_numpy(x).cuda().half()


def fill_in(net, *files):
    """비어 있는 모델에 가중치를 곧바로 GPU 로 채운다"""
    miss = []
    for name, m in net.named_modules():
        for key in list(m._parameters):
            if m._parameters[key] is None:
                continue
            full = f"{name}.{key}" if name else key
            src = next((f for f in files if full in f), None)
            if src is None:
                miss.append(full)
                continue
            w = src.get(full)
            if key == "weight" and type(m).__name__ in ("Linear", "Conv2d", "LoRACompatibleLinear", "LoRACompatibleConv") and w.numel() > 60000:
                pack(m, w)
            else:
                m._parameters[key] = nn.Parameter(w, requires_grad=False)
    assert not miss, f"가중치 없음 {len(miss)}: {miss[:4]}"


def build():
    from accelerate import init_empty_weights
    from diffusers import EulerDiscreteScheduler, T2IAdapter, UNet2DConditionModel
    from mvadapter.models.attention_processor import DecoupledMVRowColSelfAttnProcessor2_0 as Proc, set_unet_2d_condition_attn_processor
    from mvadapter.schedulers.scheduling_shift_snr import ShiftSNRScheduler
    with init_empty_weights():
        unet = UNet2DConditionModel.from_config(UNet2DConditionModel.load_config(str(SDXL / "unet")))
        make = lambda on: lambda name, hs, cad, ap: Proc(query_dim=hs, inner_dim=hs, num_views=6, name=name, use_mv=on, use_ref=on)
        set_unet_2d_condition_attn_processor(unet, set_self_attn_proc_func=make(True), set_cross_attn_proc_func=make(False))
        cond = T2IAdapter(in_channels=6, channels=(320, 640, 1280, 1280), num_res_blocks=2, downscale_factor=16, adapter_type="full_adapter_xl")
    extra = Tensors(ADAPTER)
    fill_in(unet, extra, Tensors(SDXL / "unet/diffusion_pytorch_model.fp16.safetensors"))
    fill_in(cond, extra)
    sch = ShiftSNRScheduler.from_scheduler(EulerDiscreteScheduler.from_pretrained(str(SDXL / "scheduler")), shift_mode="interpolated", shift_scale=8.0)
    return unet.eval(), cond.eval(), sch


def words(texts):
    """글을 한 번만 읽어 두고 다시 쓴다"""
    path = WORK / "words.pt"
    old = torch.load(path) if path.exists() else {}
    todo = [t for t in texts if t not in old]
    if todo:
        from transformers import CLIPTextModel, CLIPTextModelWithProjection, CLIPTokenizer
        for part, cls in (("", CLIPTextModel), ("_2", CLIPTextModelWithProjection)):
            tok = CLIPTokenizer.from_pretrained(str(SDXL / f"tokenizer{part}"))
            net = cls.from_pretrained(str(SDXL / f"text_encoder{part}"), variant="fp16", dtype=torch.float16).cuda().eval()
            for t in todo:
                ids = tok(t, padding="max_length", max_length=77, truncation=True, return_tensors="pt").input_ids.cuda()
                r = net(ids, output_hidden_states=True)
                old.setdefault(t, {})[part] = r.hidden_states[-2].cpu()
                if part:
                    old[t]["pool"] = r.text_embeds.cpu()
            del net
            gc.collect()
            torch.cuda.empty_cache()
        torch.save(old, path)
    return {t: (torch.cat([old[t][""], old[t]["_2"]], -1).cuda(), old[t]["pool"].cuda()) for t in texts}


def reference(path):
    im = Image.open(path).convert("RGBA")
    k = S * .9 / max(im.size)
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (S, S), (128, 128, 128, 255))
    out.alpha_composite(im, ((S - im.width) // 2, (S - im.height) // 2))
    return np.asarray(out.convert("RGB")).astype(np.float32) / 255


def to_latent(vae, x):
    """x: n,h,w,3 의 0~1 그림"""
    t = torch.from_numpy(x).permute(0, 3, 1, 2).cuda().to(vae.dtype) * 2 - 1
    return torch.cat([vae.encode(i[None]).latent_dist.mode() for i in t]).float() * vae.config.scaling_factor


NEG = "watermark, ugly, deformed, noisy, blurry, low contrast"


@torch.no_grad()
def main():
    cut, shapes = Path(sys.argv[1]), Path(sys.argv[2])
    out = shapes / "views"
    out.mkdir(exist_ok=True)
    jobs = []
    for a in sys.argv[3:]:
        name, _, image = a.partition("=")
        jobs.append((name, image or name))
    say = {n: f"{WHAT[n]}, stylized hand painted cartoon game asset, cel shaded, clean flat colors, high quality, best quality" for n, _ in jobs}
    text = words([NEG, *say.values()])
    from diffusers import AutoencoderKL
    from paint import vertex_normals
    vae = AutoencoderKL.from_pretrained(str(SDXL / "vae"), variant="fp16", torch_dtype=torch.bfloat16).cuda().eval()
    vae.enable_tiling()
    t = time.time()
    unet, cond, sch = build()
    print(f"모델 올림 {time.time() - t:.0f}초, VRAM {torch.cuda.memory_allocated() / 2**30:.1f}GB", flush=True)
    ids = torch.tensor([[S, S, 0, 0, S, S]], dtype=torch.float16, device="cuda")
    steps, guide = int(os.environ.get("STEPS", 30)), 3.0
    for name, image in jobs:
        t = time.time()
        torch.cuda.reset_peak_memory_stats()
        z = np.load(shapes / f"{name}.npz")
        v, f = z["v"], z["f"]
        n = vertex_normals(v, f)
        c = np.load(shapes / "paint" / f"{name}.npz")
        mid, k = unit(v)
        img, depth = six(v, f, np.c_[(v - mid) * k, n, c["rgb"], c["seen"]])
        on = depth > -1e8
        pos, nor, rgb, seen = img[..., :3], img[..., 3:6], img[..., 6:9], img[..., 9]
        nor = nor / np.maximum(np.linalg.norm(nor, axis=-1, keepdims=True), 1e-6) * on[..., None]
        ctrl = np.concatenate([pos * on[..., None] + .5, nor / 2 + .5], -1).clip(0, 1)
        ctrl = torch.from_numpy(ctrl).permute(0, 3, 1, 2).cuda().half()
        # 아는 곳: 배경이거나 시안에서 또렷이 보인 곳. 8x8 칸이 거의 다 아는 곳일 때만 고정한다
        sure = (~on) | (seen > .55)
        base = np.where(on[..., None], rgb, .5).clip(0, 1).astype(np.float32)
        lock = F.avg_pool2d(torch.from_numpy(sure.astype(np.float32))[:, None], 8)
        lock = (-F.max_pool2d(-lock, 3, 1, 1) > .93).float().cuda()
        known = to_latent(vae, base)
        ref = to_latent(vae, reference(cut / f"{image}.png")[None]).half()
        (pe, pp), (ne, np_) = text[say[name]], text[NEG]
        hidden = {}
        unet(ref, torch.zeros((), device="cuda"), encoder_hidden_states=pe, added_cond_kwargs={"text_embeds": pp, "time_ids": ids},
             cross_attention_kwargs={"cache_hidden_states": hidden, "use_mv": False, "use_ref": False}, return_dict=False)
        # 여섯 방향이 같은 값을 보므로 복사하지 않고 한 벌을 나눠 쓴다 (1.4GB 절약)
        hidden = {a: b.expand(6, *b.shape[1:]) for a, b in hidden.items()}
        zero = torch.zeros((), dtype=torch.float16, device="cuda")
        blank = {a: zero.expand(b.shape) for a, b in hidden.items()}
        feat = cond(ctrl)
        gen = torch.Generator("cuda").manual_seed(11)
        sch.set_timesteps(steps, device="cuda")
        noise = torch.randn(known.shape, generator=gen, device="cuda")
        x = noise * sch.init_noise_sigma
        x = torch.where(lock > 0, known + noise * sch.sigmas[0], x)
        for i, ts in enumerate(sch.timesteps):
            xi = sch.scale_model_input(x, ts).half()
            r = []
            for e, p, h in ((ne, np_, blank), (pe, pp, hidden)):  # 두 갈래를 나눠 메모리를 반으로 줄인다
                r.append(unet(xi, ts, encoder_hidden_states=e.expand(6, -1, -1), added_cond_kwargs={"text_embeds": p.expand(6, -1), "time_ids": ids.expand(6, -1)},
                              cross_attention_kwargs={"mv_scale": 1.0, "ref_hidden_states": h, "ref_scale": 1.0, "num_views": 6},
                              down_intrablock_additional_residuals=[s.clone() for s in feat], return_dict=False)[0].float())
            x = sch.step(r[0] + guide * (r[1] - r[0]), ts, x, generator=gen, return_dict=False)[0]
            if i in (0, 9, 19):
                print(f"  {name} {i + 1}/{steps} {time.time() - t:.0f}초, VRAM {torch.cuda.max_memory_allocated() / 2**30:.1f}GB", flush=True)
            if i < len(sch.timesteps) - 3:  # 마지막 몇 걸음은 풀어 줘서 이음새를 녹인다
                x = torch.where(lock > 0, known + torch.randn(known.shape, generator=gen, device="cuda") * sch.sigmas[i + 1], x)
        del hidden, blank, feat
        torch.cuda.empty_cache()
        pic = torch.cat([vae.decode((q[None] / vae.config.scaling_factor).to(vae.dtype)).sample for q in x]).float()
        pic = ((pic / 2 + .5).clamp(0, 1).permute(0, 2, 3, 1).cpu().numpy() * 255).round().astype(np.uint8)
        np.savez_compressed(out / f"{name}.npz", rgb=pic)
        show = np.vstack([np.hstack(pic), np.hstack((base * 255 * (.35 + .65 * sure[..., None])).astype(np.uint8))])
        cv2.imwrite(str(out / f"{name}.jpg"), cv2.resize(show, None, fx=.6, fy=.6, interpolation=cv2.INTER_AREA)[..., ::-1])
        print(f"{name}: {time.time() - t:.0f}초, 고정 {100 * lock.mean():.0f}%, VRAM 최대 {torch.cuda.max_memory_allocated() / 2**30:.1f}GB", flush=True)


if __name__ == "__main__":
    main()
