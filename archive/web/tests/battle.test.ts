import { describe, expect, it } from 'vitest';
import { LANES, SLOTS } from '../src/data/field';
import { HERO_IDS, HEROES, type HeroId } from '../src/data/heroes';
import { MONSTERS } from '../src/data/monsters';
import { STAGES, type StageDef } from '../src/data/stages';
import { Battle, defaultSlots, type BattleEvent } from '../src/sim/battle';
import { autoplay } from '../src/sim/bot';

const DEFAULT: HeroId[] = ['swordsman', 'paladin', 'mage', 'elf-archer', 'priestess'];
const DT = 1 / 60;

const lab = (waves: StageDef['waves']): StageDef => ({ ...STAGES[0], terrain: undefined, power: { hp: 1, atk: 1 }, waves });

function fight(party: HeroId[], waves: StageDef['waves'], level = 1): Battle {
  const slots = defaultSlots(party);
  const b = new Battle(lab(waves), party.map((hero, i) => ({ hero, level, slot: slots[i] })), 7);
  b.start();
  return b;
}

/** steps until `done` or the time limit, returning everything that happened */
function run(b: Battle, seconds: number, done: (b: Battle) => boolean = () => false): BattleEvent[] {
  const log: BattleEvent[] = [];
  for (let t = 0; t < seconds && !done(b); t += DT) {
    b.step(DT);
    log.push(...b.events.splice(0));
  }
  return log;
}

describe('battle rules', () => {
  it('is deterministic for a given seed', () => {
    const play = () => autoplay(STAGES[1], DEFAULT, 3, { seed: 42 });
    expect(play()).toEqual(play());
  });

  it('puts heroes on distinct slots, melee in front', () => {
    for (const party of [DEFAULT, HERO_IDS.slice(3)]) {
      const slots = defaultSlots(party);
      expect(new Set(slots).size).toBe(party.length);
    }
    const [sword] = defaultSlots(['swordsman']);
    expect(sword % 2).toBe(1);
  });

  it('swaps two heroes when moving onto an occupied slot', () => {
    const b = fight(DEFAULT, [[]]);
    const [a, c] = b.heroes;
    const [sa, sc] = [a.slot, c.slot];
    expect(b.moveHero(a.id, sc)).toBe(true);
    expect([a.slot, c.slot]).toEqual([sc, sa]);
    expect(a.lane).toBe(SLOTS[sc].lane);
    expect(b.moveHero(a.id, sa)).toBe(false); // on cooldown
  });

  it('flyers ignore melee heroes but still get shot down by the crystal', () => {
    const b = fight(['swordsman'], [[{ id: 'harpy', lane: 1, count: 1, gap: 1, at: 0 }]]);
    const log = run(b, 60, (q) => q.phase === 'won');
    expect(b.phase).toBe('won');
    expect(log.some((e) => e.t === 'gate')).toBe(true);
    expect(log.some((e) => e.t === 'zap')).toBe(true);
  });

  it('goblins leave a blocked lane for an open one', () => {
    const b = fight(['paladin'], [[{ id: 'goblin', lane: 1, count: 1, gap: 1, at: 0 }]]);
    run(b, 30, (q) => q.mobs.some((m) => m.lane !== 1));
    expect(b.mobs[0].lane).not.toBe(1);
  });

  it('mimics walk straight past blockers', () => {
    const b = fight(['paladin'], [[{ id: 'mimic', lane: 1, count: 1, gap: 1, at: 0 }]]);
    const log = run(b, 40, (q) => q.gate < 20);
    expect(b.gate).toBeLessThan(20);
    expect(log.some((e) => e.t === 'hit' && e.kind === 'hero')).toBe(false);
  });

  it('armour only yields to piercing damage', () => {
    const hitBy = (hero: HeroId) => {
      const b = fight([hero], [[{ id: 'golem', lane: 1, count: 1, gap: 1, at: 0 }]]);
      const log = run(b, 60, (q) => q.events.length > 0 && q.mobs.some((m) => m.hp < m.maxHp));
      const hit = [...log, ...b.events].find((e) => e.t === 'hit' && e.kind === 'mob') as Extract<BattleEvent, { t: 'hit' }>;
      return hit.amount / HEROES[hero].atk;
    };
    expect(hitBy('elf-archer')).toBeLessThan(0.5);
    expect(hitBy('dwarf-cannoneer')).toBeGreaterThan(1.3);
  });

  it('sanctuary keeps the gate and the party unharmed', () => {
    const b = fight(['paladin'], [[{ id: 'mimic', lane: 1, count: 2, gap: 0.5, at: 0 }, { id: 'orc', lane: 1, count: 1, gap: 1, at: 0 }]]);
    run(b, 60, (q) => q.gate < 20);
    b.ult = 100;
    expect(b.castUlt(b.heroes[0].id)).toBe(true);
    const gate = b.gate;
    const log = run(b, 5.5);
    expect(b.gate).toBe(gate);
    expect(log.some((e) => e.t === 'hit' && e.kind === 'hero')).toBe(false);
  });

  it('fallen heroes return, and 부활의 빛 brings them back at once', () => {
    const b = fight(['priestess', 'swordsman'], [[{ id: 'slime', lane: 0, count: 1, gap: 1, at: 0 }]]);
    run(b, 2.5);
    const sword = b.heroes[1];
    Object.assign(sword, { dead: true, hp: 0, reviveIn: 14 });
    b.ult = 100;
    b.castUlt(b.heroes[0].id);
    expect(sword.dead).toBe(false);
    expect(sword.hp).toBe(sword.maxHp);
    Object.assign(sword, { dead: true, hp: 0, reviveIn: 3 });
    run(b, 3.2, () => !sword.dead);
    expect(sword.dead).toBe(false);
  });

  it('a boss wind-up is interrupted by enough damage and lands otherwise', () => {
    const waves = [[{ id: 'boss' as const, lane: 1, count: 1, gap: 1, at: 0 }]];
    const charging = (q: Battle) => q.mobs.some((m) => (m.boss?.windup ?? 0) > 0);

    const idle = fight(['priestess'], waves);
    run(idle, 90, charging);
    const log = run(idle, 3.5);
    expect(log.some((e) => e.t === 'boss' && e.what === 'slam')).toBe(true);
    expect(idle.gate).toBe(17);

    const busy = fight(['swordsman'], waves, 20);
    run(busy, 90, charging);
    busy.ult = 100;
    busy.castUlt(busy.heroes[0].id);
    expect(run(busy, 2).some((e) => e.t === 'boss' && e.what === 'stagger')).toBe(true);
    expect(busy.gate).toBe(20);
  });
});

describe('stages', () => {
  it('only reference real lanes and monsters', () => {
    for (const s of STAGES)
      for (const g of s.waves.flat()) {
        expect(LANES[g.lane]).toBeDefined();
        expect(MONSTERS[g.id]).toBeDefined();
        expect(s.cast.length).toBe(5);
      }
  });

  // every fight must end: healers versus out-ranging snipers once stalled forever
  it.each(STAGES.map((s) => [s.id, s] as const))('%s always reaches a result', (_id, s) => {
    const parties: HeroId[][] = [DEFAULT, ['priestess', 'paladin', 'druid', 'assassin', 'swordsman'], ['dwarf-cannoneer', 'mage', 'elf-archer', 'assassin', 'druid']];
    for (const party of parties)
      for (const level of [1, s.recommend + 4]) {
        expect(autoplay(s, party, level, { seed: 3 }).time).toBeLessThan(600);
        expect(autoplay(s, party, level, { seed: 3, skills: false }).time).toBeLessThan(600);
      }
  });

  const winRate = (s: StageDef, party: HeroId[], level: number) => Array.from({ length: 12 }, (_, i) => autoplay(s, party, level, { seed: i + 1 })).filter((r) => r.won).length / 12;

  it('the tutorial stage is safe for a new player', () => {
    expect(winRate(STAGES[0], DEFAULT, 1)).toBe(1);
  });

  it('later stages are winnable at the recommended level but not at level 1', () => {
    expect(winRate(STAGES[1], DEFAULT, STAGES[1].recommend)).toBeGreaterThan(0.8);
    for (const s of STAGES.slice(2)) {
      const best = Math.max(winRate(s, DEFAULT, s.recommend), winRate(s, ['swordsman', 'paladin', 'dwarf-cannoneer', 'elf-archer', 'priestess'], s.recommend));
      expect(best).toBeGreaterThan(0.6);
      expect(winRate(s, DEFAULT, 1)).toBeLessThan(0.5);
    }
  });
});
