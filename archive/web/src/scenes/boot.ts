import Phaser from 'phaser';
import glyphs from 'virtual:glyphs';
import { H, W } from '../data/field';
import { STAGES } from '../data/stages';
import { fitCamera } from '../view';
import { clearSkins } from './battle/puppet';
import { makeTextures } from './textures';

export class BootScene extends Phaser.Scene {
  constructor() {
    super('boot');
  }

  preload(): void {
    fitCamera(this);
    const back = this.add.rectangle(W / 2, H / 2, 560, 22, 0x1b2b5e);
    const fill = this.add.rectangle(back.x - 278, H / 2, 556, 16, 0xffd873).setOrigin(0, 0.5).setScale(0, 1);
    this.load.on('progress', (v: number) => fill.setScale(v, 1));
    this.load.setPath('assets');
    for (const key of ['units', 'fx', 'ui']) this.load.multiatlas(key, `${key}.json`, 'assets');
    this.load.json('rigs', 'rigs.json');
    this.load.image('bg-title', 'bg-title.webp');
    for (const s of STAGES) this.load.image(s.bg, `${s.bg}.webp`);
  }

  async create(): Promise<void> {
    // A font that fails to load must not block the game; text falls back to sans-serif.
    await Promise.allSettled(['"Do Hyeon"', '"Black Han Sans"'].map((f) => document.fonts.load(`40px ${f}`, glyphs)));
    clearSkins();
    makeTextures(this);
    this.scene.start('title');
  }
}
