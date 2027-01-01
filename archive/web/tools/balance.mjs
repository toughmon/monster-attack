// Difficulty table: bot win rate per stage, party and level.
//   node tools/balance.mjs [runs]
import { createServer } from 'vite';

const runs = Number(process.argv[2] ?? 12);
const vite = await createServer({ server: { middlewareMode: true }, appType: 'custom', logLevel: 'error', optimizeDeps: { noDiscovery: true } });
const { STAGES } = await vite.ssrLoadModule('/src/data/stages.ts');
const { autoplay } = await vite.ssrLoadModule('/src/sim/bot.ts');

const PARTIES = {
  default: ['swordsman', 'paladin', 'mage', 'elf-archer', 'priestess'],
  heavy: ['swordsman', 'paladin', 'dwarf-cannoneer', 'elf-archer', 'priestess'],
  rogue: ['assassin', 'paladin', 'mage', 'elf-archer', 'druid'],
  'no-air': ['swordsman', 'paladin', 'dwarf-cannoneer', 'assassin', 'druid'],
};
console.log('win% hearts-left hero-downs seconds | per level');
for (const s of STAGES) {
  console.log(`\n${s.id} (recommended Lv.${s.recommend})`);
  for (const [name, party] of Object.entries(PARTIES)) {
    const cells = [...new Set([1, Math.max(1, s.recommend - 2), s.recommend, s.recommend + 3])].map((level) => {
      const r = Array.from({ length: runs }, (_, i) => autoplay(s, party, level, { seed: i * 77 + 5 }));
      const avg = (f) => r.reduce((a, x) => a + f(x), 0) / runs;
      return `Lv${level}: ${String(Math.round(avg((x) => +x.won) * 100)).padStart(3)}% w${avg((x) => x.wave).toFixed(1)} ${avg((x) => x.gate).toFixed(1).padStart(4)} ${avg((x) => x.downs).toFixed(1).padStart(4)} ${String(Math.round(avg((x) => x.time))).padStart(3)}s`;
    });
    console.log(`  ${name.padEnd(8)} ${cells.join('  |  ')}`);
  }
}
await vite.close();
