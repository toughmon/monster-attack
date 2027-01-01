/**
 * Headless battle rules. No rendering, no wall clock, seeded randomness:
 * the same inputs always give the same fight, so balance is testable.
 * The scene reads `allies`/`mobs` each frame and drains `events` for effects.
 */
import { LANES, SLOTS } from '../data/field';
import { HEROES, levelScale, type AttackKind, type HeroDef, type HeroId } from '../data/heroes';
import { MONSTERS, THREATS, type MonsterDef, type MonsterId, type Threat } from '../data/monsters';
import type { StageDef } from '../data/stages';

export const GATE_MAX = 20;
export const MOVE_TIME = 0.45;
const MOVE_COOLDOWN = 3;
const REVIVE_TIME = 14;
const REST_TIME = 4;
const LANE_SHIFT_TIME = 0.6;
/** snipers keep creeping forward to this distance, so they can't out-range a party forever */
const SNIPER_MIN = 300;
/** a monster alive this long stops fighting heroes and runs for the gate: no endless battles */
const PATIENCE = 75;
/** heroes ignore monsters still inside the portal */
const SIGHT_X = 1690;
/** the gate crystal zaps whatever is clawing at the gate, so nothing is unkillable */
const CRYSTAL = { damage: 170, every: 1.8 };

export type Pose = 'attack' | 'skill';

export type BattleEvent =
  | { t: 'pose'; id: number; pose: Pose }
  | { t: 'shot'; kind: AttackKind | 'dark' | 'soul' | 'flame' | 'big-fire'; fromId: number; toId: number; dur: number }
  | { t: 'hit'; id: number; amount: number; weak: boolean; kind: 'hero' | 'mob' | 'heal' | 'shield'; x: number; lane: number; fly: boolean; quiet?: boolean }
  | { t: 'blast'; fx: 'fire' | 'cannon' | 'whirl' | 'buckshot' | 'meteor' | 'holy-sword' | 'giant-shell'; x: number; lane: number; r: number }
  | { t: 'incoming'; fx: 'meteor' | 'holy-sword' | 'giant-shell'; x: number; lane: number; dur: number }
  | { t: 'pierce'; lane: number; x: number }
  | { t: 'blink'; id: number; toId: number }
  | { t: 'slash'; id: number }
  | { t: 'rain'; dur: number }
  | { t: 'roots'; id: number; dur: number }
  | { t: 'buff'; fx: 'shield' | 'heal' | 'sanctuary' | 'revive'; id: number }
  | { t: 'summon'; id: number }
  | { t: 'spawn'; id: number }
  | { t: 'die'; id: number; gold: number }
  | { t: 'down'; id: number }
  | { t: 'revive'; id: number }
  | { t: 'zap'; id: number }
  | { t: 'gate'; damage: number; lane: number; blocked: boolean }
  | { t: 'wave'; index: number }
  | { t: 'ult'; hero: HeroId; id: number }
  | { t: 'boss'; what: 'windup' | 'slam' | 'stagger' | 'enrage'; id: number }
  | { t: 'end'; won: boolean };

interface Body {
  id: number;
  lane: number;
  x: number;
  hp: number;
  maxHp: number;
  atk: number;
  cd: number;
  shield: number;
  stun: number;
  dead: boolean;
}

export interface Ally extends Body {
  hero: HeroDef | null; // null = druid's bear
  slot: number;
  level: number;
  gauge: number;
  /** seconds until a fallen hero stands up again */
  reviveIn: number;
  moving: number;
  moveCd: number;
  shieldT: number;
  /** bear lifetime */
  life: number;
}

export interface Mob extends Body {
  def: MonsterDef;
  /** lane it is coming from while swapping lanes */
  fromLane: number;
  shiftT: number;
  shiftCd: number;
  shifts: number;
  maxShield: number;
  slowT: number;
  slow: number;
  rooted: number;
  armorBreak: number;
  summonCd: number;
  charging: boolean;
  charged: boolean;
  atGate: boolean;
  age: number;
  /** resting distance jitter so crowds don't stack on one pixel */
  spread: number;
  boss: { windup: number; next: number; taken: number; need: number; enraged: boolean } | null;
}

export interface PartyMember {
  hero: HeroId;
  level: number;
  slot: number;
}

export type Phase = 'ready' | 'rest' | 'fight' | 'won' | 'lost';

export function defaultSlots(party: HeroId[]): number[] {
  const front = [3, 5, 1];
  const back = [2, 0, 4];
  const taken = new Set<number>();
  return party.map((id) => {
    const pref = HEROES[id].row === 'front' ? [...front, ...back] : [...back, ...front];
    const slot = pref.find((s) => !taken.has(s))!;
    taken.add(slot);
    return slot;
  });
}

export class Battle {
  time = 0;
  phase: Phase = 'ready';
  allies: Ally[] = [];
  mobs: Mob[] = [];
  events: BattleEvent[] = [];
  gate = GATE_MAX;
  gold = 0;
  wave = -1;
  rest = 0;
  ult = 0;
  /** seconds of invulnerability left from 빛의 성역 */
  sanctuary = 0;
  /** seconds left of 부활의 빛's attack bonus */
  power = 0;
  kills = 0;

  private nextId = 1;
  private crystalCd = 0;
  private crystalDamage: number;
  private seed: number;
  private queue: { at: number; id: MonsterId; lane: number }[] = [];
  private later: { at: number; run: () => void }[] = [];

  constructor(readonly stage: StageDef, party: PartyMember[], seed = 1) {
    this.seed = seed >>> 0;
    this.crystalDamage = CRYSTAL.damage * levelScale(party.reduce((s, p) => s + p.level, 0) / party.length);
    for (const p of party) {
      const def = HEROES[p.hero];
      const k = levelScale(p.level);
      this.allies.push({
        ...this.body(SLOTS[p.slot].lane, SLOTS[p.slot].x, def.hp * k, def.atk * k),
        hero: def, slot: p.slot, level: p.level, gauge: 30, reviveIn: 0, moving: 0, moveCd: 0, shieldT: 0, life: Infinity,
      });
    }
  }

  get heroes(): Ally[] {
    return this.allies.filter((a) => a.hero);
  }

  get waves(): number {
    return this.stage.waves.length;
  }

  /** monsters of the current wave that are still alive or on their way */
  get remaining(): number {
    return this.queue.length + this.mobs.length;
  }

  // ------------------------------------------------------------- commands

  start(): void {
    if (this.phase !== 'ready') return;
    this.phase = 'rest';
    this.rest = 1.5;
  }

  /** Threat colour per lane for the next (or current) wave; null = lane is quiet. */
  forecast(): (Threat | null)[] {
    const idx = this.phase === 'fight' ? this.wave : this.wave + 1;
    const groups = this.stage.waves[idx] ?? [];
    return LANES.map((_, lane) => {
      const t = groups.filter((g) => g.lane === lane).map((g) => MONSTERS[g.id].threat);
      return t.length ? t.reduce((a, b) => (THREATS[b].rank > THREATS[a].rank ? b : a)) : null;
    });
  }

  canMove(a: Ally): boolean {
    return !!a.hero && !a.dead && a.moving <= 0 && (a.moveCd <= 0 || this.phase === 'ready');
  }

  /** Move a hero to a slot, swapping with whoever stands there. */
  moveHero(id: number, slot: number): boolean {
    const a = this.allies.find((h) => h.id === id);
    if (!a || a.slot === slot || !this.canMove(a)) return false;
    const other = this.heroes.find((h) => h.slot === slot);
    if (other && !other.dead && !this.canMove(other)) return false;
    const from = a.slot;
    this.place(a, slot);
    if (other) this.place(other, from);
    return true;
  }

  private place(a: Ally, slot: number): void {
    a.slot = slot;
    a.lane = SLOTS[slot].lane;
    a.x = SLOTS[slot].x;
    a.moving = MOVE_TIME;
    a.moveCd = MOVE_COOLDOWN;
  }

  skillReady(a: Ally): boolean {
    return !!a.hero && !a.dead && a.gauge >= 100 && a.moving <= 0 && this.phase === 'fight';
  }

  /** false when the gauge isn't full or the skill would hit nothing. */
  castSkill(id: number): boolean {
    const a = this.allies.find((h) => h.id === id);
    if (!a || !this.skillReady(a) || !this.runSkill(a)) return false;
    a.gauge = 0;
    a.cd = Math.max(a.cd, 0.6);
    this.events.push({ t: 'pose', id: a.id, pose: 'skill' });
    return true;
  }

  ultReady(a: Ally | undefined): boolean {
    return !!a?.hero && !a.dead && this.ult >= 100 && this.phase === 'fight';
  }

  castUlt(id: number): boolean {
    const a = this.allies.find((h) => h.id === id);
    if (!a || !this.ultReady(a)) return false;
    if (!this.visible().length && a.hero!.id !== 'priestess') return false;
    this.ult = 0;
    a.cd = Math.max(a.cd, 1);
    this.events.push({ t: 'ult', hero: a.hero!.id, id: a.id }, { t: 'pose', id: a.id, pose: 'skill' });
    this.runUlt(a);
    return true;
  }

  // ----------------------------------------------------------------- loop

  step(dt: number): void {
    if (this.phase === 'won' || this.phase === 'lost') return;
    for (const a of this.allies) {
      a.moving = Math.max(0, a.moving - dt);
      a.moveCd = Math.max(0, a.moveCd - dt);
    }
    if (this.phase === 'ready') return;
    this.time += dt;
    this.sanctuary = Math.max(0, this.sanctuary - dt);
    this.power = Math.max(0, this.power - dt);

    if (this.phase === 'rest') {
      this.rest -= dt;
      if (this.rest <= 0) this.beginWave();
    } else {
      this.ult = Math.min(100, this.ult + dt * 1.1);
    }

    while (this.queue.length && this.queue[0].at <= this.time) {
      const q = this.queue.shift()!;
      this.spawn(q.id, q.lane);
    }
    if (this.later.length) {
      const due = this.later.filter((l) => l.at <= this.time);
      if (due.length) {
        this.later = this.later.filter((l) => l.at > this.time);
        for (const l of due) l.run();
      }
    }
    this.stepCrystal(dt);
    for (const a of this.allies) this.stepAlly(a, dt);
    for (const m of this.mobs) this.stepMob(m, dt);
    this.allies = this.allies.filter((a) => a.hero || !a.dead);
    this.mobs = this.mobs.filter((m) => !m.dead);

    if (this.gate <= 0) return this.finish(false);
    if (this.phase === 'fight' && !this.queue.length && !this.mobs.length) {
      if (this.wave + 1 >= this.waves) return this.finish(true);
      this.phase = 'rest';
      this.rest = REST_TIME;
    }
  }

  private finish(won: boolean): void {
    this.phase = won ? 'won' : 'lost';
    this.events.push({ t: 'end', won });
  }

  /** 3 = almost untouched, 2 = at least half the hearts, 1 = survived */
  get stars(): number {
    return this.phase !== 'won' ? 0 : this.gate >= GATE_MAX - 2 ? 3 : this.gate >= GATE_MAX / 2 ? 2 : 1;
  }

  private beginWave(): void {
    this.wave++;
    this.phase = 'fight';
    this.events.push({ t: 'wave', index: this.wave });
    for (const g of this.stage.waves[this.wave])
      for (let i = 0; i < g.count; i++) this.queue.push({ at: this.time + g.at + i * g.gap, id: g.id, lane: g.lane });
    this.queue.sort((a, b) => a.at - b.at);
  }

  private stepCrystal(dt: number): void {
    if ((this.crystalCd -= dt) > 0) return;
    const m = this.mobs.filter((q) => q.atGate && !q.dead).sort((p, q) => p.hp - q.hp)[0];
    if (!m) return;
    this.crystalCd = CRYSTAL.every;
    this.events.push({ t: 'zap', id: m.id });
    this.hurtMob(m, null, this.crystalDamage, true);
  }

  // --------------------------------------------------------------- allies

  private stepAlly(a: Ally, dt: number): void {
    if (a.dead) {
      a.reviveIn -= dt;
      if (a.hero && a.reviveIn <= 0) this.revive(a, 0.5);
      return;
    }
    a.life -= dt;
    if (!a.hero && a.life <= 0) {
      a.dead = true;
      this.events.push({ t: 'down', id: a.id });
      return;
    }
    if (a.shieldT > 0 && (a.shieldT -= dt) <= 0) a.shield = 0;
    a.cd -= dt;
    if (a.hero && this.phase === 'fight') a.gauge = Math.min(100, a.gauge + (dt * 100) / a.hero.skill.cooldown);
    if (a.stun > 0) {
      a.stun -= dt;
      return;
    }
    if (a.cd > 0 || a.moving > 0) return;
    if (a.hero) this.heroAttack(a, a.hero);
    else this.bearAttack(a);
  }

  private heroAttack(a: Ally, def: HeroDef): void {
    if (def.attack === 'holy') {
      const hurt = this.allies.filter((h) => !h.dead && h.hp < h.maxHp * 0.92).sort((p, q) => p.hp / p.maxHp - q.hp / q.maxHp)[0];
      if (hurt) {
        a.cd = def.interval;
        this.events.push({ t: 'pose', id: a.id, pose: 'attack' });
        this.shoot('holy', a, hurt, 1100, () => this.heal(hurt, a.atk * 1.7));
        return;
      }
    }
    const target = this.pickTarget(a, def);
    if (!target) return;
    a.cd = def.interval;
    this.events.push({ t: 'pose', id: a.id, pose: 'attack' });
    switch (def.attack) {
      case 'slash': {
        const near = this.visible().filter((m) => m.lane === a.lane && !m.def.fly && Math.abs(m.x - a.x) <= def.range);
        near.sort((p, q) => Math.abs(p.x - a.x) - Math.abs(q.x - a.x));
        this.after(0.14, () => near.slice(0, 2).forEach((m) => this.hurtMob(m, a, a.atk)));
        break;
      }
      case 'bash':
      case 'stab':
        this.after(0.12, () => this.hurtMob(target, a, a.atk * (def.attack === 'stab' && this.rnd() < 0.2 ? 2 : 1)));
        break;
      case 'fire':
        this.shoot('fire', a, target, 900, () => this.splash(a, target.x, target.lane, 120, a.atk, { fx: 'fire' }));
        break;
      case 'cannon':
        this.shoot('cannon', a, target, 1000, () => this.splash(a, target.x, target.lane, 110, a.atk, { fx: 'cannon', pierce: true, ground: true }));
        break;
      case 'vine':
        this.after(0.2, () => {
          this.hurtMob(target, a, a.atk);
          this.slowMob(target, 0.65, 2);
        });
        break;
      default:
        this.shoot(def.attack, a, target, def.attack === 'arrow' ? 1700 : 1000, () => this.hurtMob(target, a, a.atk));
    }
  }

  private pickTarget(a: Ally, def: HeroDef): Mob | undefined {
    let best: Mob | undefined;
    let bestScore = Infinity;
    for (const m of this.visible()) {
      const dl = Math.abs(m.lane - a.lane);
      if (dl > def.laneReach || Math.abs(m.x - a.x) > def.range || (m.def.fly && !def.hitsAir)) continue;
      // closest to the gate first, own lane and favourable match-ups preferred
      const score = m.x - LANES[m.lane].gateX + dl * 160 - ((m.def.weakTo[def.id] ?? 1) - 1) * 320;
      if (score < bestScore) [best, bestScore] = [m, score];
    }
    return best;
  }

  private bearAttack(a: Ally): void {
    const m = this.visible().filter((q) => q.lane === a.lane && !q.def.fly && Math.abs(q.x - a.x) < 190).sort((p, q) => p.x - q.x)[0];
    if (!m) return;
    a.cd = 1.1;
    this.events.push({ t: 'pose', id: a.id, pose: 'attack' });
    this.after(0.15, () => this.hurtMob(m, a, a.atk));
  }

  private runSkill(a: Ally): boolean {
    const mobs = this.visible();
    const id = a.hero!.id;
    if (!mobs.length && id !== 'priestess' && id !== 'paladin') return false;
    switch (id) {
      case 'swordsman': {
        const hit = mobs.filter((m) => !m.def.fly && Math.abs(m.lane - a.lane) <= 1 && Math.abs(m.x - a.x) < 290);
        if (!hit.length) return false;
        this.events.push({ t: 'blast', fx: 'whirl', x: a.x, lane: a.lane, r: 290 });
        this.after(0.15, () => hit.forEach((m) => (this.hurtMob(m, a, a.atk * 3.6), this.push(m, 70))));
        return true;
      }
      case 'paladin':
        for (const h of this.living()) {
          h.shield = Math.max(h.shield, a.maxHp * 0.22);
          h.shieldT = 8;
          this.events.push({ t: 'buff', fx: 'shield', id: h.id });
        }
        return true;
      case 'mage': {
        const c = this.densest(220)!;
        this.shoot('big-fire', a, c, 1000, () => this.splash(a, c.x, c.lane, 220, a.atk * 4.2, { fx: 'fire' }));
        return true;
      }
      case 'elf-archer': {
        const weight = LANES.map((_, l) => mobs.filter((m) => m.lane === l && m.x > a.x - 60).reduce((s, m) => s + 1 + (m.def.fly ? 0.8 : 0), 0));
        const lane = weight.indexOf(Math.max(...weight));
        if (!weight[lane]) return false;
        this.events.push({ t: 'pierce', lane, x: a.x });
        for (const m of mobs) if (m.lane === lane) this.after(Math.max(0, m.x - a.x) / 2200, () => this.hurtMob(m, a, a.atk * 6));
        return true;
      }
      case 'dwarf-cannoneer': {
        const hit = mobs.filter((m) => !m.def.fly && Math.abs(m.lane - a.lane) <= 1 && m.x > a.x - 40 && m.x < a.x + 620);
        if (!hit.length) return false;
        this.events.push({ t: 'blast', fx: 'buckshot', x: a.x, lane: a.lane, r: 620 });
        this.after(0.12, () => hit.forEach((m) => (this.hurtMob(m, a, a.atk * 2.4, true), this.push(m, 110))));
        return true;
      }
      case 'assassin': {
        const score = (m: Mob) => (m.def.weakTo.assassin ?? 1) * 1000 + Math.min(900, m.hp / 10) - m.x / 10;
        const m = [...mobs].sort((p, q) => score(q) - score(p))[0];
        this.events.push({ t: 'blink', id: a.id, toId: m.id });
        this.after(0.18, () => this.hurtMob(m, a, a.atk * 9));
        return true;
      }
      case 'priestess':
        if (this.living().every((h) => h.hp >= h.maxHp)) return false;
        for (const h of this.living()) {
          this.heal(h, h.maxHp * 0.18 + a.atk * 4);
          h.stun = 0;
          this.events.push({ t: 'buff', fx: 'heal', id: h.id });
        }
        return true;
      case 'druid': {
        const danger = LANES.map((l, i) => mobs.filter((m) => m.lane === i && !m.def.fly).reduce((s, m) => s + 1 + (1800 - (m.x - l.gateX)) / 900, 0));
        const lane = danger.indexOf(Math.max(...danger));
        for (const b of this.allies) if (!b.hero) b.life = 0;
        const bear: Ally = {
          ...this.body(lane, 960 - lane * 20, a.maxHp * 1.3, a.atk * 1.1),
          hero: null, slot: -1, level: a.level, gauge: 0, reviveIn: 0, moving: 0, moveCd: 0, shieldT: 0, life: 18,
        };
        this.allies.push(bear);
        this.events.push({ t: 'summon', id: bear.id });
        return true;
      }
    }
  }

  private runUlt(a: Ally): void {
    switch (a.hero!.id) {
      case 'swordsman': {
        const m = [...this.visible()].sort((p, q) => q.hp + q.shield - p.hp - p.shield)[0];
        this.events.push({ t: 'incoming', fx: 'holy-sword', x: m.x, lane: m.lane, dur: 0.45 });
        this.after(0.45, () => {
          this.events.push({ t: 'blast', fx: 'holy-sword', x: m.x, lane: m.lane, r: 260 });
          this.hurtMob(m, a, a.atk * 14, true);
          for (const o of this.visible()) if (o !== m && Math.abs(o.x - m.x) < 260) this.hurtMob(o, a, a.atk * 7);
        });
        break;
      }
      case 'paladin':
        this.sanctuary = 6;
        for (const h of this.living()) this.heal(h, h.maxHp * 0.25);
        this.events.push({ t: 'buff', fx: 'sanctuary', id: a.id });
        break;
      case 'mage': {
        const c = this.densest(420)!;
        const { x, lane } = c;
        this.events.push({ t: 'incoming', fx: 'meteor', x, lane, dur: 0.6 });
        this.after(0.6, () => this.splash(a, x, lane, 420, a.atk * 13, { fx: 'meteor', lanes: 2 }));
        break;
      }
      case 'elf-archer':
        this.events.push({ t: 'rain', dur: 2.4 });
        for (let i = 0; i < 8; i++) this.after(0.35 + i * 0.28, () => this.visible().forEach((m) => this.hurtMob(m, a, a.atk * 2.1, false, true)));
        break;
      case 'dwarf-cannoneer': {
        const c = [...this.visible()].filter((m) => !m.def.fly).sort((p, q) => q.hp - p.hp)[0] ?? this.visible()[0];
        const { x, lane } = c;
        this.events.push({ t: 'incoming', fx: 'giant-shell', x, lane, dur: 0.5 });
        this.after(0.5, () => {
          this.splash(a, x, lane, 320, a.atk * 7.5, { fx: 'giant-shell', pierce: true, lanes: 2, ground: true });
          for (const m of this.visible()) if (Math.abs(m.x - x) < 320) m.armorBreak = 8;
        });
        break;
      }
      case 'assassin':
        for (let i = 0; i < 14; i++)
          this.after(0.25 + i * 0.11, () => {
            const top = [...this.visible()].sort((p, q) => q.hp - p.hp).slice(0, 4);
            const m = i % 3 === 2 ? this.visible()[Math.floor(this.rnd() * this.visible().length)] : top[Math.floor(this.rnd() * top.length)];
            if (!m) return;
            this.events.push({ t: 'slash', id: m.id });
            this.hurtMob(m, a, a.atk * 2.4, true);
          });
        break;
      case 'priestess':
        for (const h of this.heroes) {
          if (h.dead) this.revive(h, 1);
          this.heal(h, h.maxHp);
        }
        this.power = 10;
        this.events.push({ t: 'buff', fx: 'revive', id: a.id });
        break;
      case 'druid':
        for (const m of this.visible()) {
          m.rooted = m.def.threat === 'boss' ? 2 : 4.5;
          m.charging = false;
          this.events.push({ t: 'roots', id: m.id, dur: m.rooted });
          this.hurtMob(m, a, a.atk * 5);
          this.slowMob(m, 0.6, 8);
        }
    }
  }

  // -------------------------------------------------------------- monsters

  private spawn(id: MonsterId, lane: number, x = LANES[lane].spawnX + 40): Mob {
    const def = MONSTERS[id];
    const hp = def.hp * this.stage.power.hp;
    const shield = (def.shield ?? 0) * this.stage.power.hp;
    const m: Mob = {
      ...this.body(lane, x, hp, def.atk * this.stage.power.atk),
      def, shield, maxShield: shield, fromLane: lane, shiftT: 0, shiftCd: 1.5 + this.rnd() * 2, shifts: 0,
      slowT: 0, slow: 1, rooted: 0, armorBreak: 0, summonCd: def.summon ? 4 : Infinity, charging: false, charged: false,
      atGate: false, age: 0, spread: this.rnd() * 55,
      boss: id === 'boss' ? { windup: 0, next: 14, taken: 0, need: hp * 0.04, enraged: false } : null,
    };
    this.mobs.push(m);
    this.events.push({ t: 'spawn', id: m.id });
    return m;
  }

  private stepMob(m: Mob, dt: number): void {
    if (m.dead) return;
    m.cd -= dt;
    m.age += dt;
    m.armorBreak -= dt;
    m.shiftCd -= dt;
    m.shiftT = Math.max(0, m.shiftT - dt);
    if (m.slowT > 0 && (m.slowT -= dt) <= 0) m.slow = 1;
    if (m.stun > 0) return void (m.stun -= dt);
    if (m.rooted > 0) return void (m.rooted -= dt);
    if (m.boss && this.stepBoss(m, m.boss, dt)) return;

    const { def } = m;
    if (def.summon && m.x < 1500 && (m.summonCd -= dt) <= 0) {
      m.summonCd = def.summon.every;
      this.events.push({ t: 'pose', id: m.id, pose: 'attack' });
      for (let i = 0; i < def.summon.count; i++) this.spawn(def.summon.id, m.lane, m.x - 60 - i * 70);
    }

    const target = this.mobTarget(m);
    if (target) {
      m.charging = false;
      if (m.cd <= 0) this.mobAttack(m, target);
      else if (def.sniper && this.allies.every((a) => a.dead || m.x - a.x > SNIPER_MIN)) m.x -= def.speed * m.slow * 0.5 * dt;
      return;
    }
    const gateX = LANES[m.lane].gateX + m.spread * 0.6;
    if (m.x <= gateX) {
      m.atGate = true;
      if (m.cd <= 0) {
        m.cd = Math.max(2, def.interval * 1.4);
        this.events.push({ t: 'pose', id: m.id, pose: 'attack' });
        this.after(0.2, () => !m.dead && this.hitGate(def.gateDamage, m.lane));
      }
      return;
    }

    if (def.charge && !m.charged && !m.charging) {
      const ahead = this.blocker(m, 620);
      if (ahead) m.charging = true;
    }
    if (m.shiftT <= 0) this.maybeShift(m);
    const ice = this.stage.terrain;
    const terrain = ice && !def.fly && m.x > ice.x0 && m.x < ice.x1 ? ice.slow : 1;
    m.x -= def.speed * m.slow * terrain * (m.charging ? 4 : this.impatient(m) ? 2 : 1) * (m.boss?.enraged ? 1.5 : 1) * dt;
  }

  /** nearest living ally in front of the monster on its lane */
  private blocker(m: Mob, within: number): Ally | undefined {
    let best: Ally | undefined;
    for (const a of this.allies)
      if (!a.dead && a.moving <= 0 && a.lane === m.lane && a.x < m.x + 30 && m.x - a.x <= within && (!best || a.x > best.x)) best = a;
    return best;
  }

  private impatient(m: Mob): boolean {
    return m.age > PATIENCE && !m.boss;
  }

  private mobTarget(m: Mob): Ally | undefined {
    const { def } = m;
    if (def.rush || (def.fly && !def.breath) || this.impatient(m)) return undefined;
    if (def.sniper) {
      const near = this.allies.filter((a) => !a.dead && a.x < m.x + 30 && m.x - a.x <= def.reach);
      return near.sort((p, q) => p.hp / p.maxHp - q.hp / q.maxHp)[0];
    }
    const reach = def.reach + (def.breath ? 0 : m.spread);
    if (!def.sweep) return this.blocker(m, reach);
    return this.allies.filter((a) => !a.dead && a.moving <= 0 && Math.abs(a.lane - m.lane) <= 1 && a.x < m.x + 30 && m.x - a.x <= reach).sort((p, q) => q.x - p.x)[0];
  }

  private mobAttack(m: Mob, target: Ally): void {
    const { def } = m;
    m.cd = def.interval * (m.boss?.enraged ? 0.75 : 1);
    this.events.push({ t: 'pose', id: m.id, pose: 'attack' });
    const rage = m.boss?.enraged ? 1.35 : 1;
    if (def.sniper) {
      this.shoot(def.id === 'lich' ? 'soul' : 'dark', m, target, 620, () => this.hurtAlly(target, m.atk));
    } else if (def.breath) {
      this.events.push({ t: 'shot', kind: 'flame', fromId: m.id, toId: target.id, dur: 0.35 });
      this.after(0.3, () => this.living().filter((a) => a.lane === m.lane && a.x < m.x && m.x - a.x < def.reach + 220).forEach((a) => this.hurtAlly(a, m.atk)));
    } else if (def.sweep) {
      this.after(0.25, () => {
        if (m.dead) return;
        this.living().filter((a) => Math.abs(a.lane - m.lane) <= 1 && Math.abs(m.x - a.x) <= def.reach + m.spread + 60).slice(0, 3).forEach((a) => this.hurtAlly(a, m.atk * rage));
      });
    } else {
      const ram = def.charge && !m.charged;
      m.charged = true;
      this.after(0.18, () => {
        if (m.dead) return;
        this.hurtAlly(target, m.atk * (ram ? 2.5 : 1));
        if (ram && !target.dead && !this.sanctuary) target.stun = 1.2;
      });
    }
  }

  private maybeShift(m: Mob): void {
    if (!m.def.laneShift || m.shiftCd > 0 || m.shifts >= 3) return;
    const options = [m.lane - 1, m.lane + 1].filter((l) => l >= 0 && l <= 2);
    if (m.def.laneShift === 'dodge') {
      if (!this.blocker(m, 420)) return;
      const open = (l: number) => this.allies.filter((a) => !a.dead && a.lane === l && a.x < m.x).length;
      const here = open(m.lane);
      const best = options.sort((p, q) => open(p) - open(q))[0];
      if (open(best) >= here) return;
      this.shift(m, best);
    } else if (m.x > 700) this.shift(m, options[Math.floor(this.rnd() * options.length)]);
  }

  private shift(m: Mob, lane: number): void {
    m.fromLane = m.lane;
    m.lane = lane;
    m.shiftT = LANE_SHIFT_TIME;
    m.shiftCd = 3 + this.rnd() * 2;
    m.shifts++;
  }

  /** 0..1 progress of a lane swap, for drawing */
  static shiftProgress(m: Mob): number {
    return 1 - m.shiftT / LANE_SHIFT_TIME;
  }

  /** returns true while the boss is busy with a pattern */
  private stepBoss(m: Mob, b: NonNullable<Mob['boss']>, dt: number): boolean {
    if (b.windup > 0) {
      if (b.taken >= b.need) {
        b.windup = 0;
        m.stun = 3;
        this.events.push({ t: 'boss', what: 'stagger', id: m.id });
        return true;
      }
      if ((b.windup -= dt) <= 0) {
        this.events.push({ t: 'boss', what: 'slam', id: m.id });
        this.hitGate(b.enraged ? 4 : 3, 1);
        this.living().forEach((a) => this.hurtAlly(a, m.atk * 0.7));
      }
      return true;
    }
    if (m.x < 1560 && (b.next -= dt) <= 0) {
      b.next = b.enraged ? 11 : 15;
      b.windup = 3;
      b.taken = 0;
      this.events.push({ t: 'boss', what: 'windup', id: m.id });
      return true;
    }
    return false;
  }

  // --------------------------------------------------------------- effects

  private hitGate(damage: number, lane: number): void {
    const blocked = this.sanctuary > 0;
    if (!blocked) this.gate = Math.max(0, this.gate - damage);
    this.events.push({ t: 'gate', damage, lane, blocked });
  }

  private hurtMob(m: Mob, by: Ally | null, base: number, pierce = false, quiet = false): void {
    if (m.dead) return;
    const mult = by?.hero ? (m.def.weakTo[by.hero.id] ?? 1) : 1;
    const armor = pierce || m.armorBreak > 0 ? 0 : (m.def.armor ?? 0);
    let dmg = base * mult * (1 - armor) * (this.power > 0 ? 1.3 : 1) * (0.93 + this.rnd() * 0.14);
    this.events.push({ t: 'hit', id: m.id, amount: Math.round(dmg), weak: mult > 1.25, kind: 'mob', x: m.x, lane: m.lane, fly: !!m.def.fly, quiet });
    if (m.boss && m.boss.windup > 0) m.boss.taken += dmg;
    const soak = Math.min(m.shield, dmg);
    m.shield -= soak;
    dmg -= soak;
    m.hp -= dmg;
    if (m.boss && !m.boss.enraged && m.hp <= m.maxHp * 0.3) {
      m.boss.enraged = true;
      m.hp = Math.max(m.hp, m.maxHp * 0.25);
      m.stun = 1.4;
      m.boss.windup = 0;
      m.boss.next = 5;
      this.events.push({ t: 'boss', what: 'enrage', id: m.id });
    }
    if (m.hp <= 0) {
      m.dead = true;
      this.kills++;
      this.gold += m.def.gold;
      this.ult = Math.min(100, this.ult + 1 + m.def.hp / 260);
      this.events.push({ t: 'die', id: m.id, gold: m.def.gold });
    }
  }

  private hurtAlly(a: Ally, base: number): void {
    if (a.dead || this.sanctuary > 0) return;
    let dmg = base * (1 - (a.hero?.guard ?? 0.1)) * (0.93 + this.rnd() * 0.14);
    const soak = Math.min(a.shield, dmg);
    a.shield -= soak;
    dmg -= soak;
    a.hp -= dmg;
    this.events.push({ t: 'hit', id: a.id, amount: Math.round(dmg > 0 ? dmg : soak), weak: false, kind: dmg > 0 ? 'hero' : 'shield', x: a.x, lane: a.lane, fly: false });
    if (a.hp <= 0) {
      a.hp = 0;
      a.dead = true;
      a.shield = 0;
      a.stun = 0;
      a.reviveIn = REVIVE_TIME;
      this.events.push({ t: 'down', id: a.id });
    }
  }

  private heal(a: Ally, amount: number): void {
    if (a.dead) return;
    const gain = Math.min(amount, a.maxHp - a.hp);
    a.hp += gain;
    if (gain >= 1) this.events.push({ t: 'hit', id: a.id, amount: Math.round(gain), weak: false, kind: 'heal', x: a.x, lane: a.lane, fly: false });
  }

  private revive(a: Ally, fraction: number): void {
    a.dead = false;
    a.hp = a.maxHp * fraction;
    a.reviveIn = 0;
    a.cd = 0.5;
    this.events.push({ t: 'revive', id: a.id });
  }

  private splash(a: Ally, x: number, lane: number, r: number, dmg: number,
    o: { fx: 'fire' | 'cannon' | 'meteor' | 'giant-shell'; pierce?: boolean; lanes?: number; ground?: boolean }): void {
    this.events.push({ t: 'blast', fx: o.fx, x, lane, r });
    for (const m of this.visible())
      if (Math.abs(m.lane - lane) <= (o.lanes ?? (r > 150 ? 1 : 0)) && Math.abs(m.x - x) <= r && !(o.ground && m.def.fly)) this.hurtMob(m, a, dmg, o.pierce);
  }

  private slowMob(m: Mob, factor: number, t: number): void {
    m.slow = Math.min(m.slow, m.boss ? 0.8 : factor);
    m.slowT = Math.max(m.slowT, t);
  }

  private push(m: Mob, dx: number): void {
    if (m.boss) return;
    m.x = Math.min(LANES[m.lane].spawnX, m.x + dx / (1 + m.def.hp / 900));
    m.atGate = false;
  }

  /** monster with the most neighbours: the best centre for an area hit */
  private densest(r: number): Mob | undefined {
    let best: Mob | undefined;
    let bestN = -1;
    for (const m of this.visible()) {
      const n = this.visible().filter((o) => Math.abs(o.lane - m.lane) <= 1 && Math.abs(o.x - m.x) <= r).reduce((s, o) => s + Math.min(3, 1 + o.hp / 500), 0);
      if (n > bestN) [best, bestN] = [m, n];
    }
    return best;
  }

  private shoot(kind: Extract<BattleEvent, { t: 'shot' }>['kind'], from: Body, to: Body, speed: number, hit: () => void): void {
    const dur = Math.max(0.12, Math.hypot(to.x - from.x, LANES[to.lane].y - LANES[from.lane].y) / speed);
    this.events.push({ t: 'shot', kind, fromId: from.id, toId: to.id, dur });
    this.after(dur, hit);
  }

  private after(delay: number, run: () => void): void {
    this.later.push({ at: this.time + delay, run });
  }

  private visible(): Mob[] {
    return this.mobs.filter((m) => !m.dead && m.x < SIGHT_X);
  }

  private living(): Ally[] {
    return this.allies.filter((a) => !a.dead);
  }

  private body(lane: number, x: number, hp: number, atk: number): Body {
    return { id: this.nextId++, lane, x, hp, maxHp: hp, atk, cd: 0.3 + this.rnd() * 0.3, shield: 0, stun: 0, dead: false };
  }

  private rnd(): number {
    // mulberry32
    this.seed = (this.seed + 0x6d2b79f5) >>> 0;
    let t = this.seed;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
}
