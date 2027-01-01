import Phaser from 'phaser';
import { H, W } from '../data/field';
import { save } from '../save';
import { Button, goTo, label } from '../ui/kit';
import { fitCamera } from '../view';
import { pinPatch, swayPatches, type Patch } from './battle/world';

/** capes, hair, banners and foliage in the key art: x, y, w, h, strength, cloth */
const LIVING: [number, number, number, number, number, boolean][] = [
  [300, 690, 250, 260, 9, true], [612, 420, 130, 200, 7, true], [1050, 590, 110, 200, 6, true], [330, 355, 70, 200, 5, true], [450, 235, 60, 130, 4, true],
  [385, 250, 110, 200, 4, false], [940, 490, 130, 130, 3, false], [1160, 480, 90, 120, 3, false], [1660, 170, 210, 170, 6, false], [1420, 100, 190, 150, 7, false],
  [1540, 130, 60, 60, 3, false], [60, 700, 200, 150, 5, false], [1840, 1010, 230, 170, 5, false], [1480, 330, 120, 160, 4, false],
];

export class TitleScene extends Phaser.Scene {
  private patches: Patch[] = [];
  private flares: Phaser.GameObjects.Image[] = [];
  private leaves: Phaser.GameObjects.Image[] = [];

  constructor() {
    super('title');
  }

  create(): void {
    fitCamera(this);
    this.cameras.main.fadeIn(250, 8, 14, 38);
    this.add.image(W / 2, H / 2, 'bg-title').setDisplaySize(W, H).setDepth(-2);
    this.patches = LIVING.map(([x, y, w, h, amp, cloth]) => pinPatch(this, 'bg-title', W, 0, 0, x, y, w, h, amp, cloth));
    for (const p of this.patches) p.mesh.setDepth(-1); // under the glows and the buttons
    this.flares = [[1745, 250, 620, 0xa050ff], [1455, 440, 300, 0xa050ff], [30, 360, 190, 0xffa040], [262, 388, 170, 0xffa040], [40, 455, 150, 0xffb050], [286, 462, 130, 0xffb050]].map(([x, y, d, c]) =>
      this.add.image(x, y, 'glow').setDisplaySize(d, d).setTint(c).setBlendMode(Phaser.BlendModes.ADD));
    this.leaves = Array.from({ length: 26 }, (_, i) => this.add.image(Math.random() * W, Math.random() * H, i % 4 ? 'leaf' : 'glow').setDisplaySize(i % 4 ? 22 : 12, 13).setTint([0xffffff, 0xa8d05a, 0xd8e070, 0xf0c860][i % 4]));
    const logo = this.add.image(W / 2, 150, 'ui', 'logo').setOrigin(0.5).setScale(1.05);
    this.tweens.add({ targets: logo, y: 162, duration: 1800, yoyo: true, repeat: -1, ease: 'Sine.easeInOut' });

    const play = new Button(this, W / 2, 955, 420, 150, '게임 시작', 'btn-gold', () => goTo(this, 'stages'), 62);
    this.tweens.add({ targets: play, y: 947, duration: 900, yoyo: true, repeat: -1, ease: 'Sine.easeInOut' });
    const soundText = () => (save.sound ? '소리 켬' : '소리 끔');
    const sound = new Button(this, W - 150, 985, 210, 100, soundText(), 'panel', () => {
      save.setSound(!save.sound);
      sound.text.setText(soundText());
    }, 32);
    label(this, 24, H - 18, 'v0.1 프로토타입', { size: 22, origin: [0, 1], stroke: 4 });
  }

  override update(time: number, delta: number): void {
    const t = time / 1000;
    const dt = Math.min(delta, 50) / 1000;
    swayPatches(this.patches, t);
    this.flares.forEach((l, i) => l.setAlpha(i < 2 ? 0.3 + Math.sin(t * 1.8 + i) * 0.12 : 0.4 + Math.sin(t * 13 + i * 2) * 0.06 + Math.sin(t * 27 + i) * 0.05));
    this.leaves.forEach((l, i) => {
      l.x -= (34 + (i % 5) * 9) * dt;
      l.y += (20 + (i % 4) * 8 + Math.sin(t * 1.5 + i) * 18) * dt;
      l.rotation += ((i % 3) - 1) * 1.4 * dt;
      if (l.x < -30) l.x = W + 30;
      if (l.y > H + 20) l.y = -20;
    });
  }
}
