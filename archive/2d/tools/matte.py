"""Cut-out helpers for the concept sheets.

The sheets have a flat backdrop (beige for characters, navy for effects/UI).
The backdrop is removed by flooding from the border in Lab space, so white
armour and dresses -- which are nearly beige -- survive: they sit behind dark
outlines the flood cannot cross. Enclosed pockets (between legs, inside a bow)
are cleared only when they match the backdrop in lightness *and* chroma.
"""
import numpy as np
from PIL import Image
from scipy import ndimage as ndi


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float64)


def to_lab(rgb):
    c = rgb / 255.0
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ m.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def backdrop(rgb):
    """Smooth per-pixel backdrop estimate (bilinear between the four corners)."""
    h, w = rgb.shape[:2]
    k = max(6, min(24, min(h, w) // 12))
    c = [np.median(p.reshape(-1, 3), 0) for p in (rgb[:k, :k], rgb[:k, -k:], rgb[-k:, :k], rgb[-k:, -k:])]
    y, x = np.linspace(0, 1, h)[:, None, None], np.linspace(0, 1, w)[None, :, None]
    return (c[0] * (1 - x) + c[1] * x) * (1 - y) + (c[2] * (1 - x) + c[3] * x) * y


def flood(mask):
    lab, _ = ndi.label(mask)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    return np.isin(lab, edge[edge > 0])


def pockets(cand, dist, max_mean, min_area, extra=None):
    lab, n = ndi.label(cand)
    if not n:
        return np.zeros_like(cand)
    idx = np.arange(1, n + 1)
    ok = (ndi.sum(cand, lab, idx) > min_area) & (ndi.mean(dist, lab, idx) < max_mean)
    if extra is not None:
        ok &= ndi.mean(extra, lab, idx) > 0
    return np.isin(lab, idx[ok])


def cut_beige(rgb, ground, keep_pockets=(), loose=False, loose_boxes=()):
    """-> (rgb, alpha, shadow).

    ground: [(y0, y1)] bands that hold painted ground shadows; those are
    removed because the game draws its own. keep_pockets: boxes whose enclosed
    backdrop-coloured areas are white cloth/steel, not holes. loose: sheet has
    no white subjects, so pockets can be matched generously.
    """
    bg = backdrop(rgb)
    L, B = to_lab(rgb), to_lab(bg)
    d = L - B
    dist = np.sqrt((d ** 2).sum(-1))
    chroma = np.hypot(L[..., 1], L[..., 2]) - np.hypot(B[..., 1], B[..., 2])
    h, w = dist.shape
    band = np.zeros((h, w), bool)
    for y0, y1 in ground:
        band[y0:y1] = True
    lum = ndi.gaussian_filter(L[..., 0], 0.7)
    grad = np.hypot(ndi.sobel(lum, 0), ndi.sobel(lum, 1))
    shadow = band & (d[..., 0] < -1.5) & (d[..., 0] > -24) & (chroma > -4) & (chroma < 24) \
        & (np.abs(d[..., 1]) < 9) & (L[..., 2] > B[0, 0, 2] * 0.55)
    near = dist < 4.5
    clear = flood(near | shadow)

    white = np.zeros((h, w), bool)
    for x0, y0, x1, y1 in keep_pockets:
        white[y0:y1, x0:x1] = True
    clear |= pockets(near & ~clear & ~white, dist, 2.6, 30, chroma + 1.6)
    wide = np.full((h, w), loose)
    for x0, y0, x1, y1 in loose_boxes:
        wide[y0:y1, x0:x1] = True
    clear |= pockets((dist < 9) & wide & ~clear & ~white, dist, 7.0, 45, chroma + 7)
    clear |= pockets(shadow & (grad < 16) & ~clear & ~white, dist, 30, 60)

    if loose:  # pale halos painted around the figures, eaten from the outside in
        pale = (dist < 15) & (L[..., 0] > 74) & ~white
        clear |= flood(clear | pale)
        clear |= pockets(pale & ndi.binary_dilation(clear, iterations=2), dist, 15, 6)
    fg = ~clear
    faint = (dist < 9) | (shadow & (dist < 24))
    for _ in range(3):  # peel leftover backdrop/shadow anti-aliasing off the rim
        fg &= ~(fg & ndi.binary_dilation(~fg) & faint & ~white)
    out, alpha = soften(rgb, bg, fg)
    return out, alpha, shadow & clear, dist


def soften(rgb, bg, fg):
    """Even one-pixel edge, coloured by the drawing's own outline.

    The painted outline is only 2-3px wide, so simply reusing edge pixels (half
    backdrop) leaves pale dots along every contour. Edge pixels instead take the
    darkest colour nearby, which is the outline; unlined things such as fire
    keep their own colour with the backdrop subtracted.
    """
    body = ndi.binary_opening(fg, iterations=2)
    thin = fg & ~ndi.binary_dilation(body, iterations=2)  # bowstrings, whiskers, sparks
    smooth = (ndi.gaussian_filter(fg.astype(float), 1.1) > 0.5) | thin
    alpha = np.clip((ndi.gaussian_filter(smooth.astype(float), 0.8) - 0.22) / 0.56, 0, 1)
    alpha = np.where(thin, np.maximum(alpha, 0.85), alpha)

    lum = np.where(fg, rgb @ np.array([0.3, 0.59, 0.11]), 1e9)
    dark, ink = lum.copy(), rgb.copy()
    r = 3
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dx * dx + dy * dy > r * r + 1:
                continue
            moved = np.roll(lum, (dy, dx), (0, 1))
            better = moved < dark
            dark = np.where(better, moved, dark)
            ink[better] = np.roll(rgb, (dy, dx), (0, 1))[better]
    edge = ~ndi.binary_erosion(fg, iterations=2)
    lined = dark < 75
    a = np.maximum(alpha, 0.35)[..., None]
    unmixed = np.clip((rgb - (1 - a) * bg) / a, 0, 255)
    paint = np.where(lined[..., None], ink, np.where((alpha < 0.98)[..., None] & (lum < 1e8)[..., None], unmixed, np.where((lum < 1e8)[..., None], rgb, ink)))
    return np.where((edge & ~thin)[..., None], paint, rgb), np.where(dark < 1e8, alpha, 0)


def cut_glow(rgb, lo=9.0, hi=46.0):
    """Translucent light painted on navy: alpha follows distance from the backdrop."""
    bg = backdrop(rgb)
    dist = np.sqrt(((to_lab(rgb) - to_lab(bg)) ** 2).sum(-1))
    t = np.clip((dist - lo) / (hi - lo), 0, 1)
    alpha = t * t * (3 - 2 * t)
    safe = np.maximum(alpha, 0.08)[..., None]
    return np.clip((rgb - (1 - safe) * bg) / safe, 0, 255), alpha


def cut_solid(rgb, tol=6.0, pocket_mean=3.2, pocket_area=60, shadow_band=None):
    """Opaque subject painted on navy, including subjects with near-navy interiors."""
    bg = backdrop(rgb)
    L, B = to_lab(rgb), to_lab(bg)
    dist = np.sqrt(((L - B) ** 2).sum(-1))
    cand = dist < tol
    if shadow_band:
        y0, y1 = shadow_band
        s = np.zeros_like(cand)
        s[y0:y1] = True
        cand |= s & (L[..., 2] < B[..., 2] * 0.35) & (L[..., 0] < B[..., 0] + 2)
    clear = flood(cand)
    if pocket_area:
        clear |= pockets((dist < tol) & ~clear, dist, pocket_mean, pocket_area)
    fg = ~clear
    for _ in range(2):
        fg &= ~(fg & ndi.binary_dilation(~fg) & (dist < tol * 1.8))
    return soften(rgb, bg, fg)


def rgba(rgb, alpha):
    a = np.clip(alpha, 0, 1)
    out = np.dstack([rgb * (a > 0)[..., None], a * 255])
    return Image.fromarray(np.round(out).astype(np.uint8), "RGBA")
