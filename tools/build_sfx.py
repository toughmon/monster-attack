#!/usr/bin/env python3
"""Synthesise placeholder sound effects into assets/audio/*.wav.

The asset pack has no audio. Replace any file with a recording of the same
name and the game picks it up; then drop it from SOUNDS so it isn't redrawn.

    python tools/build_sfx.py         # needs numpy
"""
import os
import wave

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")
RATE = 32000
rng = np.random.default_rng(7)


def t_of(dur):
    return np.arange(int(RATE * dur)) / RATE


def tone(f0, f1, dur, gain, kind="triangle", at=0.0):
    t = t_of(dur)
    f = f0 * (max(f1, 20) / f0) ** (t / dur)
    ph = np.cumsum(f) / RATE
    w = {"sine": np.sin(2 * np.pi * ph), "triangle": 2 * np.abs(2 * (ph % 1) - 1) - 1,
         "square": np.sign(np.sin(2 * np.pi * ph)) * .7, "saw": (2 * (ph % 1) - 1) * .8}[kind]
    return at, w * gain * np.exp(-6.5 * t / dur)


def burst(f0, f1, dur, gain, at=0.0):
    """filtered noise: impacts, whooshes, explosions"""
    t = t_of(dur)
    cut = f0 * (max(f1, 40) / f0) ** (t / dur)
    a = 1 - np.exp(-2 * np.pi * cut / RATE)
    x, y, z = rng.uniform(-1, 1, len(t)), np.zeros(len(t)), 0.0
    for i in range(len(t)):
        z += a[i] * (x[i] - z)
        y[i] = z
    return at, y * gain * 1.8 * np.exp(-6.5 * t / dur)


def chord(notes, step, dur, gain):
    return [tone(n, n, dur, gain, at=i * step) for i, n in enumerate(notes)]


SOUNDS = {
    "tap": [tone(620, 880, .07, .5)],
    "deny": [tone(220, 160, .12, .5, "square")],
    "hit": [burst(2400, 500, .09, .5)],
    "arrow": [burst(5200, 1800, .08, .35)],
    "boom": [burst(1400, 90, .32, .8), tone(150, 45, .28, .7, "sine")],
    "bigboom": [burst(2200, 60, .95, 1), tone(120, 28, .85, 1, "sine")],
    "heal": chord([660, 880, 1320], .06, .3, .3),
    "skill": [tone(300, 900, .2, .4, "saw"), burst(3000, 900, .18, .4)],
    "ult": [tone(110, 660, .55, .5, "saw"), *chord([440, 660, 880], .09, .55, .35)],
    "gate": [burst(700, 80, .34, 1), tone(95, 50, .34, .8, "square")],
    "coin": chord([1320, 1760], .05, .12, .22),
    "wave": chord([392, 523], .14, .45, .45),
    "down": [tone(400, 90, .5, .5, "saw")],
    "win": chord([523, 659, 784, 1047], .13, .7, .5),
    "lose": chord([392, 330, 262, 196], .2, .7, .5),
    "level": chord([784, 988, 1175, 1568], .06, .35, .35),
    "bow": [burst(6500, 1500, .11, .5), tone(240, 90, .09, .45)],
    "fire": [burst(1800, 300, .30, .6), tone(260, 520, .16, .25, "saw")],
    "cannon": [burst(2600, 70, .48, 1), tone(150, 34, .42, 1, "sine"), burst(6000, 2000, .05, .8)],
    "slash": [burst(7500, 1400, .16, .6), tone(1400, 500, .09, .12, "triangle")],
    "pierce": [burst(8000, 700, .42, .7), tone(1200, 140, .35, .4, "saw")],
    "crit": [burst(4200, 500, .12, .7), tone(1500, 1900, .10, .32), tone(220, 70, .10, .6, "sine")],
    "clang": [tone(1900, 1800, .16, .3), tone(2870, 2800, .13, .2), burst(7000, 2500, .04, .5)],
    "kill": [burst(1600, 130, .22, .7), tone(330, 70, .20, .55, "sine")],
    "ouch": [burst(900, 140, .20, .9), tone(190, 70, .18, .7, "sine")],
    "dodge": [burst(3800, 900, .22, .4)],
    "perfect": [*chord([988, 1480], .05, .3, .3), burst(5200, 1500, .25, .3)],
    "jump": [burst(1500, 600, .10, .3), tone(260, 420, .09, .2)],
    "step": [burst(700, 150, .09, .5)],
    "zap": [burst(9000, 2500, .22, .5), tone(1800, 300, .18, .3, "square")],
    "frost": [burst(9000, 4500, .30, .25), *chord([1568, 2093], .05, .22, .12)],
    "build": [burst(900, 160, .16, .8), burst(900, 160, .16, .8, .14), tone(520, 780, .20, .3, at=.24)],
    "charge": [tone(90, 230, .55, .5, "saw"), burst(500, 1400, .5, .4)],
    "roar": [tone(90, 40, 1.1, .9, "saw"), burst(600, 80, 1.1, .9)],
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, parts in SOUNDS.items():
        n = max(int(at * RATE) + len(w) for at, w in parts)
        mix = np.zeros(n)
        for at, w in parts:
            i = int(at * RATE)
            mix[i:i + len(w)] += w
        mix = np.tanh(mix) * .8
        mix[-64:] *= np.linspace(1, 0, 64)
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
            f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
            f.writeframes((mix * 32767).astype("<i2").tobytes())
    print(len(SOUNDS), "sounds")
