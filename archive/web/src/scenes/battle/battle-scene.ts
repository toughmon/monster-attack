import Phaser from 'phaser';
import { sfx } from '../../audio/sfx';
import { H, LANES, SLOTS, W } from '../../data/field';
import { MONSTERS } from '../../data/monsters';
import { STAGES, type StageDef } from '../../data/stages';
import { save } from '../../save';
import { Battle, type Ally, type BattleEvent } from '../../sim/battle';
import { BOLD, Button, GOLD, goTo, label, panel, tappable, toast } from '../../ui/kit';
import { fitCamera } from '../../view';
import { Fx } from './fx';
import { Hud, Portals } from './hud';
import { UnitView } from './unit-view';
import { World } from './world';

const STEP = 1 / 60;
const OVERLAY = 6000;

export class BattleScene extends Phaser.Scene {
  private stageIndex = 0;
  private stage!: StageDef;
  private battle!: Battle;
  private views = new Map<number, UnitView>();
  private fx!: Fx;
  private world!: World;
  /** hit-stop: seconds the action holds still so a blow lands */
  private freeze = 0;
  private freezeCd = 0;
  private hud!: Hud;
  private portals!: Portals;
  private selected!: Ally;
  private marker!: Phaser.GameObjects.Image;
  private slots: { ring: Phaser.GameObjects.Image; slot: number }[] = [];
  /** slot markers stay lit until this scene time */
  private slotsUntil = 0;
  private dome!: Phaser.GameObjects.Image;
  private vignette!: Phaser.GameObjects.Image;
  private crystalGlow!: Phaser.GameObjects.Image;
  private bannerBox: Phaser.GameObjects.Container | null = null;
  private hint: Phaser.GameObjects.Text | Phaser.GameObjects.Container | null = null;
  private speed = 1;
  private paused = false;
  private slowmo = 0;
  private acc = 0;
  private clock = 0;
  private ended = false;

  constructor() {
    super('battle');
  }

  init(data: { stage: number }): void {
    this.stageIndex = data.stage;
    this.stage = STAGES[data.stage];
  }

  create(): void {
    Object.assign(this, { paused: false, slowmo: 0, acc: 0, clock: 0, ended: false, slotsUntil: 0, freeze: 0, freezeCd: 0, slots: [], hint: null, bannerBox: null });
    this.views.clear();
    fitCamera(this);
    this.cameras.main.fadeIn(220, 8, 14, 38);
    this.battle = new Battle(this.stage, save.party.map((hero, i) => ({ hero, level: save.level(hero), slot: save.slots[i] })), Date.now() & 0xffff);
    this.fx = new Fx(this, this.stage.mood.dust);
    this.world = new World(this, this.stage.bg, this.stage.mood);
    if (this.stage.terrain) this.drawIce(this.stage.terrain);
    this.portals = new Portals(this, LANES);
    this.add.image(176, 868, 'ui', 'pedestal').setDepth(870);
    this.crystalGlow = this.add.image(184, 690, 'glow').setDisplaySize(260, 300).setTint(0x4ab8ff).setBlendMode(Phaser.BlendModes.ADD).setDepth(871);
    this.dome = this.add.image(560, 850, 'fx', 'fx-sanctuary').setDepth(2900).setScale(2.5, 1.7).setVisible(false);
    this.vignette = this.add.image(W / 2, H / 2, 'vignette').setDisplaySize(W, H).setTint(0xff2020).setDepth(4300).setAlpha(0);

    SLOTS.forEach((s, slot) => {
      const ring = this.add.image(s.x, LANES[s.lane].y, 'bubble').setDisplaySize(170 * LANES[s.lane].scale, 52 * LANES[s.lane].scale).setDepth(4);
      tappable(ring, () => this.tapSlot(slot));
      ring.input!.hitArea = new Phaser.Geom.Rectangle(0, -260, 200, 480); // a whole standing hero is the target
      this.slots.push({ ring, slot });
    });
    this.marker = this.add.image(0, 0, 'bubble').setTint(0xffd873).setDepth(5);

    for (const a of this.battle.allies) this.addView(a);
    this.hud = new Hud(this, this.battle, this.stage.name, {
      select: (a) => this.select(a, true),
      skill: (a) => this.useSkill(a),
      ult: () => this.useUlt(),
      pause: () => this.openPause(),
      speed: () => this.hud.setSpeed((this.speed = this.speed === 1 ? 2 : 1)),
      start: () => {
        this.hint?.destroy();
        this.hint = null;
        this.slotsUntil = 0;
        this.battle.start();
      },
    });
    this.hud.setSpeed(this.speed);
    this.select(this.battle.heroes[0], false);
    if (this.stageIndex === 0) this.hint = label(this, 1180, 350, '영웅을 누른 뒤 원하는 자리를 누르면 위치를 바꿀 수 있어요', { size: 32, stroke: 7 }).setDepth(4400);

    const hide = () => !this.ended && this.battle.phase !== 'ready' && this.openPause();
    this.game.events.on(Phaser.Core.Events.HIDDEN, hide);
    this.events.once(Phaser.Scenes.Events.SHUTDOWN, () => this.game.events.off(Phaser.Core.Events.HIDDEN, hide));
  }

  private drawIce(t: NonNullable<StageDef['terrain']>): void {
    for (const l of LANES) {
      const ice = this.add.image((t.x0 + t.x1) / 2, l.y + 6, 'bubble').setDisplaySize(t.x1 - t.x0, 74 * l.scale).setTint(0x7fd0ff).setAlpha(0.9).setDepth(2);
      this.tweens.add({ targets: ice, alpha: 0.55, duration: 1500, yoyo: true, repeat: -1 });
    }
  }

  private addView(u: Ally | Battle['mobs'][number]): UnitView {
    const prefix = 'def' in u ? `monster-${u.def.id}` : u.hero ? `hero-${u.hero.id}` : 'hero-druid-bear';
    const v = new UnitView(this, u, prefix, { step: (x, y, w) => this.fx.dust(x, y, w), strike: (who, pose) => this.strike(who, pose) });
    v.light = this.stage.mood.light;
    this.views.set(u.id, v);
    return v;
  }

  // ------------------------------------------------------------- commands

  private select(a: Ally, showSlots: boolean): void {
    this.selected = a;
    this.hud.selected(a);
    if (showSlots) this.slotsUntil = this.clock + 4;
  }

  private tapSlot(slot: number): void {
    const here = this.battle.heroes.find((h) => h.slot === slot);
    if (this.clock > this.slotsUntil) {
      if (here) this.select(here, true);
      return;
    }
    if (here === this.selected) return void (this.slotsUntil = 0);
    const before = [this.selected, here].filter((h): h is Ally => !!h);
    before.forEach((h) => this.views.get(h.id)?.startWalk());
    if (!this.battle.moveHero(this.selected.id, slot)) return toast(this, this.selected.dead ? '쓰러진 영웅은 옮길 수 없어요' : '잠시 후에 다시 옮길 수 있어요', 800, 700);
    this.slotsUntil = 0;
    save.setSlots(save.party.map((id) => this.battle.heroes.find((h) => h.hero!.id === id)!.slot));
  }

  private useSkill(a: Ally): void {
    if (this.paused || this.ended) return;
    if (this.battle.castSkill(a.id)) {
      sfx('skill');
      if (this.hint) {
        this.hint.destroy();
        this.hint = null;
      }
    } else if (this.battle.skillReady(a)) toast(this, a.hero!.id === 'priestess' ? '다친 아군이 없어요' : '닿는 적이 없어요', 800, 600);
  }

  private useUlt(): void {
    if (this.paused || this.ended) return;
    const a = this.selected;
    if (this.battle.ult < 100) return;
    if (a.dead) return toast(this, '쓰러진 영웅은 궁극기를 쓸 수 없어요. 다른 영웅을 선택하세요', 800, 1000);
    if (!this.battle.castUlt(a.id)) toast(this, '지금은 쓸 수 없어요', 800, 600);
  }

  // ----------------------------------------------------------------- loop

  override update(_time: number, deltaMs: number): void {
    const real = Math.min(deltaMs / 1000, 0.05);
    this.clock += real;
    this.slowmo = Math.max(0, this.slowmo - real);
    this.freeze -= real;
    this.freezeCd -= real;
    const dt = this.paused ? 0 : real * this.speed * (this.slowmo > 0 ? 0.25 / this.speed : this.freeze > 0 ? 0.06 : 1);
    this.acc += dt;
    while (this.acc >= STEP) {
      this.acc -= STEP;
      this.battle.step(STEP);
    }
    for (const e of this.battle.events.splice(0)) this.handle(e);
    for (const [id, v] of this.views) {
      v.update(dt);
      if (v.unit.dead && v.ally && !v.ally.hero) {
        v.destroy();
        this.views.delete(id);
      }
    }
    this.fx.update(dt);
    this.drawField();
    this.world.update(this.clock, this.paused ? 0 : real);
    this.hud.update(this.clock, real, this.selected);
    this.portals.update(this.clock, this.battle.forecast(), this.battle.phase === 'ready' || this.battle.phase === 'rest');
  }

  private drawField(): void {
    const b = this.battle;
    const v = this.views.get(this.selected.id)!;
    this.marker.setPosition(v.x, v.y).setDisplaySize((150 + Math.sin(this.clock * 5) * 8) * v.scale, 46 * v.scale);
    const lit = this.clock < this.slotsUntil;
    for (const { ring, slot } of this.slots) {
      const used = b.heroes.some((h) => h.slot === slot);
      ring.setAlpha(lit ? 0.75 + Math.sin(this.clock * 8) * 0.25 : b.phase === 'ready' ? 0.35 : 0.001).setTint(lit ? (used ? 0x6fb4ff : 0x8dff7a) : 0xffffff);
    }
    this.dome.setVisible(b.sanctuary > 0).setAlpha(Math.min(0.42, b.sanctuary) + Math.sin(this.clock * 4) * 0.05);
    this.crystalGlow.setAlpha(0.28 + Math.sin(this.clock * 2) * 0.1);
    this.vignette.alpha *= 0.93;
    if (b.gate <= 6 && b.phase === 'fight') this.vignette.alpha = Math.max(this.vignette.alpha, 0.14 + Math.sin(this.clock * 5) * 0.08);
  }

  private handle(e: BattleEvent): void {
    const { fx, views } = this;
    const v = 'id' in e ? views.get(e.id) : undefined;
    switch (e.t) {
      case 'spawn': {
        const m = this.battle.mobs.find((q) => q.id === e.id);
        if (m) {
          const nv = this.addView(m);
          fx.spark(nv.x, nv.y - 70, 3000, 0xb070ff, 5, 80);
        }
        break;
      }
      case 'pose':
        v?.setPose(e.pose);
        break;
      case 'shot': {
        const from = views.get(e.fromId);
        const to = views.get(e.toId);
        if (from && to) fx.shot(e, from, to);
        if (e.kind === 'arrow') sfx('arrow');
        break;
      }
      case 'hit': {
        const y = LANES[e.lane].y - (v ? v.mid * 1.5 : 110) - (!v && e.fly ? 90 : 0);
        fx.number(v?.x ?? e.x, y, e.amount, e.kind, e.weak);
        if (v && (e.kind === 'mob' || e.kind === 'hero')) {
          v.hit(e.amount > v.unit.maxHp * 0.05);
          if (!e.quiet) {
            const big = e.weak || e.amount > v.unit.maxHp * 0.2;
            const dir = e.kind === 'mob' ? 1 : -1;
            fx.impact(v.x - dir * 16, v.y - v.mid + Phaser.Math.Between(-18, 18), big ? 132 : 78, dir, e.kind === 'mob' ? 0xffffff : 0xffc0b0);
            if (big && e.kind === 'mob') this.hitStop(0.05);
            sfx('hit');
          }
        }
        break;
      }
      case 'blast':
        fx.blast(e);
        if (e.r > 150) this.hitStop(e.fx === 'fire' || e.fx === 'whirl' || e.fx === 'buckshot' ? 0.06 : 0.11);
        sfx(e.fx === 'meteor' || e.fx === 'giant-shell' || e.fx === 'holy-sword' ? 'bigboom' : 'boom');
        break;
      case 'incoming':
        fx.incoming(e);
        break;
      case 'pierce':
        fx.pierce(e.lane, e.x);
        break;
      case 'blink': {
        const to = views.get(e.toId);
        if (v && to) {
          fx.blink(v, to.x - 90, to.y);
          v.blink(to.x - 90 * to.scale, to.y + (to.mob?.def.fly ? -40 : 0));
          fx.slash(to);
        }
        break;
      }
      case 'slash':
        if (v) fx.slash(v);
        sfx('hit');
        break;
      case 'rain':
        fx.rain(e.dur);
        break;
      case 'roots':
        if (v) fx.roots(v, e.dur);
        break;
      case 'buff':
        if (e.fx === 'sanctuary') sfx('heal');
        else if (e.fx === 'revive') for (const h of this.battle.heroes) fx.buff('revive', views.get(h.id)!);
        else if (v) fx.buff(e.fx, v);
        if (e.fx !== 'sanctuary') sfx('heal');
        break;
      case 'summon': {
        const bear = this.battle.allies.find((a) => a.id === e.id);
        if (bear) {
          const nv = this.addView(bear);
          fx.spark(nv.x, nv.y - 50, 3000, 0xa8e060, 10, 110);
        }
        break;
      }
      case 'zap':
        if (v) fx.zap(v);
        break;
      case 'die':
        if (v) {
          fx.coin(v.x, v.y - v.mid, this.hud.coinAt.x, this.hud.coinAt.y, () => {
            this.hud.addGold(e.gold);
            sfx('coin');
          });
          fx.die(v);
          views.delete(e.id);
        } else this.hud.addGold(e.gold);
        break;
      case 'down':
        sfx('down');
        break;
      case 'revive':
        if (v) fx.buff('heal', v);
        break;
      case 'gate':
        if (e.blocked) fx.spark(LANES[e.lane].gateX - 40, LANES[e.lane].y - 80, 3000, 0xffe28a, 6, 90);
        else {
          this.vignette.alpha = 0.55;
          this.cameras.main.shake(110, 0.005);
          sfx('gate');
        }
        break;
      case 'wave':
        this.banner(`웨이브 ${e.index + 1}`, e.index + 1 === this.battle.waves ? '마지막 웨이브!' : '');
        sfx('wave');
        this.skillTip();
        break;
      case 'ult':
        this.slowmo = 0.5;
        this.cutIn(this.selected);
        sfx('ult');
        break;
      case 'boss':
        this.bossMoment(e.what, v);
        break;
      case 'end':
        this.ended = true;
        this.time.delayedCall(e.won ? 1100 : 700, () => this.showResult(e.won));
    }
  }

  private hitStop(t: number): void {
    if (this.freezeCd > 0) return; // crowds would turn it into stutter
    this.freeze = t;
    this.freezeCd = 0.3;
  }

  /** weapon trails, by how each fighter actually hits */
  private strike(v: UnitView, pose: 'attack' | 'skill'): void {
    const { fx } = this;
    const id = v.mob?.def.id ?? v.ally?.hero?.id ?? 'bear';
    const dir = v.mob ? -1 : 1;
    const ahead = v.x + dir * 104 * v.scale;
    switch (id) {
      case 'swordsman':
        if (pose === 'attack') fx.slashArc(v, 270, 0xfff6d8, { from: -1.5, to: 0.9 });
        break;
      case 'skeleton':
        fx.slashArc(v, 200, 0xf0e4d0);
        break;
      case 'shadow-knight':
        fx.slashArc(v, 320, 0xb9a0ff, { dur: 0.24 });
        break;
      case 'boss':
        fx.slashArc(v, 640, 0xff4a30, { from: -1.5, to: 1, dx: 90, dy: 50, dur: 0.3 });
        fx.debris(v.x - 190, v.y, 8, 0x6a4a48, 1.1);
        this.cameras.main.shake(160, 0.006);
        break;
      case 'assassin':
        fx.thrust(v, 0xe0c8ff, 2);
        break;
      case 'goblin':
        fx.thrust(v, 0xf0ffe0, 1);
        break;
      case 'harpy':
        for (let i = 0; i < 3; i++) fx.slashArc(v, 120, 0xffffff, { dx: 60, dy: (i - 1) * 18, from: -0.9, to: 0.6, dur: 0.16 });
        break;
      case 'paladin':
        fx.impact(ahead, v.y - v.mid, 130, 1, 0xfff0c0);
        break;
      case 'orc':
      case 'golem':
        fx.slashArc(v, id === 'orc' ? 290 : 320, 0xffe8c8, { from: -1.7, to: 0.9, dur: 0.22 });
        for (let i = 0; i < 4; i++) fx.dust(ahead, v.y, 1.1);
        fx.debris(ahead, v.y, 4, this.stage.mood.dust, 0.6);
        this.cameras.main.shake(80, 0.002);
        break;
      case 'bear':
        fx.slashArc(v, 190, 0xffe0b0, { from: -1.2, to: 0.7 });
        break;
      case 'druid':
        if (pose === 'attack') fx.slashArc(v, 330, 0xb8e070, { dx: 110, flat: 0.5, dur: 0.24 });
    }
  }

  // ------------------------------------------------------------ moments

  private skillTip(): void {
    if (this.stageIndex !== 0 || this.battle.wave !== 0 || !save.tip('skill')) return;
    this.time.delayedCall(4500, () => {
      const at = this.hud.skillButtonAt(this.battle.heroes[0]);
      if (!at || this.ended) return;
      const box = panel(this, 0, 0, 470, 84);
      const arrow = this.add.triangle(0, 52, 0, 0, 44, 0, 22, 30, 0xffd873);
      const t = this.add.container(at.x + 110, at.y - 168, [box, arrow.setX(-110), label(this, 0, -2, '금색으로 빛나면 스킬 준비 완료!', { size: 32, color: GOLD })]).setDepth(5200);
      this.hint = t;
      this.tweens.add({ targets: t, y: t.y + 12, duration: 420, yoyo: true, repeat: 11, onComplete: () => t.destroy() });
    });
  }

  private banner(title: string, sub: string): void {
    this.bannerBox?.destroy(); // a newer headline replaces the old one
    const t = label(this, 0, 0, title, { size: 84, font: BOLD, stroke: 14, color: GOLD });
    const s = label(this, 0, 74, sub, { size: 40, stroke: 8 });
    const c = this.add.container(W / 2, 330, [t, s]).setDepth(4350).setScale(1.5).setAlpha(0);
    this.bannerBox = c;
    c.once(Phaser.GameObjects.Events.DESTROY, () => this.tweens.killTweensOf(c));
    this.tweens.chain({
      targets: c,
      tweens: [{ alpha: 1, scale: 1, duration: 200, ease: 'Cubic.easeOut' }, { alpha: 0, delay: 800, duration: 250, onComplete: () => c.destroy() }],
    });
  }

  /** ultimate splash: a portrait strip while time slows down */
  private cutIn(a: Ally): void {
    const { color, ult, id } = a.hero!;
    const shade = this.add.rectangle(W / 2, H / 2, W, H, 0x050818, 0.55).setDepth(4250);
    const strip = this.add.rectangle(0, 0, W, 210, color, 0.85);
    const edge = [-105, 105].map((y) => this.add.rectangle(0, y, W, 6, 0xffe9b0));
    const face = this.add.image(-430, 0, 'ui', `face-${id}`).setDisplaySize(198, 198);
    const name = label(this, -290, 0, ult.name, { size: 104, font: BOLD, stroke: 16, origin: [0, 0.5] });
    const c = this.add.container(W / 2 - 500, 400, [strip, ...edge, face, name]).setDepth(4260).setAlpha(0);
    strip.x = edge[0].x = edge[1].x = 0;
    this.tweens.chain({
      targets: c,
      tweens: [
        { x: W / 2, alpha: 1, duration: 130, ease: 'Cubic.easeOut' },
        { x: W / 2 + 40, duration: 360 },
        { x: W / 2 + 600, alpha: 0, duration: 130, onComplete: () => c.destroy() },
      ],
    });
    this.tweens.add({ targets: shade, alpha: 0, delay: 430, duration: 200, onComplete: () => shade.destroy() });
  }

  private bossMoment(what: Extract<BattleEvent, { t: 'boss' }>['what'], v: UnitView | undefined): void {
    if (!v) return;
    if (what === 'windup') {
      this.fx.shockwave(v.x, v.y, 0xff3020);
      sfx('roar');
    } else if (what === 'slam') {
      this.fx.shockwave(LANES[1].gateX, LANES[1].y, 0xff5030);
      sfx('bigboom');
    } else if (what === 'stagger') {
      this.banner('저지 성공!', '대장군이 비틀거립니다');
      sfx('level');
    } else {
      this.fx.shockwave(v.x, v.y, 0xff1010);
      this.cameras.main.flash(260, 120, 0, 0);
      this.banner('대장군 분노!', '공격이 빨라집니다');
      sfx('roar');
    }
  }

  // ------------------------------------------------------------- overlays

  private overlay(w: number, h: number): Phaser.GameObjects.Container {
    const shade = this.add.rectangle(W / 2, H / 2, W, H, 0x050818, 0.68).setInteractive();
    return this.add.container(0, 0, [shade, panel(this, W / 2, H / 2, w, h)]).setDepth(OVERLAY);
  }

  private openPause(): void {
    if (this.paused || this.ended) return;
    this.paused = true;
    const o = this.overlay(620, 640);
    o.add([
      label(this, W / 2, 300, '일시정지', { size: 64, font: BOLD }),
      new Button(this, W / 2, 450, 460, 120, '계속하기', 'btn-green', () => {
        this.paused = false;
        o.destroy();
      }, 46),
      new Button(this, W / 2, 595, 460, 120, '다시 시작', 'btn-blue', () => this.scene.restart({ stage: this.stageIndex }), 46),
      new Button(this, W / 2, 740, 460, 120, '나가기', 'panel', () => goTo(this, 'stages'), 46),
    ]);
  }

  private showResult(won: boolean): void {
    const b = this.battle;
    // a lost run still pays for what was killed, so a wall is never a dead end
    const gold = b.gold + (won ? this.stage.clearGold : 0);
    const first = won && save.stars(this.stage.id) === 0;
    save.finish(this.stage.id, b.stars, gold);
    sfx(won ? 'win' : 'lose');
    const o = this.overlay(860, 720);
    o.add(label(this, W / 2, 270, won ? '성문을 지켜냈다!' : '성문이 무너졌다…', { size: 76, font: BOLD, color: won ? GOLD : '#ff9a8a', stroke: 12 }));
    if (won) {
      for (let i = 0; i < 3; i++) {
        const lit = i < b.stars;
        const star = this.add.image(W / 2 - 150 + i * 150, 420, 'ui', 'icon-star').setScale(lit ? 0 : 1.5);
        if (!lit) star.setTint(0x27345f).setTintMode(Phaser.TintModes.FILL);
        o.add(star);
        if (lit) this.tweens.add({ targets: star, scale: 1.6, delay: 200 + i * 220, duration: 300, ease: 'Back.easeOut', onStart: () => sfx('level') });
      }
    } else {
      o.add(label(this, W / 2, 405, this.advice(), { size: 34, wrap: 720 }));
    }
    o.add([
      this.add.image(W / 2 - 90, 556, 'ui', 'icon-coins').setScale(0.8),
      label(this, W / 2 - 40, 553, `+${gold.toLocaleString()}`, { size: 52, font: BOLD, origin: [0, 0.5] }),
      label(this, W / 2, 622, `웨이브 ${b.wave + 1}/${b.waves}   처치 ${b.kills}   남은 성문 ${b.gate}`, { size: 30 }),
    ]);
    const next = won && this.stageIndex + 1 < STAGES.length;
    o.add([
      new Button(this, W / 2 - 205, 770, 370, 120, won ? '다시 하기' : '재도전', 'btn-blue', () => goTo(this, 'party', { stage: this.stageIndex }), 44),
      new Button(this, W / 2 + 205, 770, 370, 120, next ? '다음 성문' : '스테이지', next ? 'btn-gold' : 'panel', () => (next ? goTo(this, 'party', { stage: this.stageIndex + 1 }) : goTo(this, 'stages')), 44),
    ]);
    if (first && next) toast(this, `${STAGES[this.stageIndex + 1].name} 개방!`, 120, 1800);
  }

  /** On defeat, name the monster that broke the gate and who beats it. */
  private advice(): string {
    if (this.battle.mobs.some((m) => m.boss)) return '대장군의 성문 강타는 기술을 몰아쳐 끊거나\n성기사의 빛의 성역으로 막을 수 있어요';
    const count = new Map<string, number>();
    for (const m of this.battle.mobs) if (m.atGate) count.set(m.def.id, (count.get(m.def.id) ?? 0) + m.def.gateDamage);
    const worst = [...count].sort((a, b) => b[1] - a[1])[0]?.[0] as keyof typeof MONSTERS | undefined;
    if (!worst) return '영웅을 강화하고 다시 도전해 보세요';
    return `${MONSTERS[worst].name}에게 뚫렸어요\n추천 카운터: ${MONSTERS[worst].counter}`;
  }
}
