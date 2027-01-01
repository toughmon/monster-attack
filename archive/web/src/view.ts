import Phaser from 'phaser';
import { H, W } from './data/field';

/**
 * The game is laid out in 1920x1080 units but rendered at the screen's real
 * pixel density, otherwise everything is blurry on anything above full HD.
 */
const pixels = () => Math.min((window.innerWidth * window.devicePixelRatio) / W, (window.innerHeight * window.devicePixelRatio) / H);
/** phones have dense screens but modest GPUs */
const LIMIT = window.matchMedia('(pointer: coarse)').matches ? 1.5 : 2;
export const RES = Math.min(LIMIT, Math.max(1, Math.ceil(pixels() * 4) / 4));

/** Call first in every scene: makes the camera show the 1920x1080 design area. */
export function fitCamera(scene: Phaser.Scene): void {
  scene.cameras.main.setZoom(RES).centerOn(W / 2, H / 2);
}
