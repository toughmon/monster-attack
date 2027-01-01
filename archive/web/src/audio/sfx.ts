/** Small synthesised sound set: the asset pack has no audio yet. */
import { save } from '../save';

type Name = 'tap' | 'deny' | 'hit' | 'arrow' | 'boom' | 'bigboom' | 'heal' | 'skill' | 'ult' | 'gate' | 'coin' | 'wave' | 'down' | 'win' | 'lose' | 'level' | 'roar';

let ctx: AudioContext | null = null;
let master: GainNode;
let noise: AudioBuffer;
const last: Partial<Record<Name, number>> = {};

/** Browsers only allow audio after a gesture; call from any pointer handler. */
export function unlockAudio(): void {
  if (ctx) return void (ctx.state === 'suspended' && ctx.resume());
  const Ctor = window.AudioContext;
  if (!Ctor) return;
  ctx = new Ctor();
  master = ctx.createGain();
  master.gain.value = 0.35;
  master.connect(ctx.destination);
  noise = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
  const d = noise.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
}

function tone(freq: number, to: number, dur: number, gain: number, type: OscillatorType = 'triangle', delay = 0): void {
  const t = ctx!.currentTime + delay;
  const o = ctx!.createOscillator();
  const g = ctx!.createGain();
  o.type = type;
  o.frequency.setValueAtTime(freq, t);
  o.frequency.exponentialRampToValueAtTime(Math.max(20, to), t + dur);
  g.gain.setValueAtTime(gain, t);
  g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  o.connect(g).connect(master);
  o.start(t);
  o.stop(t + dur);
}

function burst(freq: number, to: number, dur: number, gain: number, delay = 0): void {
  const t = ctx!.currentTime + delay;
  const s = ctx!.createBufferSource();
  const f = ctx!.createBiquadFilter();
  const g = ctx!.createGain();
  s.buffer = noise;
  f.type = 'lowpass';
  f.frequency.setValueAtTime(freq, t);
  f.frequency.exponentialRampToValueAtTime(Math.max(40, to), t + dur);
  g.gain.setValueAtTime(gain, t);
  g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  s.connect(f).connect(g).connect(master);
  s.start(t, Math.random() * 0.4, dur);
}

const chord = (notes: number[], step: number, dur: number, gain: number) => notes.forEach((n, i) => tone(n, n, dur, gain, 'triangle', i * step));

const play: Record<Name, () => void> = {
  tap: () => tone(620, 880, 0.07, 0.25),
  deny: () => tone(220, 160, 0.12, 0.3, 'square'),
  hit: () => burst(2400, 500, 0.07, 0.22),
  arrow: () => burst(5200, 1800, 0.06, 0.14),
  boom: () => { burst(1400, 90, 0.28, 0.5); tone(150, 45, 0.25, 0.4, 'sine'); },
  bigboom: () => { burst(2200, 60, 0.9, 0.9); tone(120, 28, 0.8, 0.8, 'sine'); },
  heal: () => chord([660, 880, 1320], 0.06, 0.25, 0.16),
  skill: () => { tone(300, 900, 0.18, 0.3, 'sawtooth'); burst(3000, 900, 0.16, 0.2); },
  ult: () => { tone(110, 660, 0.5, 0.4, 'sawtooth'); chord([440, 660, 880], 0.09, 0.5, 0.2); },
  gate: () => { burst(700, 80, 0.3, 0.7); tone(95, 50, 0.3, 0.6, 'square'); },
  coin: () => chord([1320, 1760], 0.05, 0.09, 0.1),
  wave: () => chord([392, 523], 0.14, 0.4, 0.26),
  down: () => tone(400, 90, 0.5, 0.35, 'sawtooth'),
  win: () => chord([523, 659, 784, 1047], 0.13, 0.6, 0.3),
  lose: () => chord([392, 330, 262, 196], 0.2, 0.6, 0.3),
  level: () => chord([784, 988, 1175, 1568], 0.06, 0.3, 0.2),
  roar: () => { tone(90, 40, 1.1, 0.7, 'sawtooth'); burst(600, 80, 1.1, 0.6); },
};

export function sfx(name: Name): void {
  if (!ctx || !save.sound) return;
  // crowds trigger dozens of hits per second; one voice per name every 45ms is plenty
  if (ctx.currentTime - (last[name] ?? -1) < 0.045) return;
  last[name] = ctx.currentTime;
  play[name]();
}
