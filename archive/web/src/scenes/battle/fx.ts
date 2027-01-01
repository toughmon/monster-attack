import Phaser from 'phaser';
import { LANES, W } from '../../data/field';
import type { BattleEvent } from '../../sim/battle';
import type { UnitView } from './unit-view';

type Drawable = Phaser.GameObjects.Image | Phaser.GameObjects.Mesh2D | Phaser.GameObjects.Container | Phaser.GameObjects.BitmapText | Phaser.GameObjects.Text;
interface Live {
  obj: Drawable;
  t: number;
  dur: number;
  step: (k: number, dt: number) => void;
  end?: () => void;
}

const ADD = Phaser.BlendModes.ADD;
const Ease = Phaser.Math.Easing;
const lerp = Phaser.Math.Linear;
const rand = Phaser.Math.FloatBetween;

/**
 * Short-lived battle visuals. They tick on battle time rather than on tweens,
 * so pause, double speed and ultimate slow-motion apply to everything at once.
 */
export class Fx {
  private live: Live[] = [];

  constructor(private scene: Phaser.Scene, private ground: number) {}

  update(dt: number): void {
    const keep: Live[] = [];
    for (const f of this.live.splice(0)) {
      f.t += dt;
      const k = Math.min(1, f.t / f.dur);
      if (k >= 0) f.step(k, dt);
      if (k < 1) keep.push(f);
      else {
        f.end?.();
        f.obj.destroy();
      }
    }
    this.live.push(...keep); // effects spawned by end() are already in the list
  }

  run<T extends Drawable>(obj: T, dur: number, step: (k: number, dt: number) => void, end?: () => void, delay = 0): T {
    this.live.push({ obj, t: -delay, dur, step, end });
    if (delay > 0) obj.setVisible(false);
    else step(0, 0);
    if (delay > 0) this.live[this.live.length - 1].step = (k, dt) => (obj.setVisible(true), step(k, dt));
    return obj;
  }

  private img(frame: string, x: number, y: number, depth: number, scale = 1): Phaser.GameObjects.Image {
    return this.scene.add.image(x, y, 'fx', frame).setDepth(depth).setScale(scale);
  }

  private glow(x: number, y: number, depth: number, size: number, tint: number): Phaser.GameObjects.Image {
    return this.scene.add.image(x, y, 'glow').setDepth(depth).setDisplaySize(size, size).setTint(tint).setBlendMode(ADD);
  }

  // ------------------------------------------------------------- feedback

  number(x: number, y: number, amount: number, kind: 'hero' | 'mob' | 'heal' | 'shield', weak: boolean): void {
    const big = weak || amount >= 300;
    const size = kind === 'mob' ? (amount >= 300 ? 54 : big ? 44 : 32) : 34;
    const tint = kind === 'heal' ? 0x8dff7a : kind === 'hero' ? 0xff7a68 : kind === 'shield' ? 0xa8dcff : big ? 0xffd34a : 0xffffff;
    const t = this.scene.add.bitmapText(x, y, 'digits', `${kind === 'heal' ? '+' : ''}${amount}`, size).setOrigin(0.5).setTint(tint).setDepth(4000);
    t.setLetterSpacing(-10);
    const dx = rand(-26, 26);
    this.run(t, 0.75, (k) => {
      t.setPosition(x + dx * k, y - Ease.Cubic.Out(k) * 66);
      t.setScale(k < 0.15 ? lerp(1.5, 1, k / 0.15) : 1).setAlpha(k > 0.65 ? 1 - (k - 0.65) / 0.35 : 1);
    });
  }

  private pic(key: string, x: number, y: number, depth: number, tint = 0xffffff): Phaser.GameObjects.Image {
    return this.scene.add.image(x, y, key).setDepth(depth).setTint(tint);
  }

  /** soft lights for magic; physical hits use impact() */
  spark(x: number, y: number, depth: number, tint: number, n = 4, reach = 60): void {
    for (let i = 0; i < n; i++) {
      const a = rand(0, Phaser.Math.TAU);
      const d = rand(reach * 0.5, reach);
      const g = this.glow(x, y, depth, 30, tint);
      const s = g.scale;
      this.run(g, rand(0.2, 0.34), (k) => g.setPosition(x + Math.cos(a) * d * Ease.Cubic.Out(k), y + Math.sin(a) * d * Ease.Cubic.Out(k)).setScale(s * (1 - k)));
    }
  }

  /** cartoon hit: a spiky star that pops and shrinks, with streaks flying off along the blow */
  impact(x: number, y: number, size: number, dir: number, tint = 0xffffff): void {
    const star = this.pic('impact', x, y, 3350, tint).setRotation(rand(0, 6));
    const s = size / 200;
    this.run(star, 0.17, (k) => star.setScale(s * (k < 0.3 ? 0.5 + k * 2.3 : 1.2 * (1 - (k - 0.3) / 0.7) ** 0.6)).setAlpha(k > 0.75 ? (1 - k) * 4 : 1));
    for (let i = 0; i < 4; i++) {
      const a = rand(-0.9, 0.9) + (dir < 0 ? Math.PI : 0);
      const far = size * rand(0.5, 0.95);
      const l = this.pic('streak', x, y, 3349, i % 2 ? 0xffe9a0 : 0xffffff).setRotation(a);
      this.run(l, rand(0.14, 0.22), (k) => {
        const e = Ease.Cubic.Out(k);
        l.setPosition(x + Math.cos(a) * far * e, y + Math.sin(a) * far * e).setScale((size / 170) * (1 - k * 0.6), (size / 130) * (1 - k));
      });
    }
  }

  /** a blade's path: crescent sweeping from above the shoulder to the ground */
  slashArc(v: UnitView, size: number, tint: number, o: { from?: number; to?: number; dx?: number; dy?: number; dur?: number; flat?: number } = {}): void {
    const dir = v.mob ? -1 : 1;
    const { from = -1.1, to = 0.75, dx = 44, dy = 0, dur = 0.2, flat = 0.82 } = o;
    const arc = this.pic('slash', 0, 0, 0, tint);
    const box = this.scene.add.container(v.x + dir * dx * v.scale, v.y - v.mid + dy, [arc]).setDepth(160 + v.y);
    const s = (size / 320) * v.scale;
    this.run(box, dur, (k) => {
      const e = Ease.Cubic.Out(k);
      arc.setRotation(lerp(from, to, e));
      box.setScale(dir * s * (0.8 + e * 0.3), s * flat * (0.8 + e * 0.3)).setAlpha(k < 0.45 ? 1 : 1 - (k - 0.45) / 0.55);
    });
  }

  /** a straight, fast thrust */
  thrust(v: UnitView, tint: number, n = 2): void {
    const dir = v.mob ? -1 : 1;
    for (let i = 0; i < n; i++) {
      const y = v.y - v.mid * 0.95 + (i - (n - 1) / 2) * 22;
      const l = this.pic('streak', v.x, y, 160 + v.y, tint);
      this.run(l, 0.16, (k) => l.setPosition(v.x + dir * lerp(40, 125, Ease.Cubic.Out(k)) * v.scale, y).setScale(dir * 1.25 * (1 - k * 0.5), 1.1 * (1 - k)), undefined, i * 0.03);
    }
  }

  puff(x: number, y: number, size: number, tint: number, o: { dx?: number; dy?: number; dur?: number; depth?: number; delay?: number; to?: number; alpha?: number } = {}): void {
    const { dx = 0, dy = -24, dur = 0.5, depth = 99 + y, delay = 0, to = tint, alpha = 0.92 } = o;
    const p = this.pic('puff', x, y, depth, tint).setRotation(rand(0, 6));
    const spin = rand(-0.9, 0.9);
    const r0 = p.rotation;
    const mix = Phaser.Display.Color.Interpolate;
    const [ca, cb] = [Phaser.Display.Color.ValueToColor(tint), Phaser.Display.Color.ValueToColor(to)];
    this.run(p, dur, (k) => {
      const e = Ease.Cubic.Out(k);
      // cel smoke doesn't fade, it grows and is eaten away
      p.setPosition(x + dx * e, y + dy * e).setRotation(r0 + spin * k).setScale((size / 128) * (0.45 + e * 0.75) * (k > 0.55 ? 1 - (k - 0.55) / 0.45 : 1)).setAlpha(alpha);
      if (to !== tint) {
        const c = mix.ColorWithColor(ca, cb, 100, Math.round(k * 100));
        p.setTint(Phaser.Display.Color.GetColor(c.r, c.g, c.b));
      }
    }, undefined, delay);
  }

  /** kicked up by feet, landings and heavy blows */
  dust(x: number, y: number, weight: number): void {
    const n = weight > 0.95 ? 3 : 1;
    for (let i = 0; i < n; i++) this.puff(x + rand(-14, 14) * weight, y - 2, 24 * weight + 7, this.ground, { dx: rand(-26, 30) * weight, dy: rand(-20, -8) * weight, dur: rand(0.35, 0.55), depth: 101 + y });
  }

  debris(x: number, y: number, n: number, tint: number, power = 1): void {
    for (let i = 0; i < n; i++) {
      const c = this.pic('chip', x, y, 3100 + y, tint);
      const [vx, vy, spin, s] = [rand(-260, 260) * power, rand(-520, -240) * power, rand(-12, 12), rand(0.3, 0.75)];
      const dur = rand(0.55, 0.85);
      this.run(c, dur, (k) => {
        const t = k * dur;
        c.setPosition(x + vx * t, Math.min(y + 12, y + vy * t + 900 * t * t)).setRotation(spin * t).setScale(s * (k > 0.8 ? (1 - k) * 5 : 1));
      });
    }
  }

  /** flash, fire, smoke, stones, scorched ground - in that order */
  explode(x: number, y: number, r: number): void {
    const big = r > 150;
    const u = r / 100;
    const f = this.glow(x, y - 40 * u, 3360, 420 * u, 0xfff0c0);
    const fs = f.scale;
    this.run(f, 0.14, (k) => f.setScale(fs * (0.6 + k * 0.6)).setAlpha(1 - k));
    this.impact(x, y - 36 * u, 260 * u, 1);
    const art = this.img('fx-explosion', x, y - 46 * u, 3340, 0.1).setRotation(rand(-0.2, 0.2));
    const s = 0.62 * u;
    this.run(art, big ? 0.34 : 0.22, (k) => art.setScale(s * lerp(0.45, 1.12, Ease.Quartic.Out(k))).setAlpha(k < 0.55 ? 1 : 1 - (k - 0.55) / 0.45));
    // short-lived fire tongues...
    const n = big ? 10 : 5;
    for (let i = 0; i < n; i++) {
      const a = (i / n) * Phaser.Math.TAU + rand(-0.3, 0.3);
      const d = rand(50, 105) * u;
      this.puff(x + Math.cos(a) * 18 * u, y - 38 * u + Math.sin(a) * 12 * u, rand(40, 66) * u, i % 2 ? 0xff8a1e : 0xffd23c, {
        dx: Math.cos(a) * d, dy: Math.sin(a) * d * 0.6 - 20 * u, dur: rand(0.24, 0.38), depth: 3345, delay: rand(0, 0.05), to: 0xe8481c,
      });
    }
    // ...then thinner grey smoke that climbs away
    for (let i = 0; i < (big ? 6 : 3); i++)
      this.puff(x + rand(-46, 46) * u, y - rand(10, 60) * u, rand(38, 62) * u, i % 2 ? 0x6e6672 : 0x8c8590, {
        dx: rand(-40, 40) * u, dy: -rand(60, 120) * u, dur: rand(0.55, 0.85), depth: 3325, delay: rand(0.12, 0.26), to: 0xb4aeb8, alpha: 0.72,
      });
    this.debris(x, y - 10, big ? 12 : 4, 0xa58468, big ? 1.25 : 0.7);
    const mark = this.pic('scorch', x, y + 4, 2.5).setDisplaySize(r * 2.1, r * 0.62);
    this.run(mark, big ? 2.6 : 1.2, (k) => mark.setAlpha(k < 0.5 ? 0.9 : 1.8 * (1 - k)));
  }

  die(v: UnitView): void {
    const s = v.release();
    const { x, y, scaleX, scaleY } = s;
    const dir = v.mob ? 1 : -1;
    const big = v.height > 190;
    s.clearTint();
    // knocked off its feet, then gone in a cloud
    this.run(s, big ? 0.5 : 0.36, (k) => {
      s.setPosition(x + dir * 64 * Ease.Cubic.Out(k), y - Math.sin(Math.min(1, k * 1.15) * Math.PI) * 46).setRotation(dir * 1.25 * Ease.Quadratic.In(k));
      s.setScale(scaleX * (1 - k * 0.12), scaleY * (1 - k * 0.12));
      s.setTint(k > 0.7 ? 0xffffff : 0xffc8b8);
    }, () => {
      const [px, py] = [x + dir * 62, y - 26];
      const n = big ? 9 : 5;
      for (let i = 0; i < n; i++) this.puff(px + rand(-26, 26), py + rand(-16, 16), (big ? 92 : 58) * rand(0.7, 1.15), i % 2 ? 0xe9dcf4 : 0xc9b2dc, { dx: rand(-54, 54), dy: rand(-64, -12), dur: rand(0.4, 0.7), depth: 150 + y });
      const soul = this.glow(px, py - 10, 3300, 66, 0xb98cff);
      this.run(soul, 0.7, (k) => soul.setPosition(px + Math.sin(k * 9) * 12, py - 10 - 110 * k).setAlpha(0.8 * (1 - k)));
    });
  }

  coin(x: number, y: number, toX: number, toY: number, land: () => void): void {
    const c = this.scene.add.image(x, y, 'ui', 'icon-coins').setScale(0.36).setDepth(4100);
    const px = x + rand(-60, 60);
    this.run(c, 0.7, (k) => {
      if (k < 0.3) c.setPosition(lerp(x, px, k / 0.3), y - Math.sin((k / 0.3) * Math.PI * 0.5) * 50);
      else {
        const q = Ease.Cubic.In((k - 0.3) / 0.7);
        c.setPosition(lerp(px, toX, q), lerp(y - 50, toY, q));
      }
    }, land);
  }

  // ---------------------------------------------------------------- shots

  shot(e: Extract<BattleEvent, { t: 'shot' }>, from: UnitView, to: UnitView): void {
    const dir = from.mob ? -1 : 1;
    const x0 = from.x + dir * 62 * from.scale;
    const y0 = from.y - from.mid - 4;
    const aim = () => (to.gone ? null : { x: to.x, y: to.y - to.mid });
    let goal = aim() ?? { x: to.x, y: to.y - 70 };
    const depth = 3200;
    const look = {
      arrow: () => this.img('fx-arrow', x0, y0, depth, 0.78),
      fire: () => this.img('fx-fireball', x0, y0, depth, 0.24),
      'big-fire': () => this.img('fx-fireball', x0, y0, depth, 0.52),
      cannon: () => this.img('fx-cannonball', x0, y0, depth, 0.8),
      flame: () => this.img('fx-fireball', x0, y0, depth, 0.42),
      holy: () => this.pic('orb', x0, y0, depth, 0xa8ffd0).setScale(0.52),
      dark: () => this.pic('orb', x0, y0, depth, 0xb56cff).setScale(0.66),
      soul: () => this.pic('orb', x0, y0, depth, 0x7dff6a).setScale(0.72),
    } as const;
    if (!(e.kind in look)) return;
    const o = look[e.kind as keyof typeof look]();
    const arc = e.kind === 'cannon' ? 90 : e.kind === 'arrow' ? 16 : 0;
    const tail = { fire: 0xff9a3c, 'big-fire': 0xff8a2c, flame: 0xff8a2c, holy: 0x9affc8, dark: 0x8a3cff, soul: 0x4cff42 }[e.kind as string];
    const fiery = o.texture.key === 'fx' && /fire|flame/.test(e.kind);
    const size = o.scaleX;
    const dirX = to.x >= from.x ? 1 : -1;
    if (e.kind === 'cannon') {
      this.impact(x0 + 26, y0 + 6, 120, 1);
      for (let i = 0; i < 4; i++) this.puff(x0 + 24, y0 + 6, rand(34, 54), 0xe8e2dc, { dx: rand(20, 90), dy: rand(-40, 14), dur: rand(0.35, 0.6), depth: 3190 });
    }
    let px = x0;
    let py = y0;
    this.run(o, e.dur, (k) => {
      goal = aim() ?? goal;
      const x = lerp(x0, goal.x, k);
      const y = lerp(y0, goal.y, k) - Math.sin(k * Math.PI) * arc;
      o.setPosition(x, y);
      const a = Math.atan2(y - py, x - px);
      if (k > 0) {
        if (e.kind === 'arrow') o.setRotation(a);
        else if (o.texture.key === 'orb') o.setRotation(k * 7);
        else if (e.kind !== 'cannon' && o.texture.key === 'fx') o.setRotation(a - 0.72); // painted heading down-right
      }
      if (fiery && k > 0 && k < 1) {
        o.setScale(size * (1 + Math.sin(k * 60) * 0.09), size * (1 + Math.cos(k * 47) * 0.09));
if (Math.random() < 0.55) this.puff(x - dirX * 26 * size + rand(-8, 8), y + rand(-26, 26) * size, rand(60, 105) * size, Math.random() < 0.5 ? 0xffd84a : 0xff9a2a, { dx: -dirX * rand(10, 34), dy: rand(-20, 10), dur: rand(0.14, 0.24), depth: depth - 2, to: 0xee4418 });
      } else if (tail && k > 0 && k < 1) {
        const g = this.glow(x, y, depth - 1, o.displayWidth * 1.15, tail);
        const s = g.scale;
        this.run(g, 0.22, (q) => g.setScale(s * (1 - q)).setAlpha(0.6 * (1 - q)));
      }
      [px, py] = [x, y];
    });
  }

  pierce(lane: number, x: number): void {
    const y = LANES[lane].y - 88 * LANES[lane].scale;
    const a = this.img('fx-arrow', x, y, 3300, 1.7).setTint(0xd8ffc0);
    const g = this.glow(x, y, 3299, 60, 0x9dff70);
    g.setOrigin(1, 0.5);
    this.run(a, (W - x) / 2200, (k) => a.setX(lerp(x, W + 80, k)));
    this.run(g, (W - x) / 2200 + 0.15, (k) => g.setX(lerp(x, W + 100, k)).setDisplaySize(520, 46).setAlpha(0.9));
  }

  // --------------------------------------------------------------- blasts

  blast(e: Extract<BattleEvent, { t: 'blast' }>): void {
    const lane = LANES[e.lane];
    const { x } = e;
    const { y } = lane;
    const cam = this.scene.cameras.main;
    switch (e.fx) {
      case 'fire':
        this.explode(x, y, e.r > 150 ? 170 * lane.scale : 62 * lane.scale);
        if (e.r > 150) cam.shake(180, 0.005);
        break;
      case 'cannon':
        this.explode(x, y, 78 * lane.scale);
        cam.shake(70, 0.0022);
        break;
      case 'whirl': {
        // two blades chasing each other around the body, seen at an angle
        const arcs = [0, Math.PI].map((a, i) => this.pic('slash', 0, 0, 0, i ? 0xffe6a8 : 0xffffff).setRotation(a));
        const box = this.scene.add.container(x, y - 58 * lane.scale, arcs).setDepth(160 + y);
        this.run(box, 0.5, (k) => {
          arcs.forEach((a, i) => a.setRotation(i * Math.PI + Ease.Cubic.Out(k) * 9));
          const w = lerp(1.1, 2.15, Ease.Cubic.Out(k)) * lane.scale;
          box.setScale(w, w * 0.42).setAlpha(k < 0.55 ? 1 : 1 - (k - 0.55) / 0.45);
        });
        for (let i = 0; i < 10; i++) {
          const a = (i / 10) * Phaser.Math.TAU;
          this.puff(x + Math.cos(a) * 60, y + Math.sin(a) * 18, 46, this.ground, { dx: Math.cos(a) * 130, dy: Math.sin(a) * 40 - 14, dur: rand(0.4, 0.6) });
        }
        cam.shake(120, 0.003);
        break;
      }
      case 'buckshot': {
        const [mx, my] = [x + 86 * lane.scale, y - 78 * lane.scale];
        this.impact(mx, my, 300, 1);
        for (let i = 0; i < 18; i++) {
          const a = rand(-0.34, 0.34);
          const d = rand(e.r * 0.55, e.r);
          const b = this.pic('streak', mx, my, 3300, i % 3 ? 0xffd070 : 0xffffff).setRotation(a);
          this.run(b, rand(0.14, 0.26), (k) => b.setPosition(mx + Math.cos(a) * d * k, my + Math.sin(a) * d * k).setScale(0.9 * (1 - k * 0.5), 0.8 * (1 - k)));
        }
        for (let i = 0; i < 8; i++) this.puff(mx, my, rand(50, 90), 0xf0e6dc, { dx: rand(20, 200), dy: rand(-70, 40), dur: rand(0.4, 0.75), depth: 3190 });
        cam.shake(150, 0.005);
        break;
      }
      case 'holy-sword':
        cam.shake(280, 0.011);
        this.impact(x, y - 30, 420, 1);
        this.ring(x, y, 620, 0xffe28a);
        this.debris(x, y, 14, 0xe0c080, 1.3);
        for (let i = 0; i < 10; i++) this.puff(x + rand(-50, 50), y, rand(50, 84), this.ground, { dx: rand(-170, 170), dy: rand(-60, -10), dur: rand(0.5, 0.8) });
        break;
      case 'meteor':
      case 'giant-shell':
        this.explode(x, y, e.fx === 'meteor' ? 300 : 240);
        this.ring(x, y, e.r * 2.3, 0xffa04a);
        cam.shake(420, 0.016);
        for (let i = 0; i < 7; i++) {
          const f = this.img('fx-flame', x + rand(-e.r, e.r) * 0.8, y + rand(-70, 70), 140 + y, rand(0.4, 0.8));
          const s = f.scale;
          this.run(f, rand(0.7, 1.2), (k) => f.setScale(s * (1 + Math.sin(k * 40) * 0.07), s * (1 - k * 0.7) * (1 + Math.cos(k * 50) * 0.1)).setAlpha(1 - k * k), undefined, rand(0.05, 0.25));
        }
    }
  }

  private ring(x: number, y: number, size: number, tint: number): void {
    const r = this.scene.add.image(x, y, 'bubble').setTint(tint).setBlendMode(ADD).setDepth(20);
    this.run(r, 0.55, (k) => r.setDisplaySize(size * Ease.Cubic.Out(k), size * 0.34 * Ease.Cubic.Out(k)).setAlpha(1 - k));
  }

  /** something big on its way down */
  incoming(e: Extract<BattleEvent, { t: 'incoming' }>): void {
    const { y } = LANES[e.lane];
    const mark = this.scene.add.image(e.x, y, 'shadow').setDepth(3);
    this.run(mark, e.dur, (k) => mark.setDisplaySize(420 * k, 120 * k));
    if (e.fx === 'holy-sword') {
      const s = this.img('fx-holy-sword', e.x, y, 180 + y, 1.15);
      this.run(s, e.dur + 0.75, (k) => {
        const fall = Math.min(1, (k * (e.dur + 0.75)) / e.dur);
        s.setY(y - 900 * (1 - Ease.Cubic.In(fall))).setAlpha(k > 0.75 ? (1 - k) * 4 : 1);
      });
      return;
    }
    const m = e.fx === 'meteor' ? this.img('fx-meteor', e.x, y, 3400, 1.5) : this.img('fx-cannonball', e.x, y, 3400, 4.2);
    const dx = e.fx === 'meteor' ? 620 : -700;
    this.run(m, e.dur, (k) => m.setPosition(e.x + dx * (1 - k), y - 60 - 860 * (1 - Ease.Quadratic.In(k))));
  }

  rain(dur: number): void {
    const n = 150;
    for (let i = 0; i < n; i++) {
      const lane = LANES[i % 3];
      const x = rand(420, 1700);
      const y = lane.y + rand(-14, 14);
      const a = this.img('fx-arrow', x, y, 3100 + y, 0.85).setRotation(2.1);
      this.run(a, 0.5, (k) => {
        const f = Math.min(1, k / 0.5);
        a.setPosition(x + 360 * (1 - f), y - 620 * (1 - f)).setAlpha(k > 0.7 ? (1 - k) / 0.3 : 1);
      }, undefined, (i / n) * dur);
    }
  }

  // --------------------------------------------------------------- status

  slash(v: UnitView): void {
    const s = this.img('fx-shadow-slash', v.x + rand(-20, 20), v.y - v.mid, 3300, 0.62).setRotation(rand(0, 6));
    this.run(s, 0.24, (k) => s.setScale(lerp(0.4, 0.8, Ease.Cubic.Out(k))).setAlpha(1 - k * k));
  }

  blink(v: UnitView, x: number, y: number): void {
    for (const [gx, gy] of [[v.x, v.y - 70], [x, y - 70]]) {
      const g = this.glow(gx, gy, 3200, 190, 0x8a4cff);
      this.run(g, 0.32, (k) => g.setDisplaySize(190 * (1 - k * 0.6), 190 * (1 + k)).setAlpha(1 - k));
    }
  }

  roots(v: UnitView, dur: number): void {
    const r = this.img('fx-roots', v.x, v.y + 8, 130 + v.y, 0.1);
    const s = Math.min(0.62, 0.3 + v.width / 800);
    this.run(r, dur, (k) => r.setScale(s, s * 0.8 * (k < 0.06 ? k / 0.06 : k > 0.93 ? (1 - k) / 0.07 : 1)).setVisible(!v.gone));
  }

  buff(kind: 'shield' | 'heal' | 'revive', v: UnitView): void {
    if (kind === 'shield') return this.spark(v.x, v.y - v.mid, 3200, 0x8fd0ff, 6, 80);
    const big = kind === 'revive';
    const b = this.img(big ? 'fx-resurrection' : 'fx-heal', v.x, v.y + 8, 150 + v.y, big ? 0.62 : 0.66);
    const { y } = b;
    this.run(b, big ? 1.1 : 0.7, (k) => b.setY(y - (big ? 0 : 46 * k)).setAlpha(k < 0.15 ? k / 0.15 : k > 0.6 ? (1 - k) / 0.4 : 1));
  }

  zap(v: UnitView): void {
    const z = this.img('fx-lightning', v.x, v.y + 6, 200 + v.y, 0.62);
    this.run(z, 0.28, (k) => z.setAlpha(k < 0.2 || (k > 0.3 && k < 0.7) ? 1 : 0.4 * (1 - k)));
  }

  /** expanding circle used when the boss starts or lands a pattern */
  shockwave(x: number, y: number, tint: number): void {
    this.ring(x, y, 1500, tint);
    this.scene.cameras.main.shake(320, 0.012);
  }
}
