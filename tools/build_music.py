"""배경 음악 두 겹을 합성한다. 길이와 박자가 같아서 함께 틀어 두고 웨이브가 오면 싸움 겹만 키운다.
python tools/build_music.py      → assets/audio/music_calm.wav, music_fight.wav
음원이 생기면 같은 이름, 같은 길이의 파일로 바꾸면 된다.
"""
import os
import wave
import numpy as np
from scipy.signal import butter, sosfilt

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")
RATE, BPM = 32000, 126
BEAT = 60 / BPM
N = int(round(64 * BEAT * RATE))  # 16마디
rng = np.random.default_rng(5)
# 두 마디씩: Dm Bb F C Dm Bb Gm A
CHORDS = [(38, 0, 3, 7), (34, 0, 4, 7), (41, 0, 4, 7), (36, 0, 4, 7), (38, 0, 3, 7), (34, 0, 4, 7), (43, 0, 3, 7), (33, 0, 4, 7)]
hz = lambda m: 440 * 2 ** ((m - 69) / 12)


def put(mix, at, w):
    """끝을 넘으면 앞으로 돌려 이음새를 없앤다"""
    i = int(at * RATE) % N
    while len(w):
        k = min(len(w), N - i)
        mix[i:i + k] += w[:k]
        w, i = w[k:], 0


def low(x, f, order=2):
    return sosfilt(butter(order, f, "low", fs=RATE, output="sos"), x)


def saw(f, n, detune=(0,)):
    t = np.arange(n) / RATE
    return sum(2 * ((t * f * 2 ** (d / 1200) + rng.random()) % 1) - 1 for d in detune) / len(detune)


def taiko(f=62, dur=.9, gain=1.0):
    t = np.arange(int(dur * RATE)) / RATE
    body = np.sin(2 * np.pi * np.cumsum(f * (1 + 1.5 * np.exp(-t * 38))) / RATE) * np.exp(-t * 6)
    skin = low(rng.normal(0, 1, len(t)), 900) * np.exp(-t * 42) * 1.6
    return (body + skin) * gain


def tick(gain, f=5200):
    t = np.arange(int(.07 * RATE)) / RATE
    x = rng.normal(0, 1, len(t))
    return (x - low(x, f)) * np.exp(-t * 75) * gain


def pluck(f, dur, gain):
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    x = low(saw(f, n, (-7, 6)), min(f * 7, 3000))
    return x * np.minimum(t / .008, 1) * np.exp(-t * 7.5) * gain


def calm():
    mix = np.zeros(N)
    for c, (root, *tone) in enumerate(CHORDS):
        at, n = c * 8 * BEAT, int(8 * BEAT * RATE * 1.12)
        t = np.arange(n) / RATE
        env = np.minimum(t / .9, 1) * np.minimum((n / RATE - t) / .8, 1)
        for k, s in enumerate(tone):
            for octave, g in ((12, .20), (24, .10)):
                put(mix, at, low(saw(hz(root + s + octave), n, (-9, 0, 8)), 620 + 260 * k) * env * g)
        put(mix, at, np.sin(2 * np.pi * hz(root) * t) * env * .30)
        # 드문드문 울리는 종소리 같은 음
        for b, s in ((0, tone[0] + 36), (3, tone[2] + 36), (5, tone[1] + 36)):
            m = int(1.8 * RATE)
            q = np.arange(m) / RATE
            put(mix, at + b * BEAT, (np.sin(2 * np.pi * hz(root + s) * q) + .3 * np.sin(4 * np.pi * hz(root + s) * q)) * np.exp(-q * 3.2) * .06)
    return mix


def fight():
    mix = np.zeros(N)
    for bar in range(16):
        at = bar * 4 * BEAT
        for b, g, f in ((0, 1.0, 58), (1.5, .55, 74), (2, .8, 62), (3, .5, 84), (3.5, .62, 74)):
            put(mix, at + b * BEAT, taiko(f, gain=g * .62))
        if bar % 4 == 3:  # 넷째 마디는 몰아친다
            for i in range(8):
                put(mix, at + (2 + i / 4) * BEAT, taiko(92 + i * 5, .4, .18 + i * .035))
        for i in range(16):
            put(mix, at + i / 4 * BEAT, tick(.10 if i % 4 == 0 else .05 if i % 2 == 0 else .032))
        root, *tone = CHORDS[bar // 2]
        line = [0, 0, tone[2], 0, 12, tone[2], tone[1] + 12, tone[2]]
        for i, s in enumerate(line):
            put(mix, at + i / 2 * BEAT, pluck(hz(root + 12 + s), .5, .26 if i % 4 == 0 else .18))
            put(mix, at + i / 2 * BEAT, pluck(hz(root), .3, .24))
        if bar % 2 == 0:  # 금관처럼 밀어 올리는 화음
            n = int(2.6 * BEAT * RATE)
            t = np.arange(n) / RATE
            env = np.minimum(t / .10, 1) * np.exp(-t * 1.6)
            for s in tone:
                put(mix, at, low(saw(hz(root + 12 + s), n, (-6, 5)), 1500) * env * .085)
    return mix


def save(name, x, peak):
    x = x - low(x, 28)
    x = np.tanh(x / np.percentile(np.abs(x), 99.7) * 1.05) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())
    print(name, f"{len(x) / RATE:.2f}초, 평균 {20 * np.log10(np.sqrt((x ** 2).mean())):.1f}dB, 이음새 {abs(x[0] - x[-1]):.3f}")


if __name__ == "__main__":
    save("music_calm", calm(), .55)
    save("music_fight", fight(), .75)
