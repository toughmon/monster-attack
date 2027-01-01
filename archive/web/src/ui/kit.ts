import Phaser from 'phaser';
import { sfx, unlockAudio } from '../audio/sfx';
import { RES } from '../view';

export const BODY = '"Do Hyeon", sans-serif';
export const BOLD = '"Black Han Sans", sans-serif';
export const GOLD = '#ffd873';
export const CREAM = '#fff3d6';
export const MUTED = '#a9b8dd';

export interface TextOptions {
  size?: number;
  color?: string;
  font?: string;
  stroke?: number;
  align?: 'left' | 'center' | 'right';
  wrap?: number;
  origin?: [number, number];
}

export function label(scene: Phaser.Scene, x: number, y: number, str: string, o: TextOptions = {}): Phaser.GameObjects.Text {
  const t = scene.add.text(x, y, str, {
    fontFamily: o.font ?? BODY,
    fontSize: `${o.size ?? 30}px`,
    color: o.color ?? CREAM,
    align: o.align ?? 'center',
    stroke: '#0a1026',
    strokeThickness: o.stroke ?? 0,
    lineSpacing: 8,
    padding: { x: 4, y: 6 }, // tall Hangul glyphs get clipped without it
    ...(o.wrap ? { wordWrap: { width: o.wrap, useAdvancedWrap: false } } : {}),
  });
  const [ox, oy] = o.origin ?? [0.5, 0.5];
  return t.setOrigin(ox, oy).setResolution(RES);
}

type Skin = 'panel' | 'btn-blue' | 'btn-green' | 'btn-gold' | 'btn-gray';

/** Navy panel with the painted gold frame, stretched as a 9-slice. */
export function panel(scene: Phaser.Scene, x: number, y: number, w: number, h: number, skin: Skin = 'panel'): Phaser.GameObjects.NineSlice {
  return scene.add.nineslice(x, y, 'ui', skin, w, h, 30, 30, 30, 30).setOrigin(0.5);
}

export class Button extends Phaser.GameObjects.Container {
  readonly bg: Phaser.GameObjects.NineSlice;
  readonly text: Phaser.GameObjects.Text;
  private enabled = true;

  constructor(scene: Phaser.Scene, x: number, y: number, w: number, h: number, str: string, skin: Skin, onTap: () => void, size = 40) {
    super(scene, x, y);
    this.bg = panel(scene, 0, 0, w, h, skin);
    this.text = label(scene, 0, -2, str, { size, stroke: 6, font: BOLD });
    this.add([this.bg, this.text]);
    this.setSize(w, h);
    scene.add.existing(this);
    tappable(this, () => this.enabled && onTap(), () => this.enabled);
  }

  setSkin(skin: Skin): this {
    this.bg.setFrame(skin);
    return this;
  }

  setEnabled(on: boolean): this {
    this.enabled = on;
    this.setAlpha(on ? 1 : 0.55);
    return this;
  }
}

type Tappable = Phaser.GameObjects.Container | Phaser.GameObjects.Image;

/** Press feedback plus a click that only fires when released on the same object. */
export function tappable<T extends Tappable>(obj: T, onTap: () => void, enabled: () => boolean = () => true): T {
  const base = { x: obj.scaleX, y: obj.scaleY };
  const scene = obj.scene;
  let down = false;
  const press = (k: number) => scene.tweens.add({ targets: obj, scaleX: base.x * k, scaleY: base.y * k, duration: 70 });
  obj.setInteractive({ useHandCursor: true });
  obj.on('pointerdown', () => {
    unlockAudio();
    down = true;
    press(0.94);
  });
  obj.on('pointerout', () => {
    if (down) press(1);
    down = false;
  });
  obj.on('pointerup', () => {
    if (!down) return;
    down = false;
    press(1);
    sfx(enabled() ? 'tap' : 'deny');
    onTap();
  });
  return obj;
}

export class Bar extends Phaser.GameObjects.Container {
  private fill: Phaser.GameObjects.Image;
  private full: number;
  private value = 1;

  constructor(scene: Phaser.Scene, x: number, y: number, readonly w: number, readonly h: number, color: number, back = 0x0a1026) {
    super(scene, x, y);
    const rim = Math.max(2, Math.round(h * 0.14));
    const edge = scene.add.rectangle(0, 0, w, h, back).setRounded(h / 2);
    const bg = scene.add.image(0, 0, 'bar-back').setDisplaySize(w - rim * 2, h - rim * 2);
    this.fill = scene.add.image(-w / 2 + rim, 0, 'bar-fill').setOrigin(0, 0.5).setDisplaySize(w - rim * 2, h - rim * 2).setTint(color);
    this.full = this.fill.scaleX;
    this.add([edge, bg, this.fill]);
    scene.add.existing(this);
  }

  set(v: number, color?: number): this {
    v = Phaser.Math.Clamp(v, 0, 1);
    if (v !== this.value) this.fill.scaleX = this.full * v;
    this.value = v;
    if (color !== undefined) this.fill.setTint(color);
    return this;
  }
}

/** Gold counter used on the menu screens. */
export function goldCounter(scene: Phaser.Scene, x: number, y: number, value: number): Phaser.GameObjects.Text {
  panel(scene, x, y, 270, 76);
  scene.add.image(x - 98, y, 'ui', 'icon-coins').setScale(0.68);
  return label(scene, x + 108, y - 1, value.toLocaleString(), { size: 36, font: BOLD, origin: [1, 0.5] });
}

export function toast(scene: Phaser.Scene, str: string, y = 800, hold = 1500): void {
  const t = label(scene, 0, 0, str, { size: 34 });
  const box = scene.add.container(960, y, [panel(scene, 0, 0, t.width + 90, 84), t]).setDepth(5000).setAlpha(0);
  scene.tweens.chain({
    targets: box,
    tweens: [{ alpha: 1, y: y - 20, duration: 160 }, { alpha: 0, duration: 260, delay: hold, onComplete: () => box.destroy() }],
  });
}

export function goTo(scene: Phaser.Scene, key: string, data?: object): void {
  if (scene.cameras.main.fadeEffect.isRunning) return;
  scene.cameras.main.fadeOut(180, 8, 14, 38);
  scene.cameras.main.once('camerafadeoutcomplete', () => scene.scene.start(key, data));
}
