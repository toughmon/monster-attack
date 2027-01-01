import type { MonsterId } from './monsters';

export interface SpawnGroup {
  id: MonsterId;
  lane: number;
  count: number;
  /** seconds between monsters in the group */
  gap: number;
  /** seconds after the wave starts */
  at: number;
}

type Sway = [x: number, y: number, w: number, h: number, amp: number, kind: 'tree' | 'cloth'];

/** How a stage is lit and what moves in it. Positions are in the 1936-wide stage art. */
export interface Mood {
  /** multiplied into every unit so they belong to the scene */
  light: number;
  /** footstep and impact dust */
  dust: number;
  torch: number;
  torches: [x: number, y: number][];
  sway: Sway[];
  clouds: boolean;
  rays: number;
  haze: number;
  hazeAlpha: number;
  weather: { texture: 'leaf' | 'flake' | 'glow'; count: number; size: [number, number]; tints: number[]; wind: number; fall: number; glow: boolean };
}

const MOODS: Record<'grassland' | 'canyon' | 'snow' | 'lava', Mood> = {
  grassland: {
    light: 0xfffaf0, dust: 0xe0b884, torch: 0xffa040, torches: [[304, 556], [84, 634]], clouds: true, rays: 0xfff0b8, haze: 0xffe9a8, hazeAlpha: 0.03,
    sway: [[575, 300, 220, 230, 7, 'tree'], [195, 205, 170, 150, 5, 'tree'], [1595, 320, 230, 250, 7, 'tree'], [560, 545, 170, 120, 4, 'tree'], [1460, 525, 160, 110, 4, 'tree'],
      [1245, 490, 110, 90, 3, 'tree'], [46, 480, 84, 260, 6, 'cloth'], [320, 450, 64, 200, 5, 'cloth'], [402, 46, 80, 60, 6, 'cloth']],
    weather: { texture: 'leaf', count: 26, size: [9, 15], tints: [0xa8d05a, 0xd8e070, 0xffffff, 0xf0c860], wind: -46, fall: 34, glow: false },
  },
  canyon: {
    light: 0xffe2c0, dust: 0xf0a860, torch: 0xff8a30, torches: [[308, 576], [88, 648]], clouds: false, rays: 0xffb060, haze: 0xff9040, hazeAlpha: 0.045,
    sway: [[48, 474, 84, 260, 6, 'cloth'], [332, 450, 64, 190, 5, 'cloth'], [404, 38, 80, 60, 6, 'cloth']],
    weather: { texture: 'flake', count: 46, size: [5, 11], tints: [0xffd9a0, 0xffc080, 0xffe8c8], wind: -150, fall: 8, glow: false },
  },
  snow: {
    light: 0xe8f2ff, dust: 0xf2faff, torch: 0xffc070, torches: [[300, 572], [92, 636]], clouds: false, rays: 0, haze: 0x90c8ff, hazeAlpha: 0.04,
    sway: [[560, 420, 230, 270, 4, 'tree'], [1540, 420, 180, 260, 4, 'tree'], [48, 480, 84, 260, 5, 'cloth'], [320, 446, 64, 190, 5, 'cloth'], [394, 54, 90, 60, 6, 'cloth']],
    weather: { texture: 'flake', count: 110, size: [6, 15], tints: [0xffffff, 0xe6f4ff], wind: -60, fall: 92, glow: false },
  },
  lava: {
    light: 0xffd0bc, dust: 0x8a5a58, torch: 0xff6a20, torches: [[318, 580], [106, 664], [500, 528]], clouds: false, rays: 0, haze: 0xff3010, hazeAlpha: 0.04,
    sway: [[54, 486, 90, 250, 6, 'cloth'], [326, 462, 60, 170, 5, 'cloth'], [420, 350, 46, 130, 4, 'cloth'], [290, 120, 120, 80, 6, 'cloth'], [416, 68, 100, 70, 6, 'cloth']],
    weather: { texture: 'glow', count: 60, size: [8, 20], tints: [0xff7a28, 0xffb040, 0xff4a18], wind: -24, fall: -70, glow: true },
  },
};

export interface StageDef {
  id: string;
  name: string;
  subtitle: string;
  bg: string;
  mood: Mood;
  /** multipliers on monster stats */
  power: { hp: number; atk: number };
  recommend: number;
  clearGold: number;
  terrain?: { kind: 'ice'; x0: number; x1: number; slow: number };
  waves: SpawnGroup[][];
  /** shown on the stage card */
  cast: MonsterId[];
}

const g = (id: MonsterId, lane: number, count = 1, gap = 1.1, at = 0): SpawnGroup => ({ id, lane, count, gap, at });
/** same group on all three lanes */
const all = (id: MonsterId, count = 1, gap = 1.1, at = 0) => [0, 1, 2].map((l) => g(id, l, count, gap, at));

export const STAGES: StageDef[] = [
  {
    id: 'grassland', name: '초원 성문', subtitle: '평화롭던 들판에 포털이 열렸다', bg: 'bg-grassland', mood: MOODS.grassland,
    power: { hp: 1.4, atk: 1.7 }, recommend: 1, clearGold: 220, cast: ['slime', 'goblin', 'skeleton', 'orc', 'mimic'],
    waves: [
      [g('slime', 1, 4, 1.6)],
      [g('slime', 0, 3, 1.4), g('slime', 2, 3, 1.4, 2)],
      [g('goblin', 1, 3, 1.0), g('slime', 2, 4, 1.0, 1)],
      [g('skeleton', 1, 3, 1.6), g('slime', 0, 4, 1.0, 1), g('goblin', 2, 2, 1, 5)],
      [g('skeleton', 0, 3, 1.5), g('skeleton', 2, 3, 1.5, 1), g('mimic', 1, 1, 1, 6)],
      [g('orc', 1, 2, 4), g('slime', 0, 5, 0.8, 2), g('slime', 2, 5, 0.8, 3)],
      [...all('goblin', 3, 0.8), g('skeleton', 1, 4, 1.2, 4), g('mimic', 0, 1, 1, 6), g('mimic', 2, 1, 1, 8)],
      [g('orc', 0, 1), g('orc', 2, 1, 1, 1), ...all('slime', 4, 0.8, 3), g('skeleton', 1, 4, 1.2, 6), g('orc', 1, 2, 3, 11), ...all('goblin', 2, 0.7, 14), g('mimic', 1, 1, 1, 18)],
    ],
  },
  {
    id: 'canyon', name: '황혼 협곡', subtitle: '노을 속에서 날개 소리가 들린다', bg: 'bg-canyon', mood: MOODS.canyon,
    power: { hp: 2.0, atk: 2.7 }, recommend: 3, clearGold: 380, cast: ['harpy', 'goblin', 'golem', 'dark-mage', 'wyvern'],
    waves: [
      [g('harpy', 1, 3, 1.4), g('slime', 2, 4, 1)],
      [g('harpy', 0, 3, 1.2), g('skeleton', 1, 3, 1.3), g('goblin', 2, 3, 1, 3)],
      [g('golem', 1, 1), g('harpy', 2, 4, 1, 2), g('goblin', 0, 3, 1, 4)],
      [g('dark-mage', 0, 2, 2), g('skeleton', 1, 4, 1.1), g('skeleton', 2, 3, 1.2, 2)],
      [...all('harpy', 3, 1.0), g('mimic', 1, 1, 1, 4), g('orc', 2, 1, 1, 3)],
      [g('wyvern', 1, 1), g('goblin', 0, 4, 0.8, 2), g('skeleton', 2, 4, 1, 2)],
      [g('golem', 0, 1), g('golem', 2, 1, 1, 2), g('dark-mage', 1, 2, 2, 4), g('harpy', 1, 4, 0.9, 7)],
      [g('wyvern', 0, 1), g('wyvern', 2, 1, 1, 3), g('orc', 1, 2, 4, 1), ...all('goblin', 2, 0.8, 6), g('dark-mage', 1, 2, 1.5, 9)],
    ],
  },
  {
    id: 'snow', name: '설원 요새', subtitle: '얼음판에서는 누구도 서두를 수 없다', bg: 'bg-snow', mood: MOODS.snow,
    power: { hp: 2.45, atk: 3.6 }, recommend: 6, clearGold: 620, cast: ['skeleton', 'lich', 'hydra', 'golem', 'mimic'],
    terrain: { kind: 'ice', x0: 960, x1: 1380, slow: 0.6 },
    waves: [
      [...all('skeleton', 3, 1.2)],
      [g('lich', 1, 1), g('harpy', 0, 4, 1, 1), g('slime', 2, 6, 0.7, 2)],
      [g('golem', 0, 1), g('golem', 2, 1), g('goblin', 1, 5, 0.7, 4)],
      [g('hydra', 1, 1), g('dark-mage', 0, 2, 2, 3), g('dark-mage', 2, 2, 2, 4)],
      [g('wyvern', 0, 2, 4), g('mimic', 1, 2, 2, 2), g('skeleton', 2, 5, 1, 1)],
      [g('lich', 0, 1), g('lich', 2, 1, 1, 2), g('orc', 1, 3, 3, 1)],
      [...all('harpy', 4, 0.8), g('golem', 1, 2, 4, 2), g('goblin', 0, 4, 0.7, 7)],
      [g('hydra', 0, 1), g('hydra', 2, 1, 1, 4), g('lich', 1, 1, 1, 6), g('skeleton', 1, 5, 1, 9), g('wyvern', 1, 1, 1, 12)],
    ],
  },
  {
    id: 'lava', name: '용암 마왕성', subtitle: '마왕군 대장군이 직접 성문을 노린다', bg: 'bg-lava', mood: MOODS.lava,
    power: { hp: 2.55, atk: 3.7 }, recommend: 9, clearGold: 1000, cast: ['shadow-knight', 'wyvern', 'lich', 'hydra', 'boss'],
    waves: [
      [g('shadow-knight', 1, 1), g('skeleton', 0, 4, 1), g('skeleton', 2, 4, 1)],
      [g('wyvern', 0, 1), g('wyvern', 2, 1, 1, 2), g('goblin', 1, 6, 0.6, 2)],
      [g('golem', 1, 2, 3), g('dark-mage', 0, 2, 2, 2), g('dark-mage', 2, 2, 2, 3), g('mimic', 1, 1, 1, 8)],
      [g('shadow-knight', 0, 1), g('shadow-knight', 2, 1, 1, 2), g('harpy', 1, 6, 0.7, 4)],
      [g('hydra', 1, 1), g('lich', 0, 1, 1, 3), g('orc', 2, 3, 2, 2)],
      [...all('wyvern', 1, 1, 1), ...all('goblin', 3, 0.7, 5), g('mimic', 1, 2, 2, 8)],
      [g('hydra', 0, 1), g('hydra', 2, 1, 1, 3), g('shadow-knight', 1, 2, 4, 5), g('dark-mage', 1, 2, 2, 9)],
      [g('boss', 1, 1), ...all('skeleton', 3, 1.5, 6), g('harpy', 0, 4, 1, 16), g('harpy', 2, 4, 1, 18), g('shadow-knight', 1, 1, 1, 28)],
    ],
  },
];
