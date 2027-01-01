import type { HeroId } from '../data/heroes';
import type { StageDef } from '../data/stages';
import { Battle, defaultSlots } from './battle';

export interface BotResult {
  won: boolean;
  wave: number;
  gate: number;
  stars: number;
  gold: number;
  time: number;
  downs: number;
}

export interface BotOptions {
  /** seconds between decisions: a thumb on a phone, not a script */
  reaction?: number;
  skills?: boolean;
  seed?: number;
}

/** Plays a stage the way a casual player would. Used for balance checks. */
export function autoplay(stage: StageDef, party: HeroId[], level: number, o: BotOptions = {}): BotResult {
  const slots = defaultSlots(party);
  const b = new Battle(stage, party.map((hero, i) => ({ hero, level, slot: slots[i] })), o.seed ?? 1);
  b.start();
  const dt = 1 / 30;
  let think = 0;
  let downs = 0;
  while (b.phase !== 'won' && b.phase !== 'lost' && b.time < 900) {
    b.step(dt);
    downs += b.events.filter((e) => e.t === 'down').length;
    b.events.length = 0;
    think -= dt;
    if (think > 0 || o.skills === false) continue;
    think = o.reaction ?? 1;
    const hurt = b.heroes.filter((h) => h.dead || h.hp < h.maxHp * 0.6).length;
    const windup = b.mobs.some((m) => (m.boss?.windup ?? 0) > 0);
    const ready = b.heroes.filter((h) => b.skillReady(h));
    const next = ready.find((h) => h.hero!.id !== 'priestess' || hurt > 0);
    if (next && b.castSkill(next.id)) continue;
    const crowd = b.mobs.reduce((s, m) => s + Math.min(6, 1 + m.maxHp / 400), 0);
    if (b.ult >= 100 && (crowd >= 7 || windup)) {
      const caster = b.heroes.filter((h) => !h.dead).sort((p, q) => q.hero!.atk - p.hero!.atk)[0];
      if (caster) b.castUlt(caster.id);
    }
  }
  return { won: b.phase === 'won', wave: b.wave + 1, gate: b.gate, stars: b.stars, gold: b.gold, time: Math.round(b.time), downs };
}
