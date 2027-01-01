"""이어 붙여도 티가 안 나는 배경 무늬를 그린다 (SDXL, 위아래·좌우가 이어지게 계산). 노멀은 밝기에서 뽑는다(언리얼 방향).
D:/seoul-attack-work/triposg/env/Scripts/python tools/gen3d/tiles.py <출력 폴더> [이름[:씨앗] ...]
"""
import sys
import time
from pathlib import Path
from views import ROOT, SDXL, Tensors, fill_in, words, cv2, np, torch, nn, F

# 이름: (그림 설명, 평균 색 sRGB, 대비, 노멀 세기)
TILES = {
    "grass": ("lush green meadow grass seen from directly above, soft painterly brush strokes, small tufts and a few tiny clovers", (110, 150, 58), .75, 1.6),
    "dirt": ("packed brown dirt path with small embedded pebbles, soft painterly brush strokes", (164, 120, 78), .75, 1.6),
    "cliff": ("gray brown rocky cliff face with chunky angular facets", (128, 118, 108), .9, 2.4),
    "wall": ("medieval castle wall made of large irregular light gray stone blocks with dark joints", (176, 168, 156), .9, 2.4),
    "cobble": ("old round cobblestone pavement, light warm gray stones, dark joints, a little moss", (150, 142, 128), .9, 2.4),
    "sand": ("orange desert sand with wind ripples and small stones", (214, 138, 78), .7, 1.4),
    "redrock": ("layered red sandstone canyon rock with horizontal strata", (176, 84, 52), .9, 2.4),
    "snow": ("fresh white snow surface with soft drifts and subtle blue shadows", (222, 232, 242), .55, 1.2),
    "ice": ("pale blue frozen ice surface with white cracks", (150, 196, 222), .8, 1.2),
    "ash": ("dark volcanic ash ground with black basalt pebbles and faint purple tint", (74, 62, 66), .85, 2.0),
    "basalt": ("black volcanic basalt rock with sharp angular facets", (62, 54, 60), .9, 2.4),
    "roof": ("rows of overlapping blue slate roof shingles", (66, 104, 168), .85, 2.0),
    "planks": ("wide old brown wooden planks side by side, vertical grain", (134, 92, 58), .9, 2.0),
}


def wrap(net):
    """합성곱 가장자리를 반대편과 잇는다"""
    for m in net.modules():
        if isinstance(m, nn.Conv2d) and m.padding[0] > 0:
            p = m.padding[0]
            if hasattr(m, "packed"):
                m.forward = lambda x, m=m, p=p: F.conv2d(F.pad(x, (p,) * 4, mode="circular"), m.packed.open(), m.bias, m.stride, 0, m.dilation, m.groups)
            else:
                m.forward = lambda x, m=m, p=p: F.conv2d(F.pad(x, (p,) * 4, mode="circular"), m.weight, m.bias, m.stride, 0, m.dilation, m.groups)


def finish(rgb, mean, contrast, bump):
    x = rgb.astype(np.float32) / 255
    lum = x.mean(-1)
    pad = lambda a, s: cv2.GaussianBlur(np.tile(a, (3, 3) + (1,) * (a.ndim - 2)), (0, 0), s)[a.shape[0]:2 * a.shape[0], a.shape[1]:2 * a.shape[1]]
    flat = x - pad(x, 150) + x.mean((0, 1))          # 넓은 얼룩은 반복이 눈에 띄므로 뺀다
    out = (flat - flat.mean((0, 1))) * contrast + np.array(mean, np.float32) / 255
    h = pad(lum, 1.2) - pad(lum, 24)
    h = h / (np.abs(h).std() * 3 + 1e-6)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * bump
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * bump
    n = np.dstack([-gx, -gy, np.ones_like(gx)])
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return (out.clip(0, 1) * 255).round().astype(np.uint8), ((n / 2 + .5) * 255).round().astype(np.uint8)


@torch.no_grad()
def main():
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    jobs = [(a.split(":")[0], int(a.split(":")[1]) if ":" in a else 3) for a in sys.argv[2:]] or [(n, 3) for n in TILES]
    neg = "perspective, horizon, objects, text, watermark, logo, strong shadows, blurry, vignette, border, frame, people, car"
    say = {n: f"seamless tileable texture, flat top-down orthographic view of {TILES[n][0]}, hand painted stylized game texture, matte, even diffuse light, high detail, fills the whole image" for n, _ in jobs}
    text = words([neg, *say.values()])
    from accelerate import init_empty_weights
    from diffusers import AutoencoderKL, EulerDiscreteScheduler, UNet2DConditionModel
    with init_empty_weights():
        unet = UNet2DConditionModel.from_config(UNet2DConditionModel.load_config(str(SDXL / "unet")))
    fill_in(unet, Tensors(SDXL / "unet/diffusion_pytorch_model.fp16.safetensors"))
    vae = AutoencoderKL.from_pretrained(str(SDXL / "vae"), variant="fp16", torch_dtype=torch.bfloat16).cuda().eval()
    wrap(unet.eval()); wrap(vae)
    sch = EulerDiscreteScheduler.from_pretrained(str(SDXL / "scheduler"))
    ids = torch.tensor([[1024, 1024, 0, 0, 1024, 1024]], dtype=torch.float16, device="cuda")
    for name, seed in jobs:
        t = time.time()
        gen = torch.Generator("cuda").manual_seed(seed)
        sch.set_timesteps(28, device="cuda")
        x = torch.randn((1, 4, 128, 128), generator=gen, device="cuda") * sch.init_noise_sigma
        for ts in sch.timesteps:
            xi = sch.scale_model_input(x, ts).half()
            r = [unet(xi, ts, encoder_hidden_states=e, added_cond_kwargs={"text_embeds": p, "time_ids": ids}, return_dict=False)[0].float() for e, p in (text[neg], text[say[name]])]
            x = sch.step(r[0] + 6.0 * (r[1] - r[0]), ts, x, generator=gen, return_dict=False)[0]
        torch.cuda.empty_cache()
        pic = vae.decode((x / vae.config.scaling_factor).to(vae.dtype)).sample[0].float()
        pic = ((pic / 2 + .5).clamp(0, 1).permute(1, 2, 0).cpu().numpy() * 255).round().astype(np.uint8)
        _, mean, contrast, bump = TILES[name]
        c, n = finish(pic, mean, contrast, bump)
        cv2.imwrite(str(out / f"{name}.png"), c[..., ::-1]); cv2.imwrite(str(out / f"{name}_n.png"), n[..., ::-1])
        print(f"{name}: {time.time() - t:.0f}초, VRAM {torch.cuda.max_memory_allocated() / 2**30:.1f}GB", flush=True)


if __name__ == "__main__":
    main()
