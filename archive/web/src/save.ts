import { DEFAULT_PARTY, HERO_IDS, levelCost, MAX_LEVEL, type HeroId } from './data/heroes';
import { STAGES } from './data/stages';
import { defaultSlots } from './sim/battle';

const KEY = 'monster-attack/save-1';

interface SaveData {
  gold: number;
  levels: Partial<Record<HeroId, number>>;
  stars: Record<string, number>;
  party: HeroId[];
  /** slot index per party member */
  slots: number[];
  sound: boolean;
  tips: string[];
}

const fresh = (): SaveData => ({ gold: 0, levels: {}, stars: {}, party: [...DEFAULT_PARTY], slots: defaultSlots(DEFAULT_PARTY), sound: true, tips: [] });

function load(): SaveData {
  const base = fresh();
  try {
    const raw = { ...base, ...JSON.parse(localStorage.getItem(KEY) ?? '{}') } as SaveData;
    const party = raw.party.filter((h, i, a) => HERO_IDS.includes(h) && a.indexOf(h) === i).slice(0, 5);
    const valid = party.length && raw.slots.length === party.length && new Set(raw.slots).size === party.length;
    return { ...raw, party: party.length ? party : base.party, slots: valid ? raw.slots : defaultSlots(party.length ? party : base.party) };
  } catch {
    return base; // unreadable save or storage blocked: start over rather than crash
  }
}

class Save {
  private d = load();

  get gold() { return this.d.gold; }
  get party(): readonly HeroId[] { return this.d.party; }
  get slots(): readonly number[] { return this.d.slots; }
  get sound() { return this.d.sound; }

  level(h: HeroId): number { return this.d.levels[h] ?? 1; }
  stars(stage: string): number { return this.d.stars[stage] ?? 0; }

  unlocked(index: number): boolean {
    return index === 0 || this.stars(STAGES[index - 1].id) > 0;
  }

  setParty(party: HeroId[]): void {
    this.d.party = party;
    this.d.slots = defaultSlots(party);
    this.write();
  }

  setSlots(slots: number[]): void {
    this.d.slots = slots;
    this.write();
  }

  setSound(on: boolean): void {
    this.d.sound = on;
    this.write();
  }

  levelUp(h: HeroId): boolean {
    const lv = this.level(h);
    const cost = levelCost(lv);
    if (lv >= MAX_LEVEL || this.d.gold < cost) return false;
    this.d.gold -= cost;
    this.d.levels[h] = lv + 1;
    this.write();
    return true;
  }

  finish(stage: string, stars: number, gold: number): void {
    this.d.gold += gold;
    this.d.stars[stage] = Math.max(this.stars(stage), stars);
    this.write();
  }

  /** true the first time a tip is asked for */
  tip(id: string): boolean {
    if (this.d.tips.includes(id)) return false;
    this.d.tips.push(id);
    this.write();
    return true;
  }

  private write(): void {
    try {
      localStorage.setItem(KEY, JSON.stringify(this.d));
    } catch {
      // private mode / quota: the session keeps working, progress just isn't kept
    }
  }
}

export const save = new Save();
