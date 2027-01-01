export type HeroId =
  | 'swordsman'
  | 'paladin'
  | 'mage'
  | 'elf-archer'
  | 'dwarf-cannoneer'
  | 'assassin'
  | 'priestess'
  | 'druid';

export type AttackKind = 'slash' | 'bash' | 'fire' | 'arrow' | 'cannon' | 'stab' | 'holy' | 'vine';

export interface HeroDef {
  id: HeroId;
  name: string;
  role: string;
  color: number;
  hp: number;
  atk: number;
  /** seconds between basic attacks */
  interval: number;
  range: number;
  /** how many lanes up/down a basic attack can reach */
  laneReach: number;
  hitsAir: boolean;
  /** fraction of incoming damage ignored */
  guard: number;
  attack: AttackKind;
  /** preferred default row */
  row: 'front' | 'back';
  skill: { name: string; desc: string; cooldown: number };
  ult: { name: string; desc: string; icon: string };
}

const list: HeroDef[] = [
  {
    id: 'swordsman', name: '용사', role: '근접 딜러', color: 0xd8432f,
    hp: 900, atk: 58, interval: 0.9, range: 210, laneReach: 0, hitsAir: false, guard: 0.1, attack: 'slash', row: 'front',
    skill: { name: '회전 베기', desc: '주변 레인의 지상 몬스터를 모두 베고 밀쳐낸다', cooldown: 10 },
    ult: { name: '성검 낙하', desc: '가장 강한 적에게 성검을 떨어뜨려 큰 피해', icon: 'fx-holy-sword' },
  },
  {
    id: 'paladin', name: '성기사', role: '탱커', color: 0xe8c65a,
    hp: 1500, atk: 34, interval: 1.2, range: 200, laneReach: 0, hitsAir: false, guard: 0.3, attack: 'bash', row: 'front',
    skill: { name: '보호막', desc: '아군 전원에게 8초 동안 보호막', cooldown: 14 },
    ult: { name: '빛의 성역', desc: '6초 동안 아군과 성문이 피해를 받지 않는다', icon: 'fx-sanctuary' },
  },
  {
    id: 'mage', name: '마법사', role: '광역 마법', color: 0x3f78d8,
    hp: 520, atk: 52, interval: 1.5, range: 640, laneReach: 1, hitsAir: true, guard: 0, attack: 'fire', row: 'back',
    skill: { name: '화염구', desc: '몬스터가 가장 많이 모인 곳에 화염구 폭발', cooldown: 11 },
    ult: { name: '메테오', desc: '넓은 범위에 운석을 떨어뜨린다', icon: 'fx-meteor' },
  },
  {
    id: 'elf-archer', name: '엘프 궁수', role: '원거리·대공', color: 0x4f9c4a,
    hp: 560, atk: 36, interval: 0.62, range: 760, laneReach: 2, hitsAir: true, guard: 0, attack: 'arrow', row: 'back',
    skill: { name: '관통 화살', desc: '한 레인의 모든 적을 꿰뚫는다. 비행에 강하다', cooldown: 9 },
    ult: { name: '화살 비', desc: '전장 전체에 화살을 퍼붓는다', icon: 'fx-arrow-rain' },
  },
  {
    id: 'dwarf-cannoneer', name: '드워프 포수', role: '장갑 파괴', color: 0xe08a34,
    hp: 760, atk: 92, interval: 2.0, range: 640, laneReach: 1, hitsAir: false, guard: 0.1, attack: 'cannon', row: 'back',
    skill: { name: '산탄포', desc: '앞쪽 넓은 범위를 쏘고 밀쳐낸다. 장갑 무시', cooldown: 12 },
    ult: { name: '거대 포탄', desc: '큰 폭발을 일으키고 장갑을 부순다', icon: 'fx-explosion' },
  },
  {
    id: 'assassin', name: '암살자', role: '단일 폭딜', color: 0x8a5cc8,
    hp: 620, atk: 46, interval: 0.55, range: 200, laneReach: 0, hitsAir: false, guard: 0, attack: 'stab', row: 'front',
    skill: { name: '그림자 급소', desc: '위험한 적에게 순간이동해 급소를 찌른다', cooldown: 8 },
    ult: { name: '그림자 난무', desc: '전장을 누비며 강한 적부터 연속으로 벤다', icon: 'fx-shadow-slash' },
  },
  {
    id: 'priestess', name: '사제', role: '회복·지원', color: 0x62c9ae,
    hp: 600, atk: 30, interval: 1.3, range: 600, laneReach: 1, hitsAir: true, guard: 0, attack: 'holy', row: 'back',
    skill: { name: '파티 회복', desc: '아군 전원의 체력을 회복한다', cooldown: 13 },
    ult: { name: '부활의 빛', desc: '쓰러진 아군을 일으키고 공격력을 높인다', icon: 'fx-resurrection' },
  },
  {
    id: 'druid', name: '드루이드', role: '소환·둔화', color: 0x8fa63c,
    hp: 720, atk: 40, interval: 1.1, range: 430, laneReach: 1, hitsAir: false, guard: 0.05, attack: 'vine', row: 'back',
    skill: { name: '곰 소환', desc: '위험한 레인에 길을 막는 곰을 부른다', cooldown: 15 },
    ult: { name: '숲의 분노', desc: '뿌리로 모든 몬스터를 묶는다', icon: 'fx-roots' },
  },
];

export const HEROES = Object.fromEntries(list.map((h) => [h.id, h])) as Record<HeroId, HeroDef>;
export const HERO_IDS = list.map((h) => h.id);
export const DEFAULT_PARTY: HeroId[] = ['swordsman', 'paladin', 'mage', 'elf-archer', 'priestess'];

export const MAX_LEVEL = 20;
export const levelScale = (level: number) => 1 + (level - 1) * 0.12;
export const levelCost = (level: number) => Math.round((45 * level ** 1.2) / 5) * 5;
