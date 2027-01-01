import Phaser from 'phaser';
import { H, W } from '../data/field';
import { MONSTERS } from '../data/monsters';
import { STAGES } from '../data/stages';
import { save } from '../save';
import { BOLD, Button, goldCounter, goTo, label, MUTED, panel, tappable, toast } from '../ui/kit';
import { fitCamera } from '../view';
import { fitUnit } from './battle/unit-view';

export class StagesScene extends Phaser.Scene {
  constructor() {
    super('stages');
  }

  create(): void {
    fitCamera(this);
    this.cameras.main.fadeIn(200, 8, 14, 38);
    this.add.image(W / 2, H / 2, 'bg-title').setDisplaySize(W, H).setTint(0x3c4668);
    new Button(this, 130, 76, 190, 92, '뒤로', 'panel', () => goTo(this, 'title'), 34);
    label(this, W / 2, 78, '어느 성문을 지킬까요?', { size: 56, font: BOLD, stroke: 8 });
    goldCounter(this, W - 175, 76, save.gold);

    STAGES.forEach((s, i) => {
      const open = save.unlocked(i);
      const card = this.add.container(270 + i * 460, 590);
      card.add(panel(this, 0, 0, 430, 800));
      const art = this.add.image(0, -270, s.bg);
      art.setScale(384 / art.width);
      card.add(art);
      card.add(label(this, 0, -128, `${i + 1}. ${s.name}`, { size: 44, font: BOLD }));
      card.add(label(this, 0, -68, s.subtitle, { size: 25, color: MUTED, wrap: 370 }));
      for (let k = 0; k < 3; k++) {
        const star = this.add.image(-86 + k * 86, 20, 'ui', 'icon-star').setScale(0.85);
        if (k >= save.stars(s.id)) star.setTint(0x27345f).setTintMode(Phaser.TintModes.FILL);
        card.add(star);
      }
      card.add(label(this, 0, 96, `추천 레벨 ${s.recommend}   웨이브 ${s.waves.length}`, { size: 28 }));
      s.cast.forEach((m, k) => {
        const x = (k - (s.cast.length - 1) / 2) * 78;
        card.add(fitUnit(this, x, 222, `monster-${m}`, 74, 92));
        card.add(label(this, x, 246, MONSTERS[m].name.split(' ')[0], { size: 17, color: MUTED }));
      });
      const go = panel(this, 0, 326, 330, 96, open ? 'btn-green' : 'btn-gray');
      card.add([go, label(this, 0, 324, open ? '선택' : '잠김', { size: 42, font: BOLD, stroke: 6 })]);
      if (!open) art.setTint(0x555a70);
      card.setSize(430, 800);
      tappable(card, () => (open ? goTo(this, 'party', { stage: i }) : toast(this, `${STAGES[i - 1].name}을(를) 먼저 지켜내세요`, 900)), () => open);
    });
  }
}
