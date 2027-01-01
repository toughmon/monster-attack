/** Battlefield layout in the 1920x1080 design space. */
export const W = 1920;
export const H = 1080;
/** Stage art is shifted up so the front lane clears the card panel. */
export const BG_Y = -130;
export const PANEL_Y = 888;

export interface LaneDef {
  y: number;
  /** perspective scale of units standing on this lane */
  scale: number;
  /** monsters reaching this x hit the gate */
  gateX: number;
  spawnX: number;
}

export const LANES: readonly LaneDef[] = [
  { y: 540, scale: 0.86, gateX: 455, spawnX: 1700 },
  { y: 645, scale: 0.93, gateX: 365, spawnX: 1740 },
  { y: 800, scale: 1.05, gateX: 315, spawnX: 1810 },
];

export interface SlotDef {
  lane: number;
  x: number;
}

/** 2 columns x 3 lanes: even index = back row, odd = front row. */
export const SLOTS: readonly SlotDef[] = [
  { lane: 0, x: 610 },
  { lane: 0, x: 815 },
  { lane: 1, x: 530 },
  { lane: 1, x: 755 },
  { lane: 2, x: 455 },
  { lane: 2, x: 695 },
];
