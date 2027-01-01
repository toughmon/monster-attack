import Phaser from 'phaser';
import { H, PANEL_Y, W } from '../../data/field';
import type { HeroId } from '../../data/heroes';
import { THREATS, type Threat } from '../../data/monsters';
import { GATE_MAX, type Ally, type Battle } from '../../sim/battle';
import { Bar, BOLD, Button, CREAM, GOLD, label, panel, tappable } from '../../ui/kit';
import { Vortex } from './world';

const TOP = 4500;
const CARD_W = 304;
const ULT = { x: 1752, y: 938, r: 128 };

/** [texture, frame, size, rotation] */
const SKILL_ICON: Record<HeroId, [string, string | undefined, number, number]> = {
  swordsman: ['slash', undefined, 84, -0.9],
  paladin: ['ui', 'icon-shield', 82, 0],
  mage: ['fx', 'fx-fireball', 86, 0],
  'elf-archer': ['fx', 'fx-arrow', 104, -0.6],
  'dwarf-cannoneer': ['fx', 'fx-explosion', 92, 0],
  assassin: ['fx', 'fx-shadow-slash', 86, 0],
  priestess: ['fx', 'fx-heal', 86, 0],
  druid: ['units', 'hero-druid-bear', 82, 0],
};

export interface HudHandlers {
  select(a: Ally): void;
  skill(a: Ally): void;
  ult(): void;
  pause(): void;
  speed(): void;
  start(): void;
}

interface Card {
  ally: Ally;
  root: Phaser.GameObjects.Container;
  plate: Phaser.GameObjects.Image;
  face: Phaser.GameObjects.Image;
  hp: Bar;
  skillBg: Phaser.GameObjects.NineSlice;
  icon: Phaser.GameObjects.Image;
  iconScale: number;
  cover: Phaser.GameObjects.Rectangle;
  glow: Phaser.GameObjects.Image;
  name: Phaser.GameObjects.Text;
  timer: Phaser.GameObjects.Text;
  ready: boolean | null;
  pop: number;
}

export class Hud {
  private cards: Card[] = [];
  private wave: Phaser.GameObjects.Text;
  private waveBar: Bar;
  private hearts: Phaser.GameObjects.Text;
  private heart: Phaser.GameObjects.Image;
  private gold: Phaser.GameObjects.Text;
  private shownGold = 0;
  private lastGate = GATE_MAX;
  private heartBeat = 0;
  private gauge: Phaser.GameObjects.Graphics;
  private ultArt: Phaser.GameObjects.Image;
  private ultScale = 1;
  private ultName: Phaser.GameObjects.Text;
  private ultGlow: Phaser.GameObjects.Image;
  private ultRays: Phaser.GameObjects.Image[];
  private gateBar: Bar;
  private startBtn: Button;
  private boss: { root: Phaser.GameObjects.Container; hp: Bar; stagger: Bar; note: Phaser.GameObjects.Text };
  private speedText: Phaser.GameObjects.Text;
  readonly coinAt = { x: 1350, y: 56 };

  constructor(private scene: Phaser.Scene, private battle: Battle, title: string, on: HudHandlers) {
    const s = scene;
    // ---- top row
    panel(s, 205, 56, 370, 86).setDepth(TOP);
    label(s, 205, 54, title, { size: 38, font: BOLD, stroke: 6 }).setDepth(TOP);

    panel(s, 960, 62, 580, 102).setDepth(TOP);
    this.heart = s.add.image(728, 61, 'heart').setDepth(TOP);
    this.hearts = label(s, 768, 59, '', { size: 46, font: BOLD, stroke: 7, origin: [0, 0.5] }).setDepth(TOP);
    this.wave = label(s, 1042, 41, '', { size: 32, font: BOLD, stroke: 6, color: GOLD }).setDepth(TOP);
    this.waveBar = new Bar(s, 1042, 80, 350, 24, 0x4aa8ff).setDepth(TOP);

    panel(s, 1426, 56, 262, 86).setDepth(TOP);
    s.add.image(this.coinAt.x - 12, this.coinAt.y, 'ui', 'icon-coins').setScale(0.7).setDepth(TOP);
    this.gold = label(s, 1532, 54, '0', { size: 40, font: BOLD, stroke: 7, origin: [1, 0.5] }).setDepth(TOP);

    const speed = s.add.image(0, 0, 'ui', 'btn-forward').setScale(0.98);
    this.speedText = label(s, 30, 30, 'x1', { size: 30, font: BOLD, stroke: 7 });
    tappable(s.add.container(1690, 62, [speed, this.speedText]).setSize(112, 112).setDepth(TOP), on.speed);
    tappable(s.add.image(1830, 62, 'ui', 'btn-pause').setOrigin(0.5).setScale(0.98).setDepth(TOP), on.pause);

    // ---- gate bar sits over the one painted on the pedestal
    this.gateBar = new Bar(s, 190, 820, 190, 34, 0x3fe0b8).setDepth(3900);
    s.add.image(98, 820, 'ui', 'icon-shield').setScale(0.74).setDepth(3901);

    // ---- cards
    s.add.image(W / 2, PANEL_Y - 4, 'hud-base').setOrigin(0.5, 0).setDisplaySize(W, H - PANEL_Y + 6).setDepth(TOP - 10);
    battle.heroes.forEach((a, i) => this.cards.push(this.makeCard(a, 164 + i * (CARD_W + 2), 985, on)));

    // ---- ultimate
    this.ultGlow = s.add.image(ULT.x, ULT.y, 'glow').setDisplaySize(480, 480).setTint(0xffb040).setBlendMode(Phaser.BlendModes.ADD).setDepth(TOP);
    this.ultRays = [0, 1, 2, 3, 4, 5].map((i) =>
      s.add.image(ULT.x, ULT.y, 'streak').setOrigin(0, 0.5).setTint(0xffe08a).setScale(1.5, 3.2).setRotation((i * Math.PI) / 3).setBlendMode(Phaser.BlendModes.ADD).setDepth(TOP));
    const ring = s.add.image(0, 0, 'hud-ring');
    this.ultArt = s.add.image(0, -14, 'fx', 'fx-holy-sword');
    this.ultName = label(s, 0, 76, '', { size: 33, font: BOLD, stroke: 9 });
    tappable(s.add.container(ULT.x, ULT.y, [ring, this.ultArt, this.ultName]).setSize(ULT.r * 2.2, ULT.r * 2.2).setDepth(TOP + 1), on.ult, () => battle.ult >= 100);
    this.gauge = s.add.graphics().setDepth(TOP + 2);

    this.startBtn = new Button(s, 1180, 452, 380, 124, '전투 시작', 'btn-gold', on.start, 52).setDepth(TOP);

    // ---- boss
    const hp = new Bar(s, 0, 0, 780, 36, 0xe02c34);
    const stagger = new Bar(s, 0, 32, 780, 16, 0xffd34a);
    const note = label(s, 0, 66, '', { size: 30, font: BOLD, color: GOLD, stroke: 8 });
    const root = s.add.container(960, 176, [hp, stagger, note, s.add.image(-420, 0, 'ui', 'icon-skull').setScale(0.9), label(s, 0, -36, '마왕군 대장군', { size: 32, font: BOLD, stroke: 8 })]);
    this.boss = { root: root.setDepth(TOP).setVisible(false), hp, stagger, note };
  }

  private makeCard(a: Ally, x: number, y: number, on: HudHandlers): Card {
    const s = this.scene;
    const def = a.hero!;
    const root = s.add.container(x, y).setDepth(TOP);
    const plate = s.add.image(0, 0, 'hud-card');
    const face = s.add.image(0, 0, 'ui', `face-${def.id}`).setDisplaySize(116, 116);
    const rim = s.add.image(0, 0, 'hud-face').setDisplaySize(134, 134);
    const level = label(s, 54, 44, `Lv.${a.level}`, { size: 25, font: BOLD, stroke: 7, origin: [1, 0.5] });
    const timer = label(s, 0, 0, '', { size: 62, font: BOLD, stroke: 10 });
    const portrait = s.add.container(-70, -16, [face, rim, level, timer]).setSize(136, 142);
    tappable(portrait, () => on.select(a));

    const glow = s.add.image(0, 0, 'glow').setDisplaySize(230, 220).setTint(0xffc24a).setBlendMode(Phaser.BlendModes.ADD);
    const bg = panel(s, 0, 0, 132, 134, 'btn-gray');
    const [key, frame, size, rot] = SKILL_ICON[def.id];
    const icon = s.add.image(0, -14, key, frame).setOrigin(0.5).setRotation(rot);
    const iconScale = size / Math.max(icon.width, icon.height);
    icon.setScale(iconScale);
    // the charge "fills" the icon: a dark cover slides up off it
    const cover = s.add.rectangle(0, -54, 110, 108, 0x0a1026, 0.66).setOrigin(0.5, 0);
    const name = label(s, 0, 46, def.skill.name, { size: 24, font: BOLD, stroke: 8 });
    const skill = s.add.container(72, -16, [glow, bg, icon, cover, name]).setSize(140, 142);
    tappable(skill, () => on.skill(a), () => this.battle.skillReady(a));

    const hp = new Bar(s, 0, 67, CARD_W - 40, 22, 0x67d84a);
    root.add([plate, portrait, skill, hp]);
    return { ally: a, root, plate, face, hp, skillBg: bg, icon, iconScale, cover, glow, name, timer, ready: null, pop: 0 };
  }

  setSpeed(x: number): void {
    this.speedText.setText(`x${x}`).setColor(x > 1 ? GOLD : CREAM);
  }

  selected(a: Ally): void {
    for (const c of this.cards) c.plate.setTexture(c.ally === a ? 'hud-card-on' : 'hud-card');
    const ult = a.hero!.ult;
    this.ultArt.setFrame(ult.icon).setOrigin(0.5);
    this.ultScale = Math.min(178 / this.ultArt.width, 158 / this.ultArt.height);
    this.ultName.setText(ult.name);
  }

  /** screen position of a skill button, for the tutorial arrow */
  skillButtonAt(a: Ally): { x: number; y: number } | null {
    const c = this.cards.find((q) => q.ally === a);
    return c ? { x: c.root.x + 70, y: c.root.y - 14 } : null;
  }

  addGold(n: number): void {
    this.shownGold += n;
    this.gold.setText(this.shownGold.toLocaleString()).setScale(1.18);
  }

  update(time: number, dt: number, selected: Ally): void {
    const b = this.battle;
    if (b.gate < this.lastGate) this.heartBeat = 1;
    this.lastGate = b.gate;
    this.heartBeat *= Math.exp(-dt * 6);
    this.heart.setScale(0.95 + this.heartBeat * 0.45 + (b.gate <= 6 ? Math.abs(Math.sin(time * 5)) * 0.12 : 0));
    this.hearts.setText(String(b.gate)).setColor(b.gate <= 6 ? '#ff8a7a' : CREAM);
    this.gold.setScale(1 + (this.gold.scale - 1) * Math.exp(-dt * 12));
    this.gateBar.set(b.gate / GATE_MAX, b.sanctuary > 0 ? 0xffe28a : b.gate <= 6 ? 0xf0503c : 0x3fe0b8);
    this.startBtn.setVisible(b.phase === 'ready');
    this.wave.setText(b.phase === 'ready' ? '배치 시간' : b.phase === 'rest' ? `다음 웨이브 ${b.wave + 2}/${b.waves}` : `웨이브 ${b.wave + 1}/${b.waves}`);
    const total = b.phase === 'fight' ? b.stage.waves[b.wave].reduce((n, g) => n + g.count, 0) : 1;
    const left = b.phase === 'fight' ? b.remaining : 0;
    this.waveBar.set((Math.max(0, b.wave) + (b.phase === 'fight' ? Math.max(0, 1 - left / total) : b.wave >= 0 ? 1 : 0)) / b.waves);

    const pulse = 0.5 + Math.sin(time * 7) * 0.5;
    for (const c of this.cards) {
      const a = c.ally;
      c.hp.set(a.hp / a.maxHp, a.hp / a.maxHp < 0.35 ? 0xf0a030 : 0x67d84a);
      const ready = b.skillReady(a);
      if (ready !== c.ready) {
        if (ready) c.pop = 1;
        c.ready = ready;
        c.skillBg.setFrame(ready ? 'btn-gold' : 'btn-blue');
        c.cover.setVisible(!ready);
      }
      c.pop *= Math.exp(-dt * 7);
      c.cover.scaleY = a.dead ? 1 : 1 - a.gauge / 100;
      c.icon.setScale(c.iconScale * (1 + c.pop * 0.5 + (ready ? pulse * 0.05 : 0)));
      c.glow.setVisible(ready).setAlpha(0.35 + pulse * 0.4);
      c.face.setTint(a.dead ? 0x4a5068 : 0xffffff);
      c.timer.setText(a.dead ? String(Math.ceil(a.reviveIn)) : '');
    }

    const full = b.ult >= 100;
    const usable = full && !selected.dead && b.phase === 'fight';
    this.ultGlow.setVisible(usable).setAlpha(0.4 + pulse * 0.45);
    this.ultRays.forEach((r, i) => r.setVisible(usable).setRotation((i * Math.PI) / 3 + time * 0.5).setAlpha(0.35 + pulse * 0.25));
    this.ultArt.setAlpha(usable ? 1 : 0.5).setScale(this.ultScale * (usable ? 1.04 + pulse * 0.07 : 1));
    const g = this.gauge.clear();
    const end = -Math.PI / 2 + Math.max(0.001, (b.ult / 100) * Math.PI * 1.9999);
    g.lineStyle(18, full ? 0xffb52e : 0x2f8cf0, 1).beginPath().arc(ULT.x, ULT.y, ULT.r, -Math.PI / 2, end).strokePath();
    g.lineStyle(6, full ? 0xfff0b0 : 0x9fd8ff, 0.9).beginPath().arc(ULT.x, ULT.y, ULT.r + 3, -Math.PI / 2, end).strokePath();

    const boss = b.mobs.find((m) => m.boss);
    this.boss.root.setVisible(!!boss);
    if (boss?.boss) {
      this.boss.hp.set(boss.hp / boss.maxHp);
      const w = boss.boss.windup > 0;
      this.boss.stagger.setVisible(w).set(1 - boss.boss.taken / boss.boss.need);
      this.boss.note.setText(w ? `성문 강타 ${boss.boss.windup.toFixed(1)}초 - 집중 공격으로 막으세요!` : boss.boss.enraged ? '분노 상태' : '');
    }
  }
}

/** Three swirling lane portals tinted by what the next wave brings. */
export class Portals {
  private items: { vortex: Vortex; glow: Phaser.GameObjects.Image; tag: Phaser.GameObjects.Text; color: number }[] = [];

  constructor(scene: Phaser.Scene, lanes: readonly { y: number; spawnX: number }[]) {
    // the back lane uses the portal painted into the stage art
    const spots = [
      { x: 1786, y: 556, sx: 1.56, sy: 2.02, own: false },
      { x: lanes[1].spawnX + 36, y: lanes[1].y + 16, sx: 1, sy: 1, own: true },
      { x: lanes[2].spawnX + 40, y: lanes[2].y + 22, sx: 1.12, sy: 1.12, own: true },
    ];
    for (const s of spots) {
      const depth = s.own ? 60 + s.y / 10 : 2;
      if (s.own) scene.add.image(s.x, s.y, 'ui', 'portal').setScale(s.sx, s.sy).setDepth(depth);
      const h = 186 * s.sy;
      const mid = s.y - h * 0.48;
      const vortex = new Vortex(scene, s.x, mid, 46 * s.sx, 91 * s.sy);
      vortex.mesh.setDepth(depth + 0.1);
      const glow = scene.add.image(s.x, mid, 'glow').setDisplaySize(h * 1.1, h * 1.5).setBlendMode(Phaser.BlendModes.ADD).setDepth(depth + 0.2);
      const tag = label(scene, s.x, mid, '', { size: 36, font: BOLD, stroke: 9 }).setDepth(3800);
      this.items.push({ vortex, glow, tag, color: 0x5a4a78 });
    }
  }

  update(time: number, forecast: (Threat | null)[], announce: boolean): void {
    this.items.forEach((s, i) => {
      const t = forecast[i];
      const color = t ? THREATS[t].color : 0x6a4f98;
      const beat = 0.5 + Math.sin(time * 3 + i) * 0.5;
      s.vortex.update(time * (t ? 1.5 : 0.6) + i * 3);
      s.vortex.mesh.setTint(color).setAlpha(t ? 1 : 0.75);
      s.glow.setTint(color).setAlpha(t ? 0.2 + beat * 0.2 : 0.05);
      s.tag.setText(announce && t ? THREATS[t].label : '').setScale(1 + beat * 0.06);
    });
  }
}
