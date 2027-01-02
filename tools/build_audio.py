"""공개 음원(CC0)을 다듬고 겹쳐 게임 소리를 굽는다.

    blender -b -P tools/build_audio.py -- <묶음 폴더> [sfx | music | music:이름 …]

묶음 폴더에는 assets/audio/CREDITS.md에 적힌 묶음이 이름별로 풀려 있어야 한다.
ogg·mp3·flac을 모두 읽으려고 Blender에 든 aud를 쓴다.
"""
import pathlib
import sys

import aud
import numpy as np

SR = 44100
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "audio"
ARGS = sys.argv[sys.argv.index("--") + 1:]
PACKS = pathlib.Path(ARGS[0])


# ------------------------------------------------------------------ 소리 다루기


def read(path):
    s = aud.Sound(str(path))
    if s.specs[0] != SR:
        s = s.resample(SR, 3)
    d = np.nan_to_num(np.asarray(s.data(), np.float64))
    return np.repeat(d[:, :1], 2, 1) if d.shape[1] == 1 else d[:, :2]


def find(name):
    hits = [p for p in PACKS.glob(name + ".*") if p.suffix.lower() in (".wav", ".ogg", ".mp3", ".flac", ".aif")]
    if len(hits) != 1:
        raise SystemExit(f"음원을 하나로 못 정함: {name} -> {hits}")
    return hits[0]


def band(x, hp=0.0, lp=0.0):
    """부드러운 2차 기울기의 저음·고음 깎기."""
    n = len(x)
    f = np.fft.rfftfreq(n * 2, 1 / SR)
    g = np.ones_like(f)
    if hp:
        g *= (f / hp) ** 2 / np.sqrt(1 + (f / hp) ** 4)
    if lp:
        g /= np.sqrt(1 + (f / lp) ** 4)
    return np.fft.irfft(np.fft.rfft(x, n * 2, axis=0) * g[:, None], axis=0)[:n]


def bend(x, pitch):
    """빠르기와 높이를 함께 바꾼다. 네 배로 늘린 뒤 사이를 이어 고음이 무뎌지지 않는다."""
    if pitch == 1.0:
        return x
    n = len(x)
    F = np.fft.rfft(x, axis=0)
    big = np.zeros((n * 2 + 1, 2), complex)
    big[:len(F)] = F
    fine = np.fft.irfft(big, n * 4, axis=0) * 4
    at = np.arange(int(n / pitch)) * pitch * 4
    return np.stack([np.interp(at, np.arange(n * 4), fine[:, c]) for c in (0, 1)], 1)


def envelope(x, ms=5):
    w = int(SR * ms / 1000)
    n = max(1, len(x) // w)
    return np.sqrt((x[:n * w].reshape(n, -1) ** 2).mean(1)) + 1e-9, w


def onset(x):
    e, w = envelope(x)
    return int(np.argmax(e > e.max() * 10 ** (-28 / 20))) * w


def loudness(x):
    """귀에 느껴지는 크기. 귀는 0.4초쯤을 모아 듣는다: 길게 이어지는 소리는 꼭대기가 낮아도 크다.
    짧은 소리는 그 창에서 작게 나오므로 순간 크기도 함께 본다. 아주 낮은 소리는 덜, 2kHz 위는 더 친다."""
    pad = np.zeros((int(0.4 * SR), 2))
    y = np.concatenate([pad, x, pad])
    y = band(y, hp=60) + band(y, hp=1800) * 0.55
    c = np.concatenate([[0], np.cumsum((y ** 2).sum(1))])

    def most(sec):
        w = int(sec * SR)
        return 10 * np.log10(((c[w:] - c[:-w]) / w).max() + 1e-12) - 0.7

    return max(most(0.4), most(0.05) - 7.0)


def fade(x, i, o):
    a, b = int(SR * i), min(int(SR * o), len(x))
    if a:
        x[:a] *= np.linspace(0, 1, a)[:, None]
    if b:
        x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b))[:, None] ** 1.5
    return x


def hall(x, wet_db, sec):
    """넓은 곳의 울림을 조금 섞는다."""
    rng = np.random.default_rng(7)
    n = int(SR * sec)
    ir = rng.standard_normal((n, 2)) * np.exp(-6.9 * np.arange(n) / n)[:, None]
    ir = band(ir, hp=180, lp=3800)
    ir[:int(SR * 0.018)] = 0
    ir /= np.sqrt((ir ** 2).sum(0))
    m = len(x) + n
    wet = np.fft.irfft(np.fft.rfft(x, m, axis=0) * np.fft.rfft(ir, m, axis=0), m, axis=0)
    dry = np.zeros((m, 2))
    dry[:len(x)] = x
    return dry + wet * 10 ** (wet_db / 20)


def L(name, db=0.0, at=0.0, pitch=1.0, start=None, length=None, out=0.06, into=0.0, hp=0.0, lp=0.0):
    """겹 하나. start를 안 주면 소리가 시작되는 곳부터 쓴다. 시간은 높이를 바꾼 뒤의 초."""
    return dict(name=name, db=db, at=at, pitch=pitch, start=start, length=length, out=out, into=into, hp=hp, lp=lp)


_cache = {}


def layer(l):
    if l["name"] not in _cache:
        _cache[l["name"]] = read(find(l["name"]))
    x = _cache[l["name"]]
    if l["start"] is not None:
        x = x[int(l["start"] * SR):]
    if l["length"]:
        x = x[:int(l["length"] * l["pitch"] * SR) + (0 if l["start"] is not None else onset(x)) + 400]
    if l["start"] is None:
        x = x[max(0, onset(x) - 60):]
    x = bend(x, l["pitch"])
    if l["hp"] or l["lp"]:
        x = band(x, l["hp"], l["lp"])
    if l["length"]:
        x = x[:int(l["length"] * SR)]
    x = fade(x.copy(), max(l["into"], 0.0008), l["out"])
    return x / (np.abs(x).max() + 1e-9) * 10 ** (l["db"] / 20)


def mix(layers, mono, room=None, grit=0.0, swell=0.0):
    parts = [(int(l["at"] * SR), layer(l)) for l in layers]
    x = np.zeros((max(a + len(p) for a, p in parts), 2))
    for a, p in parts:
        x[a:a + len(p)] += p
    if room:
        x = hall(x, *room)
    if mono:
        x = np.repeat(x.mean(1, keepdims=True), 2, 1)
    x = band(x, hp=32)
    if grit:
        x = np.tanh(x / np.abs(x).max() * grit) / np.tanh(grit)
    if swell:  # 갑자기 튀어나와 놀래지 않도록 서서히 차오르게 한다
        n = min(len(x), int(swell * SR))
        x[:n] *= np.sin(np.linspace(0, np.pi / 2, n))[:, None] ** 2
    x *= 10 ** ((-18.0 - loudness(x)) / 20)
    # 튀는 꼭대기만 둥글게 눌러 담는다
    knee = 0.7
    a = np.abs(x)
    x = np.where(a > knee, np.sign(x) * (knee + (0.97 - knee) * np.tanh((a - knee) / (0.97 - knee))), x)
    e, w = envelope(x)
    last = np.where(e > 10 ** (-62 / 20))[0]
    x = x[:min(len(x), (int(last[-1]) + 2) * w)]
    return fade(x, 0.0, 0.01)


def write_wav(path, x, mono):
    import wave
    d = (np.clip(x[:, :1] if mono else x, -1, 1) * 32767).round().astype("<i2")
    with wave.open(str(path), "wb") as f:
        f.setnchannels(d.shape[1])
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(d.tobytes())


# ------------------------------------------------------------------ 출처
# 묶음 폴더: (제목, 만든 이, 주소). 모두 CC0 1.0이다.

OGA = "https://opengameart.org/content/"
SOURCES = {
    "bang": ("25 CC0 bang / firework SFX", "rubberduck", OGA + "25-cc0-bang-firework-sfx"),
    "battle": ("Battle Sound Effects (CC0로 골라 씀)", "Ogrebane", OGA + "battle-sound-effects"),
    "chunky": ("Chunky Explosion", "Joth", OGA + "chunky-explosion"),
    "clash": ("20 Sword Sound Effects (Attacks and Clashes)", "StarNinjas", OGA + "20-sword-sound-effects-attacks-and-clashes"),
    "combat150": ("150 Combat Sound Effects (원작: Kenney, lentikula)", "untamedpixels", OGA + "150-combat-sound-effects"),
    "creature": ("80 CC0 creature SFX", "rubberduck", OGA + "80-cc0-creature-sfx"),
    "cure": ("Cure Magic", "Someoneman", OGA + "cure-magic"),
    "dark": ("3 dark magic spells", "qubodup", OGA + "3-dark-magic-spells"),
    "drums": ("Cinematic percussion loop", "Marwan Antonios", OGA + "cinematic-percussion-loop"),
    "fireball": ("Fireball", "diligentcircle", OGA + "fireball-1"),
    "flame": ("Catching fire", "themightyglider", OGA + "catching-fire"),
    "haelspell": ("Spell sounds (CC0로 골라 씀)", "HaelDB", OGA + "spell-sounds"),
    "horn": ("Their Coming (generic horn sound)", "StumpyStrust", OGA + "their-coming-generic-horn-sound"),
    "impact": ("10 Impact/Shield Blocks", "StarNinjas", OGA + "10-impactshield-blocks"),
    "jagged": ("Magic Spell SFX", "JaggedStone", OGA + "magic-spell-sfx"),
    "kenney_interfaceSounds": ("Interface Sounds", "Kenney", OGA + "interface-sounds"),
    "levelup": ("Level up, power up, Coin get (13 Sounds)", "wobbleboxx", OGA + "level-up-power-up-coin-get-13-sounds"),
    "punches": ("37 hits/punches", "qubodup (Independent.nu)", OGA + "37-hitspunches"),
    "rpg80": ("80 CC0 RPG SFX", "rubberduck", OGA + "80-cc0-rpg-sfx"),
    "rpgpack": ("RPG Sound Pack", "artisticdude", OGA + "rpg-sound-pack"),
    "RPGsounds_Kenney": ("50 RPG sound effects", "Kenney", OGA + "50-rpg-sound-effects"),
    "sci-fi_sounds": ("Sci-Fi Sounds", "Kenney", OGA + "sci-fi-sounds"),
    "seabattle": ("Battle at sea", "Thimras", OGA + "battle-at-sea"),
    "sfx100": ("100 CC0 SFX", "rubberduck", OGA + "100-cc0-sfx"),
    "sfx100b": ("100 CC0 SFX #2", "rubberduck", OGA + "100-cc0-sfx-2"),
    "shatter": ("Ice breaking/shattering", "IgnasD", OGA + "ice-breakingshattering"),
    "slime": ("40 CC0 water / splash / slime SFX", "rubberduck", OGA + "40-cc0-water-splash-slime-sfx"),
    "snow": ("42 Snow and Gravel Footsteps", "qubodup", OGA + "42-snow-and-gravel-footsteps"),
    "steps": ("Fantozzi's Footsteps (Grass/Sand & Stone)", "qubodup", OGA + "fantozzis-footsteps-grasssand-stone"),
    "swishes": ("Swishes Sound Pack", "artisticdude", OGA + "swishes-sound-pack"),
    "sword": ("20 Sword Sound Effects (Attacks and Clashes)", "StarNinjas", OGA + "20-sword-sound-effects-attacks-and-clashes"),
    "mus2/explore": ("Medieval: Exploration", "RandomMind", OGA + "medieval-exploration"),
    "mus2/battle": ("Medieval: Battle", "RandomMind", OGA + "medieval-battle"),
    "mus2/battleThemeA": ("Battle Theme A", "cynicmusic", OGA + "battle-theme-a"),
    "mus/pursuit": ("Determined Pursuit (epic orchestra loop)", "Emma_MA", OGA + "determined-pursuit-epic-orchestra-loop"),
    "mus2/cleyton": ("Boss Battle Theme", "CleytonKauffman", OGA + "boss-battle-theme"),
    "mus2/boss": ("Boss Battle Music", "SubspaceAudio (Juhani Junkala)", OGA + "boss-battle-music"),
    "mus2/victory": ("Medieval: Victory Theme", "RandomMind", OGA + "medieval-victory-theme"),
    "mus2/defeat": ("Medieval: Defeat Theme", "RandomMind", OGA + "medieval-defeat-theme"),
}


def write_credits():
    used = {}
    for id, (_, takes, _) in SFX.items():
        for l in (l for t in takes for l in t):
            used.setdefault(l["name"].split("/")[0], {})[id] = True
    lines = ["# 소리의 출처", "", "<!-- tools/build_audio.py가 쓴다. 손으로 고치지 않는다. -->", "",
        "모두 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)으로 공개된 음원이다. 출처를 밝힐 의무는 없지만 고마움을 담아 적는다.",
        "원본을 자르고 겹치고 높이와 크기를 고쳐 썼다.", "", "## 음악", "", "| 쓰는 곳 | 곡 | 만든 이 |", "|---|---|---|"]
    for id, (name, _, _) in MUSIC.items():
        title, who, url = SOURCES[name]
        lines.append(f"| `{id}` | [{title}]({url}) | {who} |")
    lines += ["", "## 효과음", "", "| 묶음 | 만든 이 | 폴더 이름 | 쓰는 소리 |", "|---|---|---|---|"]
    for pack in sorted(used, key=str.lower):
        title, who, url = SOURCES[pack]
        lines.append(f"| [{title}]({url}) | {who} | `{pack}` | {', '.join(used[pack])} |")
    (OUT / "CREDITS.md").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


# ------------------------------------------------------------------ 효과음
# 이름: (한쪽 자리에서 나는 소리인가, [변형마다 겹들], 더할 설정)

K = "RPGsounds_Kenney/"
UI = "kenney_interfaceSounds/"
SF = "sci-fi_sounds/"
C = "combat150/"
H = "punches/hits/"
SND = "steps/Fantozzi-footsteps/flac/Fantozzi-"
SNW = "snow/Corsica_S-Walking_in_Snow/Corsica_S-Walking_on_snow_covered_gravel_"
HEAVY = ["000_48kHz_16bit_0.65s_8fb58ba7", "001_48kHz_16bit_0.54s_fb104b0a", "002_48kHz_16bit_0.46s_565485a1", "003_48kHz_16bit_0.47s_2546df80", "004_48kHz_16bit_0.54s_b437d453"]
MEDIUM = ["000_48kHz_16bit_0.36s_bd322da3", "001_48kHz_16bit_0.35s_bfeb7339", "002_48kHz_16bit_0.42s_212c5895", "003_48kHz_16bit_0.36s_a434f34d", "004_48kHz_16bit_0.44s_0fa50bbe"]


def heavy(i, **k):
    return L(f"{C}impact_punch_heavy_{HEAVY[i]}_s02", **k)


def medium(i, **k):
    return L(f"{C}impact_punch_medium_{MEDIUM[i]}_s02", **k)


SFX = {
    # 활: 시위가 튕기고 화살이 바람을 가른다
    "bow": (False, [[
        L("battle/Bow", 0, pitch=p, length=0.4, out=0.2),
        L(f"swishes/swish-{s}", -5, at=0.025, pitch=0.9),
        L(K + "chop", -11, length=0.12, out=0.08, pitch=1.1),
        medium(m, db=-9, pitch=0.9, lp=500),
    ] for p, s, m in ((1.0, 10, 0), (1.05, 11, 1), (0.95, 12, 3), (1.02, 13, 1))], {}),
    "fire": (False, [[
        L("rpg80/spell_fire_07", 0, pitch=p, length=0.5, out=0.2),
        L("flame/flame", -4, pitch=1.2, out=0.15),
        L("rpg80/spell_01", -8, pitch=p, length=0.35, out=0.2),
        medium(m, db=-5, lp=600),
    ] for p, m in ((1.0, 2), (1.1, 3), (0.92, 4))], {}),
    "cannon": (False, [[
        L(f"bang/cannon_0{c}", 0, length=0.9, out=0.5),
        L("seabattle/cannon_fire", -3, pitch=p, length=0.9, out=0.6),
        L("sfx100/shot_01", -9, length=0.15, out=0.1),
        heavy(h, db=-5, pitch=0.8),
    ] for c, p, h in ((1, 1.1, 0), (4, 1.2, 1), (2, 1.0, 4))], {}),
    "slash": (False, [[
        L(f"swishes/swish-{s}", 0, pitch=0.82),
        L(f"rpgpack/battle_{w}", -3, pitch=0.85),
        L(b, -11, hp=2200, length=0.35, out=0.2),
    ] for s, w, b in ((7, "swing", "sword/sword.3"), (9, "swing2", "sword/sword.4"), (4, "swing3", "sword/sword.6"), (1, "swing", K + "knifeSlice"))], {}),
    "pierce": (False, [[
        L("battle/Bow", 0, pitch=0.8, length=0.5, out=0.25),
        L("battle/swish_2", -3, at=0.02, pitch=0.75),
        L("dark/dark_magic/fout-02", -12, at=0.02, pitch=p, length=0.7, out=0.5, hp=900),
        L("bang/shot_02", -6, length=0.3, out=0.2),
    ] for p in (1.0, 1.15)], {"room": (-12, 0.7)}),
    # 맞는 소리는 쉴 새 없이 나므로 짧게 끊는다
    "hit": (True, [[
        L(f"{H}hit{n}.mp3", 0, pitch=1.12, length=0.17, out=0.11),
        medium(m, db=-3, pitch=1.1, length=0.16, out=0.1),
        L(t, -7, length=0.09, out=0.06),
    ] for n, m, t in ((14, 0, "sfx100b/sfx100v2_hit_02"), (22, 1, "sfx100b/sfx100v2_hit_03"), (28, 2, "impact/impact.8"), (18, 3, "sfx100/hit_02"), (26, 4, "impact/impact.6"))], {}),
    "crit": (True, [[
        L(f"{H}hit{n}.mp3", 0, length=0.34, out=0.2),
        heavy(h, db=-2),
        L(f"clash/sword_clash.{c}", -10, length=0.4, out=0.3, hp=2500),
        L("bang/shot_02", -8, length=0.12, out=0.08),
    ] for n, h, c in ((17, 0, 5), (23, 2, 7), (31, 3, 2))], {}),
    "clang": (True, [[
        L(f"clash/sword_clash.{c}", 0, length=0.5, out=0.35, pitch=0.94),
        L(f"{SF}impactMetal_00{m}", -7, length=0.2, out=0.12),
    ] for c, m in ((2, 2), (4, 4), (8, 2), (5, 4))], {}),
    "kill": (True, [[
        heavy(h, db=0, pitch=0.92),
        L(f"rpgpack/gutteral beast_mnstr{g}", -3, pitch=p, length=0.42, out=0.22),
        L(f"slime/slime_{s}", -9, length=0.3, out=0.15),
        L(f"{H}hit{n}.mp3", -6, length=0.25, out=0.15),
    ] for h, g, p, s, n in ((0, 2, 1.12, "11", 12), (1, 3, 1.2, "04", 15), (2, 15, 1.08, "12", 30), (4, 12, 1.15, "02", 18))], {}),
    # 폭발: 터지는 순간, 파편, 배에 울리는 저음
    "boom": (True, [[
        L(f"bang/bang_{b}", 0, length=0.9, out=0.5),
        L("seabattle/cannon_hit_wall_dry", -4, pitch=p, length=1.1, out=0.7),
        L(SF + "lowFrequency_explosion_001", -3, pitch=1.1),
        L(f"sfx100b/sfx100v2_stones_0{s}", -14, at=0.1),
    ] for b, p, s in (("06", 1.0, 1), ("01", 1.12, 2), ("09", 0.92, 3), ("07", 1.05, 1))], {}),
    # 가장 자주 놀래는 소리라 날카로운 파열음은 깎고 저음과 울림으로 크기를 느끼게 한다
    "bigboom": (True, [
        [L("bang/bang_01", -3, pitch=0.8, lp=2600), L("bang/cannon_02", -4, pitch=0.8, lp=2600), L("chunky/chunky", 0, length=2.3, out=1.9, lp=4500), heavy(0, db=-2, pitch=0.6), L(SF + "lowFrequency_explosion_000", -1), L("sfx100b/sfx100v2_stones_01", -17, at=0.25)],
        [L("bang/bang_09", -3, pitch=0.76, lp=2600), L("bang/cannon_04", -4, pitch=0.76, lp=2600), L("seabattle/cannon_hit", 0, length=2.1, out=1.7, lp=4500), heavy(1, db=-2, pitch=0.6), L(SF + "lowFrequency_explosion_000", -1, pitch=1.1), L("sfx100b/sfx100v2_stones_03", -17, at=0.2)],
        [L("bang/bang_06", -3, pitch=0.76, lp=2600), L("bang/cannon_01", -4, pitch=0.8, lp=2600), L(C + "Fire Spell Impact 1_s06", 0, start=0.47, length=2.0, out=1.6, lp=4500), L("chunky/chunky", -4, pitch=1.15, length=2.0, out=1.7, lp=4500), heavy(4, db=-2, pitch=0.6)],
    ], {"swell": 0.03}),
    "arrow": (True, [[
        L(f"rpg80/wood_0{w}", -2, pitch=0.9),
        L("battle/Bow", 0, pitch=p, length=0.35, out=0.2),
        L(f"swishes/swish-{s}", -6, at=0.03),
    ] for w, p, s in ((3, 0.8, 11), (5, 0.85, 12), (2, 0.76, 10))], {}),
    "zap": (True, [[
        L("haelspell/electric1", 0, start=a, length=0.55, out=0.4),
        L("bang/shot_02", -3, length=0.25, out=0.15),
        L(C + "Lightning Spell Impact 2_s06", -7, start=0.95, length=0.8, out=0.6),
    ] for a in (11.33, 13.08, 14.22)], {}),
    "frost": (True, [[
        L(C + f"Ice Spell Impact {i}_s06", 0, start=a, length=0.9, out=0.6),
        L(f"shatter/{g}", -7, at=0.05, length=0.5, out=0.3),
    ] for i, a, g in ((5, 0.1, "LedasLuzta2"), (4, 0.3, "LedasLuzta"))], {}),
    # 몬스터
    "skill": (True, [[
        L(f"rpgpack/gutteral beast_mnstr{g}", 0, pitch=0.92, out=0.15),
        L("battle/swish_2", -3, at=0.12, pitch=0.75),
    ] for g in (9, 6, 14)], {}),
    "roar": (True, [
        [L("rpg80/creature_roar_02", 0, pitch=0.78, out=0.3), L("creature/roar_02", -3, pitch=0.8, out=0.3), L("rpgpack/gutteral beast_mnstr5", -5, pitch=0.7, out=0.3)],
        [L("rpg80/creature_roar_03", 0, pitch=0.76, out=0.3), L("rpgpack/gutteral beast_mnstr14", -4, pitch=0.66, out=0.3), L("creature/monster_07", -4, pitch=0.8, out=0.3)],
        [L("rpg80/creature_monster_03", 0, pitch=0.85, out=0.3), L("rpg80/creature_roar_01", -2, at=0.1, pitch=0.72, out=0.3), L("creature/roar_03", -6, at=0.15, pitch=0.6, out=0.3)],
    ], {"room": (-7, 1.3), "grit": 1.8, "swell": 0.15}),
    "charge": (True, [
        [L("rpg80/creature_monster_04", 0, pitch=0.8, out=0.25), L(C + "Wind Spell Impact 2_s07", -3, start=0.3, length=0.95, out=0.3, into=0.2)],
        [L("rpg80/creature_monster_03", 0, pitch=0.95, out=0.25), L(C + "Wind Spell Impact 4_s07", -3, start=0.5, length=0.95, out=0.3, into=0.2)],
    ], {"grit": 1.3}),
    "gate": (True, [[
        L(f"sfx100/slam_0{s}", 0, pitch=0.85, length=0.9, out=0.5),
        L(f"sfx100b/sfx100v2_wood_hit_0{w}", -2, pitch=0.8),
        L(f"{H}hit{n}.mp3", -4, pitch=0.8, length=0.5, out=0.3),
        L(SF + "lowFrequency_explosion_001", -7),
    ] for s, w, n in ((6, 2, "03"), (4, 3, 36), (7, 1, 24))], {}),
    # 플레이어
    "ouch": (False, [[
        L(f"{H}hit{n}.mp3", 0, pitch=0.95, length=0.35, out=0.2),
        L(f"rpgpack/inventory_{a}", -5, out=0.12),
        heavy(h, db=-2),
    ] for n, a, h in ((12, "armor-light", 0), (15, "chainmail1", 1), (30, "chainmail2", 3))], {}),
    "down": (False, [[
        L(H + "hit10.mp3", 0, pitch=0.75, length=0.8, out=0.4),
        L("rpgpack/inventory_chainmail1", -4, at=0.16, pitch=0.9),
        L("sfx100/slam_02", -2, at=0.3, pitch=0.8),
        L("sfx100/gong_02", -9, at=0.05, pitch=0.6, out=0.6),
    ]], {"room": (-10, 1.2)}),
    "dodge": (False, [[
        L(f"{K}cloth{c}", -2, pitch=1.1, length=0.45, out=0.2),
        L(w, 0, pitch=p),
        L(K + "footstep04", -7),
    ] for c, w, p in ((2, "swishes/swish-9", 0.6), (4, "battle/swish_4", 0.8))], {}),
    "perfect": (False, [[
        L("clash/sword_clash.6", -2, pitch=0.8, length=1.2, out=0.9, hp=700),
        L("jagged/magical_3", -7, pitch=1.2, length=1.2, out=0.9),
        L("swishes/swish-3", -2, pitch=0.5),
        L(SF + "lowFrequency_explosion_001", -5),
    ]], {"room": (-9, 1.2)}),
    "jump": (False, [[
        L(f"rpgpack/inventory_{c}", 0, pitch=1.1, length=0.3, out=0.15),
        L(f"{K}footstep0{s}", -3),
        L("swishes/swish-5", -8, pitch=0.8),
    ] for c, s in (("cloth", 7), ("cloth-heavy", 5))], {}),
    "step": (False, [[L(f"{SND}Sand{n}", 0, length=0.3, out=0.12), L(f"{K}footstep0{i}", -6)] for i, n in enumerate(("L1", "R1", "L2", "R2", "L3", "R3"))], {}),
    "step_snow": (False, [[L(f"{SNW}0{n}", 0, length=0.42, out=0.15)] for n in (2, 3, 5, 6, 8, 9)], {}),
    "step_stone": (False, [[L(f"{SND}Stone{n}", 0, length=0.3, out=0.12), L(f"{K}footstep0{i}", -4)] for i, n in enumerate(("L1", "R1", "L2", "R2", "L3", "R3"))], {}),
    # 궁극기. 영웅마다 무엇이 올지 소리만으로 알 수 있게 한다
    "ult_elf-archer": (False, [[  # 시위를 한껏 당겼다 놓으면 바람이 인다
        L(K + "handleSmallLeather2", -3, pitch=0.75, length=0.48, out=0.1),
        L(K + "creak1", -14, pitch=0.8, length=0.45, out=0.1),
        L("battle/Bow", 0, at=0.46, pitch=0.7, length=0.6, out=0.35),
        L(C + "Wind Spell Impact 3_s07", -2, at=0.1, start=0.05, length=1.7, out=1.0, into=0.3),
        L(C + "Healing Spell Impact 5_s08", -7, at=0.3, start=0.15, length=1.2, out=0.8),
    ]], {"room": (-11, 1.0), "swell": 0.06}),
    "ult_mage": (False, [[  # 불기운이 모이고 하늘에서 떨어져 내린다
        L("rpg80/spell_fire_04", 0, pitch=0.85, length=1.3, out=0.4, into=0.1),
        L("dark/dark_magic/fout-03", -4, start=0.35, length=1.05, out=0.12, into=0.4, hp=500),
        L("fireball/fireball", -1, at=0.25, pitch=0.95, length=1.1, out=0.4),
        L("jagged/magical_4", -8, length=1.3, out=0.5),
    ]], {"room": (-12, 1.0), "swell": 0.1}),
    "ult_swordsman": (False, [[  # 칼을 뽑는 쇳소리가 길게 울리고 큰 칼이 내려온다
        L("rpgpack/battle_sword-unsheathe", 0, pitch=0.8, length=0.6, out=0.2),
        L("sword/sword.10", -4, at=0.05, pitch=0.8, length=1.2, out=0.8, hp=900),
        L("clash/sword_clash.6", -8, at=0.3, pitch=0.6, length=1.3, out=1.0, hp=700),
        L(C + "Healing Spell Impact 6_s08", -5, at=0.05, start=0.25, length=1.3, out=0.7, into=0.3),
        L("battle/swish_2", -2, at=0.56, pitch=0.5),
    ]], {"room": (-10, 1.3), "swell": 0.04}),
    "ult_dwarf-cannoneer": (False, [[  # 철컥 장전하고 심지가 타들어 간다. 0.55초에 대포가 터진다
        L("rpg80/lock_03", 0, pitch=0.85),
        L("sfx100/metal_08", -1, at=0.13, pitch=0.85, length=0.6, out=0.35),
        L("rpg80/chain_03", -9, at=0.02, length=0.5, out=0.2),
        L("bang/fw_02", -6, at=0.16, start=0.18, length=0.42, out=0.08, into=0.08),
        L("sfx100/metal_06", -3, at=0.38, pitch=0.9, length=0.4, out=0.25),
    ]], {"room": (-14, 0.7)}),
    # 진행과 화면. 조용히 쉬다가 나는 소리이므로 모두 밀려오듯 시작한다
    "wave": (False, [[  # 몰아치는 전쟁 북과 멀리서 들리는 몬스터 떼
        L("drums/taiko", 0, start=1.115, length=2.5, out=0.6),
        L("drums/taiko", -3, start=1.115, length=2.5, out=0.6, hp=320),
        L("rpgpack/gutteral beast_mnstr14", -15, at=0.7, pitch=0.75, lp=1300, into=0.15, out=0.3),
        L("rpgpack/gutteral beast_mnstr5", -14, at=1.25, pitch=0.8, lp=1300, into=0.15, out=0.3),
        L("rpgpack/gutteral beast_mnstr9", -15, at=1.7, pitch=0.7, lp=1300, into=0.15, out=0.3),
    ]], {"room": (-10, 1.3), "swell": 0.9}),
    "boss": (False, [[
        L("horn/theircoming", 0, start=3.44, length=3.0, out=1.6, lp=2600),
        L("rpg80/creature_roar_03", -3, at=0.6, pitch=0.7, out=0.4),
        L("sfx100/gong_01", -14, at=0.5, pitch=0.55, length=2.2, out=1.5, lp=3000),
    ]], {"room": (-10, 1.6), "swell": 0.7}),
    "build": (True, [[
        L("sfx100b/sfx100v2_wood_hit_02", -4),
        L("sfx100b/sfx100v2_wood_hit_03", -3, at=0.13, pitch=1.06),
        L("sfx100/slam_02", 0, at=0.27),
        L("sfx100/tools_02", -10, at=0.05),
        L("sfx100b/sfx100v2_stones_02", -12, at=0.3),
    ]], {}),
    "coin": (False, [[
        L(f"rpg80/item_gem_0{n}", -3, pitch=1.1),
        L(f"sfx100/glass_0{g}", -2, pitch=p, length=0.5, out=0.35, hp=900),
    ] for n, g, p in ((1, 4, 1.5), (2, 5, 1.34), (3, 4, 1.68), (2, 5, 1.5))], {}),
    "heal": (False, [[L("cure/Cure1", 0, length=1.5, out=0.8), L(C + "Healing Spell Impact 5_s08", -7, start=0.15, length=1.4, out=0.8)]], {}),
    "level": (False, [[L("levelup/Rise07", 0, length=2.4, out=1.4)]], {}),
    "tap": (False, [[L(K + "metalLatch", 0, length=0.12, out=0.08, lp=6500), L(UI + "click_003", -4)]], {}),
    "deny": (False, [[L(UI + "error_006", 0, lp=5000), L("sfx100/wooden_01", -6)]], {}),
}


def build_sfx():
    for id, (mono, takes, extra) in SFX.items():
        for i, layers in enumerate(takes):
            write_wav(OUT / f"{id}_{i + 1}.wav", mix(layers, mono, **extra), mono)
    made = {f"{id}_{i + 1}.wav" for id, v in SFX.items() for i in range(len(v[1]))}
    for old in OUT.glob("*.wav*"):  # 이름이 바뀌었거나 줄어든 옛 소리를 치운다
        if old.name.removesuffix(".import") not in made:
            old.unlink()
    print("SFX", sum(len(t[1]) for t in SFX.values()))


# ------------------------------------------------------------------ 음악
# 이름: (음원, 처음 시작할 초, 되풀이를 만들 것인가)

MUSIC = {
    "calm": ("mus2/explore", 0.0, True),
    "battle_grassland": ("mus2/battle", 0.0, True),
    "battle_canyon": ("mus2/battleThemeA", 0.0, True),
    "battle_snow": ("mus/pursuit", 0.0, False),
    "battle_lava": ("mus2/cleyton", 0.0, False),
    "boss": ("mus2/boss", 0.0, False),
    "win": ("mus2/victory", 0.0, None),
    "lose": ("mus2/defeat", 0.0, None),
}


def features(x, hop):
    m = x.mean(1)
    n = (len(m) - 4096) // hop
    win = np.hanning(4096)
    f = np.fft.rfftfreq(4096, 1 / SR)
    edges = np.geomspace(60, 9000, 73)
    out = np.zeros((n, 72))
    at = [np.searchsorted(f, [a, b]) for a, b in zip(edges, edges[1:])]
    for i in range(n):
        s = np.abs(np.fft.rfft(m[i * hop:i * hop + 4096] * win))
        out[i] = [s[a:max(b, a + 1)].mean() for a, b in at]
    out = np.log1p(out)
    out -= out.mean(1, keepdims=True)
    return out / (np.linalg.norm(out, axis=1, keepdims=True) + 1e-9)


def loop_points(x):
    """처음으로 돌아가도 티가 안 나는 두 곳. 이어지는 5초가 서로 가장 닮은 쌍을 고른다."""
    hop = 1024
    f = features(x, hop)
    w = int(5 * SR / hop)
    e, step = envelope(x, 500)
    strong = np.where(e > np.median(e) * 0.5)[0]
    first, last = int(strong[0] * step / hop), int(strong[-1] * step / hop) - w
    best = (-1.0, 0, 0)
    for lag in range(int((last - first) * 0.6), last - first):
        s = (f[first:last - lag + w] * f[first + lag:last + w]).sum(1)
        c = np.convolve(s, np.ones(w) / w, "valid")
        # 길게 쓸수록 조금 낫다
        i = int(c.argmax())
        score = c[i] + 0.04 * lag / (last - first)
        if score > best[0]:
            best = (score, first + i, lag)
    a = best[1] * hop
    b = a + best[2] * hop
    # 표본 단위로 맞춘다
    m = x.mean(1)
    ref = m[a:a + SR]
    far = m[b - 2048:b + SR + 2048]
    n = len(far) + len(ref)
    cc = np.fft.irfft(np.fft.rfft(far, n) * np.conj(np.fft.rfft(ref, n)), n)[:4096]
    b += int(cc.argmax()) - 2048
    return a, b, best[0]


def build_music(only):
    (OUT / "music").mkdir(exist_ok=True)
    for id, (name, start, loop) in MUSIC.items():
        if only and id not in only:
            continue
        x = read(find(name))[int(start * SR):]
        x = x[max(0, onset(x) - 200):]
        back, note = 0, ""
        if loop:
            back, end, score = loop_points(x)
            n = int(0.08 * SR)
            t = np.linspace(0, np.pi / 2, n)[:, None]
            x = x[:end].copy()
            x[-n:] = x[-n:] * np.cos(t) + x[max(0, back - n):back][-n:] * np.sin(t) if back >= n else x[-n:]
            note = f"닮음 {score:.3f}"
        e, _ = envelope(band(x, hp=90), 400)
        x = x * 10 ** ((-17.0 - 20 * np.log10(np.sqrt((e[e > e.max() * 0.06] ** 2).mean()))) / 20)
        over = np.abs(x) > 0.8
        x = np.where(over, np.sign(x) * (0.8 + 0.18 * np.tanh((np.abs(x) - 0.8) / 0.18)), x)
        out = OUT / "music" / f"{id}.ogg"
        # aud.Sound.buffer로 만든 소리를 그대로 ogg로 굽는다
        aud.Sound.buffer(x.astype(np.float32), SR).write(str(out), SR, 2, aud.FORMAT_FLOAT32, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 160000)
        print(f"MUSIC {id} {len(x) / SR:.2f}s 되돌아갈 곳 {back / SR:.4f} {note} {out.stat().st_size // 1024}KB 풀어 보니 {len(aud.Sound(str(out)).data()) - len(x)}표본 차이")


what = ARGS[1:] or ["sfx", "music"]
write_credits()
if "sfx" in what:
    build_sfx()
if any(w.startswith("music") for w in what):
    build_music([w[6:] for w in what if w.startswith("music:")])
