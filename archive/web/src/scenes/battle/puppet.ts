import Phaser from 'phaser';

/**
 * Skeletal animation for single painted poses.
 *
 * tools/rigs.py binds every pixel region of a resting pose to bones. Here the
 * bones are posed procedurally (walk, flap, breathe, wind up), cloth and hair
 * hang on damped springs, and the vertices are skinned each frame. Poses
 * without a skeleton (attack, hurt...) use the same mesh path with a bend that
 * runs up the body, so they also flex instead of tilting like cardboard.
 */

interface RigJson {
  v: number[];
  q: number[];
  s: number[][];
  b: { n: string; p: number; x: number; y: number; l: number }[];
}

interface Bone {
  name: string;
  kind: string;
  index: number;
  parent: number;
  x: number;
  y: number;
  /** pivot relative to the feet; sign tells which side of the body it is on */
  side: number;
  rot: number;
  sx: number;
  sy: number;
  tx: number;
  ty: number;
  ang: number;
  vel: number;
  m: [number, number, number, number, number, number];
}

interface Skin {
  rest: Float32Array; // x, y relative to the feet
  uv: number[]; // mesh vertices template: x, y, u, v
  order: number[]; // a, b, c, page - two triangles per quad
  weights: number[][] | null;
  bones: Omit<Bone, 'rot' | 'sx' | 'sy' | 'tx' | 'ty' | 'ang' | 'vel' | 'm'>[];
  w: number;
  h: number;
}

/** What the unit is doing this frame. Distances are in unscaled sprite pixels. */
export interface Motion {
  dt: number;
  t: number;
  /** +1 faces right, -1 faces left */
  dir: number;
  /** walk cycle position, radians; advances with distance travelled */
  stride: number;
  /** 0 standing .. 1 walking */
  walk: number;
  fly: boolean;
  /** horizontal speed, feeds cloth drag */
  vx: number;
  /** -1 wound up .. 0 rest .. 1 follow-through */
  swing: number;
  /** extra forward (+) / backward (-) lean in the facing direction */
  lean: number;
  squashX: number;
  squashY: number;
  /** violent shiver 0..1 */
  shake: number;
  /** animation speed multiplier, 0 freezes (rooted, stunned) */
  energy: number;
}

const SPRING = /^(cape|hair|tail|drape|skirt|flame)$/;
const SWAY: Record<string, [amp: number, freq: number, stiff: number, damp: number, drag: number]> = {
  cape: [0.13, 2.3, 42, 6, 0.0024],
  hair: [0.085, 2.7, 70, 7, 0.0016],
  tail: [0.11, 2.1, 46, 7, 0.001],
  drape: [0.085, 2.5, 60, 7, 0.0014],
  skirt: [0.05, 1.9, 60, 8, 0.001],
  flame: [0.16, 9, 90, 7, 0.003],
};

const skins = new Map<string, Skin>();

export function clearSkins(): void {
  skins.clear(); // atlas frames belong to a game instance
}

function skinFor(scene: Phaser.Scene, name: string): Skin {
  const key = name;
  const hit = skins.get(key);
  if (hit) return hit;
  const frame = scene.textures.getFrame('units', name)!;
  const rig = (scene.cache.json.get('rigs') as Record<string, RigJson>)[name];
  const { width: w, height: h } = frame;
  const px = frame.pivotX * w;
  const py = frame.pivotY * h;
  let pts: number[];
  let quads: number[];
  if (rig) {
    pts = rig.v;
    quads = rig.q;
  } else {
    const nx = Math.max(4, Math.round(w / 30));
    const ny = Math.max(4, Math.round(h / 26));
    pts = [];
    quads = [];
    for (let j = 0; j <= ny; j++) for (let i = 0; i <= nx; i++) pts.push((w * i) / nx, (h * j) / ny);
    for (let j = 0; j < ny; j++)
      for (let i = 0; i < nx; i++) {
        const a = j * (nx + 1) + i;
        quads.push(a, a + 1, a + nx + 1, a + nx + 2);
      }
  }
  const n = pts.length / 2;
  const rest = new Float32Array(n * 2);
  const uv: number[] = new Array(n * 4);
  for (let i = 0; i < n; i++) {
    const [x, y] = [pts[i * 2], pts[i * 2 + 1]];
    rest[i * 2] = x - px;
    rest[i * 2 + 1] = y - py;
    uv[i * 4] = uv[i * 4 + 1] = 0;
    uv[i * 4 + 2] = frame.u0 + (frame.u1 - frame.u0) * (x / w);
    uv[i * 4 + 3] = frame.v0 + (frame.v1 - frame.v0) * (y / h);
  }
  const page = frame.sourceIndex;
  const order: number[] = [];
  for (let i = 0; i < quads.length; i += 4) {
    const [p, q, r, s] = quads.slice(i, i + 4);
    order.push(p, q, r, page, q, r, s, page);
  }
  const skin: Skin = {
    rest, uv, order, w, h,
    weights: rig?.s ?? null,
    bones: (rig?.b ?? []).map((b) => {
      const [, kind, index] = /^([a-z]+)([A-Z]?\d?)$/.exec(b.n)!;
      return { name: b.n, kind, index: Number(index.replace(/\D/g, '') || 1), parent: b.p, x: b.x - px, y: b.y - py, side: Math.sign(b.x - px) || 1 };
    }),
  };
  skins.set(key, skin);
  return skin;
}

export class Puppet {
  readonly mesh: Phaser.GameObjects.Mesh2D;
  readonly shadow: Phaser.GameObjects.Mesh2D;
  frame = '';
  private skin!: Skin;
  private rigs = new Map<string, Bone[]>();
  private bones: Bone[] = [];
  private lastVx = 0;

  constructor(private scene: Phaser.Scene, frame: string) {
    // start with degenerate geometry; setFrame swaps in the real thing
    const make = () => scene.add.mesh2d(0, 0, 'units', [0, 0, 0, 0], [0, 0, 0, 0]).setUseOrderedIndices(true);
    this.shadow = make().setTint(0x080a16).setTintMode(Phaser.TintModes.FILL).setAlpha(0.3).setDepth(3);
    this.mesh = make();
    this.setFrame(frame);
  }

  get width(): number { return this.skin.w; }
  get height(): number { return this.skin.h; }

  setFrame(name: string): void {
    if (name === this.frame) return;
    this.frame = name;
    this.skin = skinFor(this.scene, name);
    for (const m of [this.mesh, this.shadow]) {
      m.vertices = this.skin.uv.slice();
      m.indices = m.indicesOrdered = this.skin.order;
    }
    let bones = this.rigs.get(name);
    if (!bones) {
      bones = this.skin.bones.map((b) => ({ ...b, rot: 0, sx: 1, sy: 1, tx: 0, ty: 0, ang: 0, vel: 0, m: [1, 0, 0, 1, 0, 0] }));
      this.rigs.set(name, bones);
    }
    this.bones = bones;
  }

  destroy(): void {
    this.shadow.destroy();
    this.mesh.destroy();
  }

  update(m: Motion): void {
    if (this.bones.length) this.poseBones(m);
    this.deform(m);
    this.lastVx = m.vx;
  }

  // --------------------------------------------------------------- posing

  private poseBones(m: Motion): void {
    const { dir, walk, stride, energy } = m;
    const t = m.t;
    const sin = Math.sin;
    const H = this.skin.h;
    const wind = Math.min(0, m.swing); // -1..0
    const blow = Math.max(0, m.swing); // 0..1, only used by units without a painted attack
    const pass = (1 - Math.cos(stride)) / 2; // 0 legs apart, 1 legs together
    const breathe = sin(t * 2.4) * energy;
    const jolt = (m.vx - this.lastVx) * 0.004;

    for (const b of this.bones) {
      b.rot = b.tx = b.ty = 0;
      b.sx = b.sy = 1;
      switch (b.kind) {
        case 'hip':
          if (m.fly) b.ty = -sin(t * 8.5) * H * 0.028 * energy;
          else {
            b.ty = -pass * walk * H * 0.03 + breathe * H * 0.008 * (1 - walk) - wind * H * 0.035;
            b.rot = sin(stride) * 0.03 * walk;
          }
          b.tx = wind * dir * H * 0.03 + sin(t * 1.2) * H * 0.008 * energy * (1 - walk); // shifts weight while waiting
          break;
        case 'chest':
          b.sy = 1 + breathe * 0.022;
          b.sx = 1 + breathe * 0.013;
          b.rot = sin(stride + 0.6) * 0.055 * walk + sin(t * 1.2 - 0.5) * 0.018 * energy * (1 - walk) + wind * dir * 0.2 + blow * dir * 0.16;
          break;
        case 'head':
          b.rot = -sin(stride + 0.2) * 0.05 * walk + sin(t * 1.3 + 1 + b.x * 0.05) * 0.034 * energy - wind * dir * 0.1;
          b.ty = -breathe * H * 0.004;
          break;
        case 'arm':
          // weapon arm (B) swings against the legs and cocks back before a blow
          b.rot = b.name === 'armB'
            ? sin(stride) * 0.16 * walk + sin(t * 2.4 + 0.7) * 0.05 * energy + wind * dir * 0.55
            : -sin(stride) * 0.12 * walk + sin(t * 2.4 + 1.6) * 0.04 * energy - wind * dir * 0.16 + blow * dir * 0.34;
          break;
        case 'fore':
          b.rot = sin(stride - 0.7) * 0.14 * walk * (b.name === 'foreB' ? 1 : -1) + wind * dir * 0.25;
          break;
        case 'weapon':
        case 'blade':
          b.rot = sin(stride - 0.9) * 0.09 * walk + sin(t * 2.4 + 0.2) * 0.02 * energy + wind * dir * 0.3 + blow * dir * 0.25;
          break;
        case 'sack':
          b.rot = sin(stride * 2 - 1) * 0.05 * walk;
          b.ty = Math.abs(sin(stride - 0.5)) * -H * 0.018 * walk;
          break;
        case 'pet':
          b.sy = 1 + sin(t * 2.9) * 0.02 * energy;
          b.rot = sin(t * 1.1) * 0.02 * energy;
          break;
        case 'leg': {
          if (m.fly) {
            b.rot = sin(t * 4 + b.x) * 0.08 * energy;
            break;
          }
          const front = b.side === dir; // the leg on the leading side swings while sin < 0
          const inward = b.side * 0.46 * pass * walk;
          const lift = Math.max(0, front ? -sin(stride) : sin(stride)) * walk;
          b.rot = inward;
          b.ty = -lift * H * 0.045;
          break;
        }
        case 'shin': {
          const leg = this.bones[b.parent];
          const lift = Math.max(0, leg.side === dir ? -sin(stride) : sin(stride)) * walk;
          b.rot = dir * lift * 0.6 - leg.rot * 0.35;
          break;
        }
        case 'wing': {
          const outer = b.index === 2;
          const beat = t * 8.5 - (outer ? 0.95 : 0);
          b.rot = b.side * (sin(beat) * (outer ? 0.42 : 0.38) + (outer ? 0.05 : 0.1)) * energy;
          b.sx = 1 - (outer ? 0.1 : 0.04) * (1 + Math.cos(beat)) * energy;
          break;
        }
        case 'neck':
          b.rot = sin(t * 1.7 + b.index * 2.1) * 0.1 * energy + wind * dir * 0.2;
          break;
        case 'jaw':
          b.rot = (Math.abs(sin(stride * 1.5)) * 0.16 * walk + (sin(t * 3) * 0.5 + 0.5) * 0.05) * energy - wind * 0.24;
          break;
      }
      if (SPRING.test(b.kind)) {
        const [amp, freq, stiff, damp, drag] = SWAY[b.kind];
        const gain = 0.6 + b.index * 0.35; // tips move more than roots
        const aim = (amp * gain * sin(t * freq - b.index * 1.05 + b.x * 0.02) + Phaser.Math.Clamp(m.vx * drag, -0.5, 0.5) * gain) * (0.25 + energy * 0.75);
        const dt = Math.min(m.dt, 0.033);
        b.vel += ((aim - b.ang) * stiff - b.vel * damp + jolt * 60 * gain - wind * dir * 3) * dt;
        b.ang = Phaser.Math.Clamp(b.ang + b.vel * dt, -0.9, 0.9);
        b.rot = b.ang;
        if (b.kind === 'flame') b.sy = 1 + sin(t * 13 + b.index) * 0.08;
      }
      this.solve(b);
    }
  }

  /** world matrix = parent * translate(pivot + offset) * rotate * scale * translate(-pivot) */
  private solve(b: Bone): void {
    const c = Math.cos(b.rot);
    const s = Math.sin(b.rot);
    const [a1, b1, c1, d1] = [c * b.sx, s * b.sx, -s * b.sy, c * b.sy];
    const e1 = b.x + b.tx - a1 * b.x - c1 * b.y;
    const f1 = b.y + b.ty - b1 * b.x - d1 * b.y;
    const o = b.m;
    if (b.parent < 0) {
      o[0] = a1; o[1] = b1; o[2] = c1; o[3] = d1; o[4] = e1; o[5] = f1;
      return;
    }
    const p = this.bones[b.parent].m;
    o[0] = p[0] * a1 + p[2] * b1;
    o[1] = p[1] * a1 + p[3] * b1;
    o[2] = p[0] * c1 + p[2] * d1;
    o[3] = p[1] * c1 + p[3] * d1;
    o[4] = p[0] * e1 + p[2] * f1 + p[4];
    o[5] = p[1] * e1 + p[3] * f1 + p[5];
  }

  // ------------------------------------------------------------- skinning

  private deform(m: Motion): void {
    const { rest, weights, h: H, w: W } = this.skin;
    const out = this.mesh.vertices;
    const sh = this.shadow.vertices;
    const n = rest.length / 2;
    const bones = this.bones;
    const lean = m.lean * m.dir * H;
    const flutter = weights ? 0 : 1;
    const shiver = m.shake * 3.5 * Math.sin(m.t * 90);
    for (let i = 0; i < n; i++) {
      const rx = rest[i * 2];
      const ry = rest[i * 2 + 1];
      let x = rx;
      let y = ry;
      if (weights) {
        const w = weights[i];
        x = y = 0;
        for (let k = 0; k < w.length; k += 2) {
          const q = bones[w[k]].m;
          const g = w[k + 1] / 255;
          x += (q[0] * rx + q[2] * ry + q[4]) * g;
          y += (q[1] * rx + q[3] * ry + q[5]) * g;
        }
      }
      const up = Math.max(0, -ry / H); // 0 at the soles, 1 at the crown
      if (flutter) {
        // trailing cloth and hair sit behind the body: let that side ripple
        const back = Phaser.Math.Clamp((-m.dir * rx) / W * 2.4 - 0.25, 0, 1) * Math.min(1, up * 3);
        x += Math.sin(m.t * 11 + ry * 0.045) * 5 * back * m.energy;
        y += Math.sin(m.t * 11 + rx * 0.05 + 1) * 6 * back * m.energy;
      }
      x = x * m.squashX + lean * up ** 1.5 + shiver * up;
      y = y * m.squashY + Math.abs(lean) * up * up * 0.12;
      out[i * 4] = x;
      out[i * 4 + 1] = y;
      // the same silhouette laid on the ground, falling away from the light
      sh[i * 4] = x - y * 0.42;
      sh[i * 4 + 1] = y * 0.24;
    }
  }
}
