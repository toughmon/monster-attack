import '@fontsource/black-han-sans/index.css';
import '@fontsource/do-hyeon/index.css';
import Phaser from 'phaser';
import { H, W } from './data/field';
import { BattleScene } from './scenes/battle/battle-scene';
import { BootScene } from './scenes/boot';
import { PartyScene } from './scenes/party';
import { StagesScene } from './scenes/stages';
import { TitleScene } from './scenes/title';
import { RES } from './view';

const game = new Phaser.Game({
  type: Phaser.WEBGL,
  parent: 'game',
  backgroundColor: '#0a1230',
  scale: { mode: Phaser.Scale.FIT, autoCenter: Phaser.Scale.CENTER_BOTH, width: W * RES, height: H * RES },
  render: { antialias: true, mipmapFilter: 'LINEAR_MIPMAP_LINEAR', powerPreference: 'high-performance' },
  input: { activePointers: 2 },
  banner: false,
  scene: [BootScene, TitleScene, StagesScene, PartyScene, BattleScene],
});

if (import.meta.env.DEV) (window as unknown as { game: Phaser.Game }).game = game;
