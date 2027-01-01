import Phaser from 'phaser';
import { BG_Y, H, W } from '../../data/field';
import type { Mood } from '../../data/stages';

/** stage art is 1936 units wide, centred, and shifted up by BG_Y */
const OX = (W - 1936) / 2;

export interface Patch {
  mesh: Phaser.GameObjects.Mesh2D;
  rest: number[];
  /** per-vertex freedom: 0 on the seam, 1 in the middle (or at a banner's hem) */
  free: number[];
  amp: number;
  speed: number;
  phase: number;
  cloth: boolean;
}

/** Redraw a rectangle of a painting on a mesh whose rim stays put. */
export function pinPatch(scene: Phaser.Scene, key: string, artWidth: number, ox: number, oy: number,
  x: number, y: number, w: number, h: number, amp: number, cloth: boolean): Patch {
  const tex = scene.textures.getFrame(key)!;
  const k = tex.width / artWidth;
  const [nx, ny] = cloth ? [4, 8] : [7, 7];
  const verts: number[] = [];
  const rest: number[] = [];
  const free: number[] = [];
  const quads: number[] = [];
  for (let j = 0; j <= ny; j++)
    for (let i = 0; i <= nx; i++) {
      const [fx, fy] = [i / nx, j / ny];
      const px = Phaser.Math.Clamp(x + (fx - 0.5) * w, 0, artWidth);
      const py = Math.max(0, y + (fy - 0.5) * h);
      rest.push(px + ox, py + oy);
      verts.push(px + ox, py + oy, tex.u0 + (tex.u1 - tex.u0) * ((px * k) / tex.width), tex.v0 + (tex.v1 - tex.v0) * ((py * k) / tex.height));
      const edge = Math.sin(fx * Math.PI) * Math.sin(fy * Math.PI);
      free.push(Math.max(0, cloth ? Math.sin(fx * Math.PI) ** 0.5 * Math.sin(fy * Math.PI) : edge ** 0.7) || 0);
      if (i < nx && j < ny) {
        const a = j * (nx + 1) + i;
        quads.push(a, a + 1, a + nx + 1, 0, a + 1, a + nx + 1, a + nx + 2, 0);
      }
    }
  const mesh = scene.add.mesh2d(0, 0, key, verts, quads).setDepth(0.5).setUseOrderedIndices(true);
  mesh.indicesOrdered = quads;
  return { mesh, rest, free, amp, speed: cloth ? 2.6 : 1.3 + Math.random() * 0.4, phase: Math.random() * 6, cloth };
}

export function swayPatches(patches: Patch[], t: number): void {
  for (const p of patches) {
    const v = p.mesh.vertices;
    // gusts: everything leans together, then relaxes
    const gust = 0.65 + 0.35 * Math.sin(t * 0.5 + p.phase * 0.2);
    for (let i = 0; i < p.free.length; i++) {
      const [x, y] = [p.rest[i * 2], p.rest[i * 2 + 1]];
      const a = p.free[i] * p.amp * gust;
      if (p.cloth) {
        v[i * 4] = x + a * Math.sin(t * p.speed - y * 0.035 + p.phase);
        v[i * 4 + 1] = y + a * 0.5 * Math.sin(t * p.speed * 0.9 - y * 0.03 + p.phase + 1);
      } else {
        v[i * 4] = x + a * (Math.sin(t * p.speed + p.phase) + 0.45 * Math.sin(t * p.speed * 2.3 + x * 0.03 + y * 0.02));
        v[i * 4 + 1] = y + a * 0.35 * Math.sin(t * p.speed * 1.7 + x * 0.04);
      }
    }
  }
}

/**
 * Brings a still background painting to life: pieces of it are redrawn on
 * small meshes that are pinned at their edges, so trees sway and banners
 * ripple with no visible seam. Plus light, weather and foreground.
 */
export class World {
  private patches: Patch[] = [];
  private torches: { glow: Phaser.GameObjects.Image; core: Phaser.GameObjects.Image; seed: number }[] = [];
  private clouds: Phaser.GameObjects.Image[] = [];
  private rays: Phaser.GameObjects.Image[] = [];
  private motes: { img: Phaser.GameObjects.Image; vx: number; vy: number; spin: number; seed: number; depth: number }[] = [];

  constructor(private scene: Phaser.Scene, bg: string, private mood: Mood) {
    const art = scene.add.image(W / 2, BG_Y, bg).setOrigin(0.5, 0).setDepth(0);
    art.setScale(1936 / art.width);
    for (const [x, y, w, h, amp, kind] of mood.sway) this.patches.push(pinPatch(scene, bg, 1936, OX, BG_Y, x, y, w, h, amp, kind === 'cloth'));

    for (const [x, y] of mood.torches) {
      const glow = scene.add.image(x + OX, y + BG_Y, 'glow').setTint(mood.torch).setBlendMode(Phaser.BlendModes.ADD).setDepth(1);
      const core = scene.add.image(x + OX, y + BG_Y - 4, 'glow').setTint(0xfff2b0).setBlendMode(Phaser.BlendModes.ADD).setDepth(1).setDisplaySize(40, 56);
      this.torches.push({ glow, core, seed: Math.random() * 9 });
    }
    if (mood.clouds)
      for (let i = 0; i < 3; i++) {
        // soft cloud shadows sliding over the field
        const c = scene.add.image(i * 900 - 200, 560 + i * 110, 'shadow').setDisplaySize(900 + i * 160, 240).setDepth(2).setAlpha(0.38);
        this.clouds.push(c);
      }
    if (mood.rays)
      for (let i = 0; i < 4; i++) this.rays.push(scene.add.image(520 + i * 300, -60, 'ray').setOrigin(0.5, 0).setDisplaySize(190 + i * 40, 980).setRotation(0.38).setTint(mood.rays).setBlendMode(Phaser.BlendModes.ADD).setDepth(2850));
    for (let i = 0; i < mood.weather.count; i++) this.addMote(i);

    // colour grade: a breath of the sky's colour from above, darker corners for depth
    scene.add.rectangle(W / 2, H / 2, W, H, mood.haze, mood.hazeAlpha).setDepth(2860).setBlendMode(Phaser.BlendModes.ADD);
    scene.add.image(W / 2, H / 2 - 60, 'vignette').setDisplaySize(W * 1.05, H * 1.12).setTint(0x060a1c).setAlpha(0.36).setDepth(2870);
  }

  private addMote(i: number): void {
    const { weather } = this.mood;
    const near = i % 5 === 0;
    const img = this.scene.add.image(Math.random() * W, Math.random() * 900, weather.texture).setDepth(near ? 2900 : 90);
    const size = Phaser.Math.FloatBetween(weather.size[0], weather.size[1]) * (near ? 1.7 : 1);
    img.setDisplaySize(size * (weather.texture === 'leaf' ? 1.6 : 1), size).setTint(weather.tints[i % weather.tints.length]).setAlpha(near ? 0.75 : 0.9);
    if (weather.glow) img.setBlendMode(Phaser.BlendModes.ADD);
    const pace = near ? 1.6 : 1;
    this.motes.push({
      img, seed: Math.random() * 9, depth: near ? 1 : 0, spin: weather.texture === 'leaf' ? Phaser.Math.FloatBetween(-2, 2) : 0,
      vx: weather.wind * pace * Phaser.Math.FloatBetween(0.7, 1.3), vy: weather.fall * pace * Phaser.Math.FloatBetween(0.7, 1.3),
    });
  }

  update(t: number, dt: number): void {
    swayPatches(this.patches, t);
    for (const f of this.torches) {
      const flick = 1 + Math.sin(t * 13 + f.seed) * 0.07 + Math.sin(t * 29 + f.seed * 3) * 0.06;
      f.glow.setDisplaySize(230 * flick, 230 * flick).setAlpha(0.5 * flick);
      f.core.setAlpha(0.45 * flick);
    }
    for (const c of this.clouds) {
      c.x += dt * 26;
      if (c.x > W + 560) c.x = -560;
    }
    this.rays.forEach((r, i) => r.setAlpha(0.05 + 0.045 * Math.sin(t * 0.45 + i * 1.7)));
    for (const m of this.motes) {
      const { img } = m;
      img.x += (m.vx + Math.sin(t * 1.1 + m.seed) * 22) * dt;
      img.y += (m.vy + Math.sin(t * 1.7 + m.seed * 2) * 12) * dt;
      img.rotation += m.spin * dt;
      if (this.mood.weather.glow) img.setAlpha(0.45 + 0.4 * Math.sin(t * 3 + m.seed * 4));
      if (img.x < -40) img.x = W + 40;
      if (img.x > W + 40) img.x = -40;
      if (img.y > 900) img.y = -30;
      if (img.y < -40) img.y = 890;
    }
  }
}

/** Swirling portal surface: a disc whose texture is twisted more near the eye. */
export class Vortex {
  readonly mesh: Phaser.GameObjects.Mesh2D;
  private static RINGS = 6;
  private static SEGS = 22;
  private uv: { cx: number; cy: number; rx: number; ry: number };

  constructor(scene: Phaser.Scene, x: number, y: number, rx: number, ry: number) {
    const f = scene.textures.getFrame('ui', 'portal-swirl')!;
    this.uv = { cx: (f.u0 + f.u1) / 2, cy: (f.v0 + f.v1) / 2, rx: ((f.u1 - f.u0) / 2) * 0.94, ry: ((f.v1 - f.v0) / 2) * 0.94 };
    const verts: number[] = [];
    const quads: number[] = [];
    const { RINGS, SEGS } = Vortex;
    for (let r = 0; r <= RINGS; r++)
      for (let s = 0; s <= SEGS; s++) {
        const a = (s / SEGS) * Math.PI * 2;
        verts.push(Math.cos(a) * rx * (r / RINGS), Math.sin(a) * ry * (r / RINGS), 0, 0);
        if (r < RINGS && s < SEGS) {
          const p = r * (SEGS + 1) + s;
          quads.push(p, p + 1, p + SEGS + 1, f.sourceIndex, p + 1, p + SEGS + 1, p + SEGS + 2, f.sourceIndex);
        }
      }
    this.mesh = scene.add.mesh2d(x, y, 'ui', verts, quads).setUseOrderedIndices(true);
    this.mesh.indicesOrdered = quads;
    this.update(0);
  }

  update(t: number): void {
    const { RINGS, SEGS } = Vortex;
    const v = this.mesh.vertices;
    let i = 0;
    for (let r = 0; r <= RINGS; r++) {
      const k = r / RINGS;
      const twist = t * (0.9 + (1 - k) * 0.5) + (1 - k) * 2.4;
      const pull = k * (1 + 0.035 * Math.sin(t * 2.2 + k * 5));
      for (let s = 0; s <= SEGS; s++, i += 4) {
        const a = (s / SEGS) * Math.PI * 2 + twist;
        v[i + 2] = this.uv.cx + Math.cos(a) * this.uv.rx * Math.min(1, pull);
        v[i + 3] = this.uv.cy + Math.sin(a) * this.uv.ry * Math.min(1, pull);
      }
    }
  }
}
