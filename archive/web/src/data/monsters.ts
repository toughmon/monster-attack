import type { HeroId } from './heroes';

export type MonsterId =
  | 'slime' | 'goblin' | 'skeleton' | 'orc' | 'harpy' | 'mimic'
  | 'dark-mage' | 'golem' | 'wyvern' | 'lich' | 'hydra' | 'shadow-knight' | 'boss';

/** What the portal colour warns about. */
export type Threat = 'normal' | 'swift' | 'fly' | 'armor' | 'magic' | 'boss';

export const THREATS: Record<Threat, { label: string; color: number; rank: number }> = {
  normal: { label: '일반', color: 0xb070ff, rank: 0 },
  swift: { label: '돌파', color: 0xffd84a, rank: 1 },
  magic: { label: '마법', color: 0x5dff7a, rank: 2 },
  armor: { label: '장갑', color: 0xff9a3c, rank: 3 },
  fly: { label: '비행', color: 0x6fd4ff, rank: 4 },
  boss: { label: '보스', color: 0xff3a3a, rank: 5 },
};

export interface MonsterDef {
  id: MonsterId;
  name: string;
  threat: Threat;
  hp: number;
  atk: number;
  interval: number;
  speed: number;
  /** on-screen height of the move pose, before lane perspective */
  height: number;
  /** distance at which it stops to attack a hero */
  reach: number;
  gateDamage: number;
  gold: number;
  /** fraction of non-piercing damage ignored */
  armor?: number;
  fly?: boolean;
  /** walks past heroes, straight to the gate */
  rush?: boolean;
  /** may swap lanes: 'dodge' = when blocked, 'drift' = at random */
  laneShift?: 'dodge' | 'drift';
  /** shoots the weakest hero in reach from any lane */
  sniper?: boolean;
  /** attack hits every hero in its lane within reach */
  breath?: boolean;
  /** attack hits heroes on neighbouring lanes too */
  sweep?: boolean;
  summon?: { id: MonsterId; count: number; every: number };
  shield?: number;
  charge?: boolean;
  /** damage multipliers from the design doc's counter table */
  weakTo: Partial<Record<HeroId, number>>;
  counter: string;
}

const list: MonsterDef[] = [
  { id: 'slime', name: '슬라임', threat: 'normal', hp: 130, atk: 14, interval: 1.3, speed: 58, height: 118, reach: 100, gateDamage: 1, gold: 4,
    weakTo: { mage: 1.3, 'dwarf-cannoneer': 1.2 }, counter: '광역' },
  { id: 'goblin', name: '고블린 도적', threat: 'swift', hp: 150, atk: 17, interval: 0.9, speed: 118, height: 132, reach: 105, gateDamage: 1, gold: 7,
    laneShift: 'dodge', weakTo: { 'elf-archer': 1.5 }, counter: '궁수' },
  { id: 'skeleton', name: '해골 전사', threat: 'normal', hp: 260, atk: 24, interval: 1.2, speed: 62, height: 158, reach: 110, gateDamage: 1, gold: 7,
    weakTo: { swordsman: 1.5 }, counter: '용사' },
  { id: 'orc', name: '오크 투사', threat: 'normal', hp: 820, atk: 52, interval: 1.7, speed: 44, height: 186, reach: 125, gateDamage: 2, gold: 18,
    weakTo: { 'dwarf-cannoneer': 1.6 }, counter: '포수' },
  { id: 'harpy', name: '하피', threat: 'fly', hp: 210, atk: 20, interval: 1.2, speed: 92, height: 150, reach: 100, gateDamage: 1, gold: 9,
    fly: true, laneShift: 'drift', weakTo: { 'elf-archer': 1.8, mage: 1.5 }, counter: '궁수·마법사' },
  { id: 'mimic', name: '미믹', threat: 'swift', hp: 520, atk: 30, interval: 1.2, speed: 88, height: 140, reach: 100, gateDamage: 2, gold: 50,
    rush: true, weakTo: { assassin: 2.2 }, counter: '암살자' },
  { id: 'dark-mage', name: '다크메이지', threat: 'magic', hp: 320, atk: 46, interval: 2.1, speed: 50, height: 176, reach: 640, gateDamage: 1, gold: 14,
    sniper: true, weakTo: { assassin: 2.2, paladin: 1.5 }, counter: '암살자·성기사' },
  { id: 'golem', name: '석상 골렘', threat: 'armor', hp: 1050, atk: 64, interval: 2.1, speed: 33, height: 205, reach: 130, gateDamage: 3, gold: 26,
    armor: 0.65, weakTo: { 'dwarf-cannoneer': 1.6 }, counter: '포수' },
  { id: 'wyvern', name: '와이번', threat: 'fly', hp: 640, atk: 40, interval: 2.2, speed: 66, height: 178, reach: 330, gateDamage: 2, gold: 24,
    fly: true, breath: true, weakTo: { 'elf-archer': 1.8 }, counter: '궁수+사제' },
  { id: 'lich', name: '리치', threat: 'magic', hp: 900, atk: 48, interval: 2.4, speed: 38, height: 205, reach: 700, gateDamage: 2, gold: 32,
    sniper: true, summon: { id: 'skeleton', count: 2, every: 9 }, weakTo: { mage: 1.7 }, counter: '마법사 광역' },
  { id: 'hydra', name: '히드라', threat: 'normal', hp: 2100, atk: 42, interval: 1.6, speed: 32, height: 190, reach: 150, gateDamage: 3, gold: 45,
    sweep: true, weakTo: { mage: 1.4, 'dwarf-cannoneer': 1.3, druid: 1.5 }, counter: '광역+둔화' },
  { id: 'shadow-knight', name: '그림자 기사', threat: 'armor', hp: 1100, atk: 72, interval: 1.5, speed: 54, height: 192, reach: 130, gateDamage: 2, gold: 34,
    armor: 0.2, shield: 420, charge: true, weakTo: { paladin: 1.8, swordsman: 1.5 }, counter: '성기사+용사' },
  { id: 'boss', name: '마왕군 대장군', threat: 'boss', hp: 9500, atk: 80, interval: 2.0, speed: 20, height: 350, reach: 190, gateDamage: 3, gold: 300,
    armor: 0.15, sweep: true, weakTo: { assassin: 1.3 }, counter: '전원' },
];

export const MONSTERS = Object.fromEntries(list.map((m) => [m.id, m])) as Record<MonsterId, MonsterDef>;
