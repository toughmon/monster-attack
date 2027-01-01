import { existsSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { HERO_IDS, HEROES } from '../src/data/heroes';
import { MONSTERS } from '../src/data/monsters';
import { STAGES } from '../src/data/stages';

interface Atlas { textures: { image: string; frames: { filename: string; pivot: { x: number; y: number } }[] }[] }
const atlas = (name: string) => (JSON.parse(readFileSync(`public/assets/${name}.json`, 'utf8')) as Atlas).textures.flatMap((t) => t.frames);
const names = (name: string) => new Set(atlas(name).map((f) => f.filename));

describe('built assets', () => {
  it('has a resting and an attack frame for every unit', () => {
    const units = names('units');
    for (const id of HERO_IDS) for (const pose of ['idle', 'attack']) expect(units).toContain(`hero-${id}-${pose}`);
    for (const id of Object.keys(MONSTERS)) {
      if (id === 'boss') expect(units).toContain('monster-boss');
      else for (const pose of ['move', 'attack']) expect(units).toContain(`monster-${id}-${pose}`);
    }
  });

  it('has every portrait, ultimate icon and background', () => {
    const [ui, fx] = [names('ui'), names('fx')];
    for (const id of HERO_IDS) {
      expect(ui).toContain(`face-${id}`);
      expect(fx).toContain(HEROES[id].ult.icon);
    }
    for (const s of STAGES) expect(existsSync(`public/assets/${s.bg}.webp`)).toBe(true);
  });

  it('has a sound skeleton for every resting pose', () => {
    type Rig = { v: number[]; q: number[]; s: number[][]; b: { n: string; p: number }[] };
    const rigs = JSON.parse(readFileSync('public/assets/rigs.json', 'utf8')) as Record<string, Rig>;
    const resting = [...HERO_IDS.map((h) => `hero-${h}-idle`), ...Object.keys(MONSTERS).map((m) => (m === 'boss' ? 'monster-boss' : `monster-${m}-move`))];
    for (const name of resting) {
      const r = rigs[name];
      expect(r, name).toBeDefined();
      expect(r.s.length, name).toBe(r.v.length / 2);
      expect(Math.max(...r.q), name).toBeLessThan(r.s.length);
      r.b.forEach((b, i) => expect(b.p, `${name} ${b.n}: parents must be solved first`).toBeLessThan(i));
      for (const w of r.s) {
        const sum = w.filter((_, i) => i % 2).reduce((a, x) => a + x, 0);
        expect(Math.abs(sum - 255), name).toBeLessThanOrEqual(8);
        for (let i = 0; i < w.length; i += 2) expect(w[i]).toBeLessThan(r.b.length);
      }
    }
  });

  it('pivots stay at the feet, inside the frame', () => {
    for (const f of atlas('units')) {
      expect(f.pivot.y, f.filename).toBeGreaterThan(0.9);
      expect(f.pivot.x, f.filename).toBeGreaterThan(0.15);
      expect(f.pivot.x, f.filename).toBeLessThan(0.85);
    }
  });
});
