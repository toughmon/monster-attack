import Phaser from 'phaser';
import { LANES } from '../../data/field';
import { Battle, MOVE_TIME, type Ally, type Mob } from '../../sim/battle';
import { Bar } from '../../ui/kit';
import { Puppet, type Motion } from './puppet';

const { ADD, MULTIPLY } = Phaser.TintModes;
const Ease = Phaser.Math.Easing;
const HERO_HEIGHT = 186;
const BEAR_HEIGHT = 150;
const FLY_HEIGHT = 96;

/** seconds: cock back on the resting pose, strike pose, settle */
const SWING = { melee: [0.1, 0.2, 0.13], heavy: [0.17, 0.26, 0.18], ranged: [0.05, 0.22, 0.14], skill: [0.08, 0.46, 0.16] } as const;

/** A breathing hero for menu screens; call the returned function every frame. */
export function livingUnit(scene: Phaser.Scene, x: number, y: number, prefix: string, h: number): { parts: Phaser.GameObjects.Mesh2D[]; tick: (t: number, dt: number) => void } {
  const puppet = new Puppet(scene, baseFrame(scene, prefix));
  const s = h / puppet.height;
  puppet.mesh.setPosition(x, y).setScale(s).setDepth(0);
  puppet.shadow.setPosition(x, y + 3).setScale(s).setDepth(0);
  const tick = (t: number, dt: number) => puppet.update({ dt, t, dir: 1, stride: 0, walk: 0, fly: false, vx: 60 + Math.sin(t * 0.7) * 50, swing: 0, lean: 0, squashX: 1, squashY: 1, shake: 0, energy: 1 });
  tick(0, 0);
  return { parts: [puppet.shadow, puppet.mesh], tick };
}

/** A static unit picture scaled to fit a box, feet at (x, y). For menus. */
export function fitUnit(scene: Phaser.Scene, x: number, y: number, prefix: string, w: number, h: number): Phaser.GameObjects.Image {
  const img = scene.add.image(x, y, 'units', baseFrame(scene, prefix));
  return img.setScale(Math.min(w / img.width, h / img.height));
}

/** The resting frame doubles as the size reference for every other pose. */
function baseFrame(scene: Phaser.Scene, prefix: string): string {
  const tex = scene.textures.get('units');
  return [`${prefix}-idle`, `${prefix}-move`, prefix].find((f) => tex.has(f))!;
}

const blend = (a: number, b: number) => {
  const ch = (s: number) => Math.round((((a >> s) & 255) * ((b >> s) & 255)) / 255) << s;
  return ch(16) | ch(8) | ch(0);
};

export interface ViewHooks {
  /** a foot touched the ground */
  step(x: number, y: number, weight: number): void;
  /** the moment a wind-up becomes a blow */
  strike(v: UnitView, pose: 'attack' | 'skill'): void;
}

export class UnitView {
  readonly puppet: Puppet;
  readonly bar: Bar;
  x = 0;
  y = 0;
  /** height of the body's middle above the lane, for aiming effects */
  mid = 80;
  scale = 1;
  width = 100;
  height = 100;
  gone = false;
  /** colour of the stage's light, multiplied into the paint */
  light = 0xffffff;

  private bubble: Phaser.GameObjects.Image;
  private aura: Phaser.GameObjects.Image | null = null;
  private base: string;
  private unitScale: number;
  private action: { pose: 'attack' | 'skill'; t: number; times: readonly [number, number, number] } | null = null;
  private hurtT = 0;
  private hurtCd = 0;
  private flashT = 0;
  /** decaying push-back after a hit */
  private recoil = 0;
  private settle = 0;
  private clock = Math.random() * 10;
  private age = 0;
  private stride = Math.random() * 6;
  private walk = 0;
  private vx = 0;
  private lastX: number | null = null;
  private fallT = 0;
  private from: { x: number; y: number } | null = null;
  /** overrides the drawn position (assassin's blink) */
  private blinkTo: { x: number; y: number; t: number } | null = null;
  private melee: boolean;
  private motion: Motion = { dt: 0, t: 0, dir: 1, stride: 0, walk: 0, fly: false, vx: 0, swing: 0, lean: 0, squashX: 1, squashY: 1, shake: 0, energy: 1 };

  constructor(private scene: Phaser.Scene, readonly unit: Ally | Mob, private prefix: string, private hooks: ViewHooks) {
    this.base = baseFrame(scene, prefix);
    const height = this.mob ? this.mob.def.height : this.ally?.hero ? HERO_HEIGHT : BEAR_HEIGHT;
    this.unitScale = height / scene.textures.getFrame('units', this.base)!.height;
    this.melee = this.mob ? !this.mob.def.sniper && !this.mob.def.breath : !this.ally?.hero || this.ally.hero.range < 300;
    this.puppet = new Puppet(scene, this.base);
    this.bubble = scene.add.image(0, 0, 'bubble').setTint(0x9fd8ff).setVisible(false);
    const w = this.mob ? Phaser.Math.Clamp(50 + this.mob.def.hp / 14, 60, 130) : 92;
    this.bar = new Bar(scene, 0, 0, w, 11, this.mob ? 0xf0503c : 0x67d84a).setVisible(false);
    if (this.mob?.boss) this.aura = scene.add.image(0, 0, 'glow').setTint(0xff2a14).setBlendMode(Phaser.BlendModes.ADD);
    this.update(0);
  }

  get mob(): Mob | null {
    return 'def' in this.unit ? this.unit : null;
  }

  get ally(): Ally | null {
    return 'hero' in this.unit ? this.unit : null;
  }

  setPose(pose: 'attack' | 'skill'): void {
    const heavy = this.mob ? this.mob.def.hp > 600 : false;
    this.action = { pose, t: 0, times: pose === 'skill' ? SWING.skill : !this.melee ? SWING.ranged : heavy ? SWING.heavy : SWING.melee };
  }

  hit(strong: boolean): void {
    this.flashT = 0.07;
    this.recoil = Math.max(this.recoil, strong ? 1 : 0.45);
    if (strong && this.hurtCd <= 0 && !this.action) {
      this.hurtT = 0.22;
      this.hurtCd = 0.8;
    }
  }

  startWalk(): void {
    this.from = { x: this.x, y: this.y };
  }

  blink(x: number, y: number): void {
    this.blinkTo = { x, y, t: 0.5 };
    this.setPose('skill');
    this.action!.t = SWING.skill[0]; // arrives mid-stab
  }

  private has(pose: string): boolean {
    return this.scene.textures.get('units').has(`${this.prefix}-${pose}`);
  }

  update(dt: number): void {
    const { unit, mob, ally, puppet, motion: m } = this;
    const dir = mob ? -1 : 1;
    const held = !!mob && (mob.rooted > 0 || mob.stun > 0);
    const down = !!ally && ally.dead;
    const pace = mob && mob.slowT > 0 ? 0.6 : 1;
    this.clock += held || down ? 0 : dt * pace;
    this.age += dt;
    this.hurtCd -= dt;
    this.hurtT -= dt;
    this.flashT -= dt;
    this.recoil *= Math.exp(-dt * 9);
    this.settle *= Math.exp(-dt * 11);

    // ---- where it stands
    const lane = LANES[unit.lane];
    let { y, scale } = lane;
    if (mob && mob.shiftT > 0) {
      const k = Ease.Sine.InOut(Battle.shiftProgress(mob));
      y = Phaser.Math.Linear(LANES[mob.fromLane].y, y, k);
      scale = Phaser.Math.Linear(LANES[mob.fromLane].scale, scale, k);
    }
    if (mob && !mob.boss) y += ((unit.id * 7) % 17) - 8;
    let x = unit.x;
    let hop = 0;
    let dash = 0;
    if (ally && ally.moving > 0 && this.from) {
      const k = Ease.Sine.InOut(1 - ally.moving / MOVE_TIME);
      x = Phaser.Math.Linear(this.from.x, x, k);
      y = Phaser.Math.Linear(this.from.y, y, k);
      hop = Math.sin(k * Math.PI) * 46;
      dash = Math.sin(k * Math.PI) * Math.sign(unit.x - this.from.x);
      if (ally.moving - dt <= 0) this.settle = 1;
    }
    if (this.blinkTo && (this.blinkTo.t -= dt) > 0) ({ x, y } = this.blinkTo);
    else this.blinkTo = null;
    Object.assign(this, { x, y, scale });

    // ---- travel drives the legs: feet cover the ground they pass
    const s = this.unitScale * scale;
    const moved = this.lastX === null ? 0 : x - this.lastX;
    this.lastX = x;
    const raw = dt > 0 ? moved / dt / s : 0;
    this.vx += (Phaser.Math.Clamp(raw, -900, 900) - this.vx) * Math.min(1, dt * 12);
    const fly = mob?.def.fly ?? false;
    const slime = mob?.def.id === 'slime';
    const walking = !!mob && !held && !fly && Math.abs(raw) > 4;
    this.walk += ((walking ? 1 : 0) - this.walk) * Math.min(1, dt * 10);
    if (walking) {
      const before = Math.floor(this.stride / Math.PI);
      this.stride += (Math.abs(moved) / s / (puppet.height * (slime ? 0.5 : 0.32))) * Math.PI * 2;
      if (Math.floor(this.stride / Math.PI) !== before && (!slime || before % 2 === 0)) this.hooks.step(x + (before % 2 ? 24 : -20) * scale, y, mob.def.height / 190);
    }

    // ---- action timeline
    let frame = this.base;
    let swing = 0;
    let lean = -this.recoil * 0.13 + dash * 0.16;
    let ox = -dir * this.recoil * 9;
    let oy = -hop;
    let sqx = 1 + this.settle * 0.09;
    let sqy = 1 - this.settle * 0.1;
    const a = this.action;
    if (a) {
      const primed = a.t < a.times[0];
      a.t += dt;
      if (primed && a.t >= a.times[0]) this.hooks.strike(this, a.pose);
      const [wind, strike, rest] = a.times;
      const own = this.has(a.pose) ? a.pose : this.has('attack') ? 'attack' : null;
      if (a.t < wind) {
        swing = -Ease.Quadratic.Out(a.t / wind);
        lean -= 0.07 * -swing;
        ox += dir * swing * (this.melee ? 12 : 4) * scale;
      } else if (a.t < wind + strike) {
        const k = (a.t - wind) / strike;
        const snap = Math.exp(-k * 5) * Math.cos(k * 9); // overshoot, then hold
        if (own) frame = `${this.prefix}-${own}`;
        else swing = Ease.Quartic.Out(k);
        // never freeze in the strike pose: keep sinking into it
        lean += (this.melee ? 0.03 + k * 0.07 + snap * 0.16 : -0.05 * (1 - k) - snap * 0.12) * (own ? 1 : 1.5);
        sqy *= 1 - k * 0.03;
        sqx *= 1 + snap * (this.melee ? 0.09 : -0.04);
        sqy *= 1 - snap * (this.melee ? 0.05 : -0.02);
        ox += dir * (this.melee ? 34 * (1 - (1 - Math.min(1, k * 4)) ** 2) * (1 - k * 0.35) : -12 * Math.exp(-k * 4)) * scale;
      } else if (a.t < wind + strike + rest) {
        const k = (a.t - wind - strike) / rest;
        swing = own ? -0.35 * (1 - k) : 1 - k;
        ox += dir * (this.melee ? 22 : 0) * (1 - Ease.Sine.InOut(k)) * scale;
      } else {
        this.action = null;
        this.settle = Math.max(this.settle, 0.35);
      }
    } else if (this.hurtT > 0 && this.has('hurt')) frame = `${this.prefix}-hurt`;

    if (fly) {
      oy -= FLY_HEIGHT * scale;
      lean += this.walk * 0.03;
    } else if (slime) {
      // hop: crouch, stretch through the air, splat
      const k = (this.stride % (Math.PI * 2)) / (Math.PI * 2);
      const air = Math.sin(Math.min(1, k / 0.62) * Math.PI) * this.walk;
      const splat = k > 0.62 ? Math.sin(((k - 0.62) / 0.38) * Math.PI) * this.walk : 0;
      oy -= air * 30 * scale;
      const wobble = Math.sin(this.clock * 5) * 0.03;
      sqx *= 1 - air * 0.13 + splat * 0.17 + wobble;
      sqy *= 1 + air * 0.16 - splat * 0.2 - wobble;
      lean += Math.cos(k * Math.PI * 2) * 0.05 * this.walk;
    }
    const windup = !!mob?.boss && mob.boss.windup > 0;
    if (windup) {
      swing = -1;
      oy -= 8;
      sqx *= 1.05;
      sqy *= 1.05;
    }

    // ---- falling down and standing up again
    this.fallT = Phaser.Math.Clamp(this.fallT + (down ? dt : -dt) * 3.2, 0, 1);
    const fall = down ? Ease.Bounce.Out(this.fallT) : Ease.Quadratic.In(this.fallT);
    if (fall > 0 && this.has('hurt')) frame = `${this.prefix}-hurt`;

    Object.assign(m, {
      dt, t: this.clock, dir, stride: this.stride, walk: this.walk, fly, vx: this.vx, swing, lean, squashX: sqx, squashY: sqy,
      shake: windup ? 0.7 : held ? 0.25 : 0, energy: down ? 0 : held ? 0.15 : 1,
    });
    puppet.setFrame(frame);
    puppet.update(m);

    const grow = mob ? Ease.Cubic.Out(Math.min(1, this.age / 0.45)) : 1;
    const { mesh, shadow } = puppet;
    mesh.setPosition(x + ox - fall * 34 * dir, y + oy - fall * 10).setScale(s * (0.6 + 0.4 * grow), s * (0.6 + 0.4 * grow)).setRotation(-dir * fall * 1.35).setDepth(100 + y).setAlpha(down ? 0.8 : grow);
    shadow.setPosition(x + ox * 0.8 + (fly ? 30 : 0), y + 3).setScale(s, s * (fly ? 0.75 : 1)).setAlpha((fly ? 0.2 : 0.34) * grow * (1 - fall * 0.7));
    this.width = puppet.width * s;
    this.height = puppet.height * s;
    this.mid = this.height * 0.48 - oy;

    // ---- condition
    let tint = this.light;
    if (down) tint = blend(tint, 0x7c84a0);
    else if (mob && mob.rooted > 0) tint = blend(tint, 0xa8d890);
    else if (mob && mob.slowT > 0) tint = blend(tint, 0xa9ccff);
    else if (mob?.boss?.enraged || windup) tint = blend(tint, 0xffb0a0);
    if (this.flashT > 0) mesh.setTint(0x40382a).setTintMode(ADD);
    else mesh.setTint(tint).setTintMode(MULTIPLY);

    const shield = unit.shield > 0 && !down;
    this.bubble.setVisible(shield);
    if (shield) {
      const d = this.height * 1.2;
      this.bubble.setPosition(x, y - this.mid).setDisplaySize(d, d).setDepth(101 + y).setAlpha(0.65 + Math.sin(this.clock * 4) * 0.12);
    }
    if (mob?.boss && this.aura) {
      const rage = mob.boss.enraged;
      const beat = Math.sin(this.clock * (rage ? 9 : 2.5));
      this.aura.setPosition(x, y - this.mid).setDepth(99 + y).setDisplaySize(rage ? 560 + beat * 40 : 460, rage ? 660 : 560).setAlpha(rage ? 0.8 : 0.4 + beat * 0.06);
    } else {
      this.bar.setPosition(x, y + oy - this.height - 12).setDepth(3000 + y).setVisible(!down && unit.hp < unit.maxHp);
      this.bar.set(unit.hp / unit.maxHp, mob ? undefined : unit.hp / unit.maxHp < 0.35 ? 0xf0a030 : 0x67d84a);
    }
  }

  /** hand the body over for a death animation and drop everything else */
  release(): Phaser.GameObjects.Mesh2D {
    this.gone = true;
    this.puppet.shadow.destroy();
    this.bubble.destroy();
    this.aura?.destroy();
    this.bar.destroy();
    return this.puppet.mesh;
  }

  destroy(): void {
    this.release().destroy();
  }
}
