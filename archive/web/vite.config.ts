import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { defineConfig, type Plugin } from 'vite';

/**
 * Korean web fonts ship as ~100 unicode-range slices, and canvas text does not
 * trigger their download. This lists every character used in src so the boot
 * step can request exactly the slices the game needs before the first draw.
 */
function glyphs(): Plugin {
  const id = '\0virtual:glyphs';
  const collect = (dir: string): string =>
    readdirSync(dir, { withFileTypes: true })
      .map((e) => (e.isDirectory() ? collect(join(dir, e.name)) : readFileSync(join(dir, e.name), 'utf8')))
      .join('');
  return {
    name: 'glyphs',
    resolveId: (s) => (s === 'virtual:glyphs' ? id : undefined),
    load: (s) => {
      if (s !== id) return;
      const used = [...new Set(collect('src'))].filter((c) => c >= ' ').sort().join('');
      return `export default ${JSON.stringify(used)}`;
    },
  };
}

export default defineConfig({
  base: './',
  plugins: [glyphs()],
  server: { host: true },
  build: { chunkSizeWarningLimit: 2000 },
});
