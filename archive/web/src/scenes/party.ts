import Phaser from 'phaser';
import { sfx } from '../audio/sfx';
import { H, W } from '../data/field';
import { HERO_IDS, HEROES, levelCost, levelScale, MAX_LEVEL, type HeroId } from '../data/heroes';
import { MONSTERS } from '../data/monsters';
import { STAGES } from '../data/stages';
import { save } from '../save';
import { BOLD, Button, GOLD, goldCounter, goTo, label, MUTED, panel, tappable, toast } from '../ui/kit';
import { fitCamera } from '../view';
import { fitUnit, livingUnit } from './battle/unit-view';

const PARTY_SIZE = 5;

export class PartyScene extends Phaser.Scene {
  private stageIndex = 0;
  private party: HeroId[] = [];
  private focus: HeroId = 'swordsman';
  private cards = new Map<HeroId, { frame: Phaser.GameObjects.Rectangle; badge: Phaser.GameObjects.Container; num: Phaser.GameObjects.Text; level: Phaser.GameObjects.Text }>();
  private tick: ((t: number, dt: number) => void) | null = null;
  private detail!: Phaser.GameObjects.Container;
  private gold!: Phaser.GameObjects.Text;
  private go!: Button;

  constructor() {
    super('party');
  }

  init(data: { stage: number }): void {
    this.stageIndex = data.stage;
  }

  create(): void {
    const stage = STAGES[this.stageIndex];
    this.cards.clear();
    this.tick = null;
    this.party = [...save.party];
    this.focus = this.party[0];
    fitCamera(this);
    this.cameras.main.fadeIn(200, 8, 14, 38);
    this.add.image(W / 2, BG_CENTER, stage.bg).setDisplaySize(1936, 1082).setTint(0x4a5478);
    new Button(this, 130, 76, 190, 92, '뒤로', 'panel', () => goTo(this, 'stages'), 34);
    label(this, 640, 78, '용사 파티 편성', { size: 56, font: BOLD, stroke: 8 });
    this.gold = goldCounter(this, W - 175, 76, save.gold);

    HERO_IDS.forEach((id, i) => this.makeCard(id, 165 + (i % 4) * 285, 300 + Math.floor(i / 4) * 330));

    // who is coming, and who answers them
    panel(this, 592, 940, 1130, 210);
    label(this, 70, 868, `${stage.name}의 적`, { size: 28, color: GOLD, origin: [0, 0.5] });
    stage.cast.forEach((m, k) => {
      const x = 160 + k * 216;
      fitUnit(this, x - 46, 1000, `monster-${m}`, 84, 92);
      label(this, x + 6, 940, MONSTERS[m].name, { size: 25, origin: [0, 0.5] });
      label(this, x + 6, 976, MONSTERS[m].counter, { size: 22, color: '#9dff9a', origin: [0, 0.5] });
    });

    panel(this, 1540, 500, 690, 690);
    this.detail = this.add.container(1540, 500);
    this.go = new Button(this, 1540, 948, 690, 170, '', 'btn-gold', () => {
      if (this.party.length < PARTY_SIZE) return toast(this, `영웅 ${PARTY_SIZE}명을 골라 주세요`, 800, 900);
      this.commit();
      goTo(this, 'battle', { stage: this.stageIndex });
    }, 64);
    this.refresh();
  }

  override update(time: number, delta: number): void {
    this.tick?.(time / 1000, Math.min(delta, 50) / 1000);
  }

  private commit(): void {
    // keep the saved formation when only the order of picking changed
    const same = this.party.length === save.party.length && this.party.every((h) => save.party.includes(h));
    if (!same) save.setParty(this.party);
  }

  private makeCard(id: HeroId, x: number, y: number): void {
    const def = HEROES[id];
    const frame = this.add.rectangle(0, 0, 262, 306, 0x14224f).setStrokeStyle(5, 0x3d548f);
    const face = this.add.image(0, -42, 'ui', `face-${id}`).setDisplaySize(206, 206);
    const level = label(this, 96, 40, '', { size: 30, font: BOLD, stroke: 7, origin: [1, 0.5] });
    const name = label(this, 0, 88, def.name, { size: 34, font: BOLD });
    const role = label(this, 0, 126, def.role, { size: 24, color: MUTED });
    const num = label(this, 0, -1, '', { size: 34, font: BOLD, color: '#3a2200' });
    const badge = this.add.container(-104, -126, [this.add.circle(0, 0, 30, 0xffd34a).setStrokeStyle(4, 0x3a2200), num]);
    const c = this.add.container(x, y, [frame, face, level, name, role, badge]).setSize(262, 306);
    tappable(c, () => {
      if (this.focus === id) this.toggle(id);
      this.focus = id;
      this.refresh();
    });
    this.cards.set(id, { frame, badge, num, level });
  }

  private toggle(id: HeroId): void {
    const at = this.party.indexOf(id);
    if (at >= 0) this.party.splice(at, 1);
    else if (this.party.length < PARTY_SIZE) this.party.push(id);
    else toast(this, '파티가 가득 찼어요. 먼저 한 명을 빼 주세요', 800, 1000);
    this.refresh();
  }

  private refresh(): void {
    for (const [id, c] of this.cards) {
      const at = this.party.indexOf(id);
      c.badge.setVisible(at >= 0);
      c.num.setText(String(at + 1));
      c.level.setText(`Lv.${save.level(id)}`);
      c.frame.setStrokeStyle(id === this.focus ? 8 : 5, id === this.focus ? 0xffffff : at >= 0 ? 0xffd34a : 0x3d548f).setFillStyle(at >= 0 ? 0x2c4288 : 0x14224f);
    }
    this.gold.setText(save.gold.toLocaleString());
    const full = this.party.length === PARTY_SIZE;
    this.go.text.setText(full ? '출전!' : `${this.party.length} / ${PARTY_SIZE}명 선택`);
    this.go.setSkin(full ? 'btn-gold' : 'btn-gray');
    this.drawDetail();
  }

  private drawDetail(): void {
    const d = this.detail.removeAll(true);
    const def = HEROES[this.focus];
    const lv = save.level(this.focus);
    const k = levelScale(lv);
    const cost = levelCost(lv);
    const maxed = lv >= MAX_LEVEL;
    const inParty = this.party.includes(this.focus);
    const hero = livingUnit(this, -200, 42, `hero-${this.focus}`, 290);
    this.tick = hero.tick;
    d.add([
      this.add.image(-200, -60, 'glow').setDisplaySize(400, 440).setTint(def.color).setAlpha(0.6),
      ...hero.parts,
      label(this, -20, -270, def.name, { size: 58, font: BOLD, origin: [0, 0.5] }),
      label(this, -16, -214, `${def.role}   Lv.${lv}`, { size: 30, color: GOLD, origin: [0, 0.5] }),
      label(this, -16, -150, `체력 ${Math.round(def.hp * k)}`, { size: 32, origin: [0, 0.5] }),
      label(this, -16, -106, `공격 ${Math.round(def.atk * k)}`, { size: 32, origin: [0, 0.5] }),
      label(this, -16, -62, `공중 공격 ${def.hitsAir ? '가능' : '불가'}`, { size: 32, color: def.hitsAir ? '#9dff9a' : '#ffb0a0', origin: [0, 0.5] }),
      label(this, -310, 84, `스킬  ${def.skill.name}`, { size: 30, color: '#8fd0ff', origin: [0, 0.5] }),
      label(this, -310, 122, def.skill.desc, { size: 26, origin: [0, 0.5] }),
      label(this, -310, 172, `궁극기  ${def.ult.name}`, { size: 30, color: GOLD, origin: [0, 0.5] }),
      label(this, -310, 210, def.ult.desc, { size: 26, origin: [0, 0.5] }),
      new Button(this, -165, 284, 300, 96, inParty ? '파티에서 빼기' : '파티에 넣기', inParty ? 'btn-gray' : 'btn-blue', () => this.toggle(this.focus), 34),
      new Button(this, 165, 284, 300, 96, maxed ? '최고 레벨' : `강화  ${cost}`, 'btn-green', () => {
        if (maxed) return;
        if (!save.levelUp(this.focus)) return toast(this, '골드가 부족해요. 스테이지에서 모아 오세요', 800, 1000);
        sfx('level');
        this.cameras.main.flash(120, 255, 230, 150);
        this.refresh();
      }, 34).setEnabled(!maxed && save.gold >= cost),
    ]);
  }
}

const BG_CENTER = H / 2;
