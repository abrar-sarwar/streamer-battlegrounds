"""Original sound library for Streamer Battlegrounds, synthesized from scratch (no samples, no third-party audio).

    <python with numpy> assets/make_audio.py

Writes: assets/audio/game/*.wav (one per variation, for listening), assets/audio/sheets/*.flac (what gets uploaded),
assets/audio/preview.html, assets/audio/manifest.csv and src/shared/Audio/SoundBank.luau.
Clips are packed into four sheets because Roblox limits audio uploads per month; the game plays slices of them.
"""
import csv, os, re, subprocess, wave
import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = np.random.default_rng(1)


# ───────────── building blocks ─────────────
def n(sec):
    return int(SR * sec)


def t(sec):
    return np.arange(n(sec)) / SR


def noise(sec):
    return rng.uniform(-1, 1, n(sec))


def band(x, lo=20.0, hi=18000.0, order=3):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    hp = 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    lp = 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * hp * lp, len(x))


def env(sec, attack, decay):
    x = t(sec)
    return np.minimum(1, x / max(attack, 1e-4)) * np.exp(-np.maximum(0, x - attack) / decay)


def tone(sec, f0, f1=None, k=0.05, shape="sine"):
    x = t(sec)
    f = f0 if f1 is None else f1 + (f0 - f1) * np.exp(-x / k)
    phase = 2 * np.pi * np.cumsum(np.broadcast_to(f, x.shape)) / SR
    if shape == "saw":
        return 2 * ((phase / (2 * np.pi)) % 1) - 1
    return np.sin(phase)


def sat(x, drive):
    return np.tanh(x * drive) / np.tanh(drive)


def mix(*layers):
    """layers: (signal, gain, delay seconds)"""
    total = max(n(d) + len(s) for s, _, d in layers)
    out = np.zeros(total)
    for s, g, d in layers:
        out[n(d) : n(d) + len(s)] += s * g
    return out


def room(x, wet=0.18, tail=0.18):
    out = np.concatenate([x, np.zeros(n(tail))])
    for ms, g in ((11, 0.6), (23, 0.45), (37, 0.3), (59, 0.2), (83, 0.12)):
        d = n(ms / 1000 * rng.uniform(0.9, 1.1))
        out[d:] += band(out[:-d], 200, 5000) * g * wet * 2
    return out


def sweep(sec, f_from, f_to, width=0.9, block=0.012):
    """noise through a band-pass whose centre moves: air, wind, energy"""
    src = noise(sec + block * 2)
    out = np.zeros_like(src)
    size, hop = n(block * 2), n(block)
    win = np.hanning(size)
    for start in range(0, len(src) - size, hop):
        u = min(1, start / n(sec))
        c = f_from * (f_to / f_from) ** u
        out[start : start + size] += band(src[start : start + size] * win, c / (1 + width), c * (1 + width))
    return out[: n(sec)]


def bell(x, rise=0.4):
    u = np.linspace(0, 1, len(x))
    return x * np.where(u < rise, (u / rise) ** 2, ((1 - u) / (1 - rise)) ** 1.6)


# ───────────── sound designs ─────────────
def punch(weight, sharp, bass=1.0, tail=0.08):
    r = rng.uniform(0.93, 1.07)
    click = band(noise(0.012), 2500 * r, 9000) * env(0.012, 0.0005, 0.003)
    smack = band(noise(0.09), 350 * r, 2600 * r) * env(0.09, 0.001, 0.016 + 0.008 * weight)
    body = tone(0.22, (190 - 40 * weight) * r, 55, 0.03) * env(0.22, 0.002, 0.04 + 0.03 * weight)
    x = mix((click, 0.9 * sharp, 0), (smack, 1.4, 0.001), (body, 0.9 * bass, 0.002))
    return room(sat(x, 1.8 + weight), 0.10 + 0.06 * weight, tail)


def finisher():
    crack = band(noise(0.03), 3000, 12000) * env(0.03, 0.0005, 0.006)
    boom = tone(0.6, 150, 38, 0.06) * env(0.6, 0.003, 0.16)
    return room(sat(mix((crack, 1.3, 0), (punch(1.4, 1), 1.0, 0.004), (boom, 0.9, 0.006)), 1.7), 0.25, 0.3)


def swing(sec, lo, hi):
    return bell(sweep(sec, lo, hi, 0.55), 0.55)


def block_hit():
    r = rng.uniform(0.94, 1.06)
    thud = band(noise(0.1), 120, 900 * r) * env(0.1, 0.001, 0.02)
    knock = tone(0.09, 420 * r, 240, 0.02) * env(0.09, 0.001, 0.018)
    return room(sat(mix((thud, 1.6, 0), (knock, 0.5, 0)), 2.2), 0.08, 0.06)


def metal(freqs, sec, decay):
    out = np.zeros(n(sec))
    for i, f in enumerate(freqs):
        out += tone(sec, f * rng.uniform(0.99, 1.01)) * env(sec, 0.0008, decay / (1 + 0.3 * i)) / (1 + 0.5 * i)
    return out / 2


def guard_break():
    crack = band(noise(0.05), 1800, 11000) * env(0.05, 0.0005, 0.012)
    shards = metal([1370, 2210, 3130, 4170, 5330], 0.5, 0.12)
    drop = tone(0.5, 220, 45, 0.08) * env(0.5, 0.002, 0.14)
    return room(sat(mix((crack, 1.4, 0), (shards, 0.5, 0.012), (drop, 0.9, 0.004)), 1.6), 0.25, 0.25)


def ground_slam():
    crack = band(noise(0.08), 900, 7000) * env(0.08, 0.001, 0.02)
    boom = tone(0.8, 110, 30, 0.07) * env(0.8, 0.004, 0.22)
    rumble = band(noise(0.7), 30, 220) * env(0.7, 0.01, 0.2)
    return room(sat(mix((crack, 1.1, 0), (boom, 1.0, 0), (rumble, 2.2, 0.01), (debris(), 0.5, 0.08)), 1.6), 0.2, 0.2)


def debris():
    out = np.zeros(n(0.7))
    for _ in range(26):
        d = rng.uniform(0, 0.55) ** 1.3
        g = band(noise(0.03), rng.uniform(400, 1500), rng.uniform(2500, 6000)) * env(0.03, 0.0005, rng.uniform(0.003, 0.01))
        s = n(d)
        out[s : s + len(g)] += g * rng.uniform(0.2, 1) * (1 - d)
    return out


def dash(f0, f1, sec=0.24):
    snap = band(noise(0.02), 1500, 8000) * env(0.02, 0.001, 0.005)
    return mix((snap, 0.5, 0), (bell(sweep(sec, f0, f1, 0.8), 0.25), 1.0, 0.004))


def jump():
    return mix((swing(0.16, 400, 1500), 0.8, 0), (tone(0.08, 130, 70, 0.02) * env(0.08, 0.002, 0.02), 0.5, 0))


def land(weight):
    thud = tone(0.25, 120 - 30 * weight, 45, 0.03) * env(0.25, 0.003, 0.05 + 0.04 * weight)
    scuff = band(noise(0.12), 150, 1600) * env(0.12, 0.002, 0.03)
    return room(sat(mix((thud, 1.0, 0), (scuff, 0.9, 0)), 1.6), 0.1, 0.08)


def riser(sec, lo, hi, growl=0.0):
    u = t(sec) / sec
    air = sweep(sec, lo, hi, 0.6) * u**2
    hum = tone(sec, 55 * (1 + 2.2 * u**2)) * u**1.5
    shimmer = tone(sec, 440 * (1 + 1.5 * u)) * (0.5 + 0.5 * np.sin(2 * np.pi * (4 + 14 * u) * t(sec))) * u**3
    x = mix((air, 1.4, 0), (hum, 0.6, 0), (shimmer, 0.15, 0))
    if growl:
        x = mix((x, 1.0, 0), (monster(sec) * u[: n(sec)], growl, 0))
    x[-n(0.03) :] *= np.linspace(1, 0, n(0.03))
    return x


def blast():
    crack = band(noise(0.06), 2000, 12000) * env(0.06, 0.0005, 0.015)
    boom = tone(1.4, 130, 28, 0.12) * env(1.4, 0.004, 0.42)
    wash = bell(sweep(1.2, 5000, 250, 1.1), 0.06)
    return room(sat(mix((crack, 1.2, 0), (boom, 1.1, 0), (wash, 1.3, 0.01)), 1.7), 0.3, 0.4)


def zap(sec=0.35):
    x = band(noise(sec), 1500, 9000)
    gate = np.repeat(rng.uniform(0, 1, n(sec) // 180 + 1) ** 3, 180)[: n(sec)]
    return bell(x * gate * 2.5 + tone(sec, 90, shape="saw") * 0.2 * gate, 0.1)


def monster(sec):
    x = t(sec)
    f = 62 + 14 * np.sin(2 * np.pi * 2.3 * x) + 6 * band(noise(sec), 20, 30) * 20
    voice = tone(sec, f, shape="saw") * (0.6 + 0.4 * band(noise(sec), 20, 45) * 8)
    breath = band(noise(sec), 250, 1400) * 0.5
    return sat(band(voice + breath, 45, 1700), 3.0)


def roar():
    return room(bell(monster(1.3), 0.18), 0.35, 0.3)


def bubbles(sec=0.7):
    out = np.zeros(n(sec))
    for _ in range(22):
        d, f = rng.uniform(0, sec - 0.08), rng.uniform(220, 700)
        blip = tone(0.05, f, f * 2.2, 0.03) * env(0.05, 0.004, 0.014)
        out[n(d) : n(d) + len(blip)] += blip * rng.uniform(0.3, 0.9)
    return out


def gas():
    return bell(sweep(0.9, 2800, 500, 1.2), 0.12)


def splash():
    return mix((band(noise(0.45), 500, 7000) * env(0.45, 0.004, 0.11), 1.0, 0), (bubbles(0.4), 0.5, 0.05))


def keys():
    out = np.zeros(n(0.5))
    for _ in range(11):
        d = rng.uniform(0, 0.35)
        k = metal([rng.uniform(2300, 3300), rng.uniform(4300, 5600), rng.uniform(6500, 8200)], 0.12, 0.025)
        out[n(d) : n(d) + len(k)] += k * rng.uniform(0.3, 1)
    return out


def lock():
    a = band(noise(0.02), 1200, 7000) * env(0.02, 0.0005, 0.004)
    clunk = tone(0.14, 260, 110, 0.015) * env(0.14, 0.001, 0.03)
    ring = metal([880, 1720, 2640], 0.3, 0.06)
    return room(mix((a, 1.0, 0), (a, 0.7, 0.07), (clunk, 0.9, 0.07), (ring, 0.35, 0.07)), 0.15, 0.1)


def drone():
    sec = 1.8
    x = sum(tone(sec, f, shape="saw") for f in (55, 55.7, 82.4))
    return bell(band(x, 30, 600), 0.4) * 0.5


def gunshot():
    crack = band(noise(0.05), 700, 9000) * env(0.05, 0.0004, 0.009)
    thump = tone(0.11, 190, 60, 0.015) * env(0.11, 0.001, 0.025)
    return room(sat(mix((crack, 1.5, 0), (thump, 0.9, 0)), 3.0), 0.12, 0.07)


def spinup():
    sec = 1.2  # loops
    x = t(sec)
    whine = tone(sec, 310, shape="saw") * (0.6 + 0.4 * np.sin(2 * np.pi * 40 * x))
    return band(whine, 200, 3000) * 0.5 + band(noise(sec), 800, 4000) * 0.2 * (0.5 + 0.5 * np.sin(2 * np.pi * 20 * x))


def moo():
    sec = 0.9
    u = t(sec) / sec
    f = 105 + 40 * np.sin(np.pi * u) - 25 * u
    return room(bell(band(tone(sec, f, shape="saw"), 120, 900), 0.25), 0.2, 0.15)


def gulp():
    a = tone(0.12, 420, 130, 0.04) * env(0.12, 0.008, 0.04)
    return mix((a, 1.0, 0), (a, 0.6, 0.13), (bubbles(0.2), 0.3, 0.05))


def burp():
    sec = 0.45
    wob = 0.5 + 0.5 * np.sin(2 * np.pi * 34 * t(sec))
    return bell(band(tone(sec, 95, 70, 0.2, "saw"), 80, 1200) * wob, 0.2)


def ding(freqs, sec=0.35, gap=0.07):
    return mix(*[(tone(sec, f) * env(sec, 0.004, 0.09), 0.5, i * gap) for i, f in enumerate(freqs)])


def tick(f):
    return tone(0.07, f, f * 0.8, 0.02) * env(0.07, 0.002, 0.014)


def beat():
    kick = tone(0.25, 150, 48, 0.03) * env(0.25, 0.002, 0.07)
    hat = band(noise(0.05), 6000, 12000) * env(0.05, 0.001, 0.012)
    return mix((kick, 1.0, 0), (hat, 0.35, 0.125), (kick, 0.8, 0.25), (hat, 0.35, 0.375))


def horn():
    sec = 0.8
    x = sum(tone(sec, f, shape="saw") for f in (233, 294, 349))
    return bell(band(x, 150, 3500), 0.08) * 0.4


def firework():
    pops = np.zeros(n(0.8))
    for _ in range(40):
        d = rng.uniform(0.05, 0.7)
        c = band(noise(0.015), 2000, 10000) * env(0.015, 0.0003, 0.003)
        pops[n(d) : n(d) + len(c)] += c * (1 - d)
    return mix((blast()[: n(0.8)] * np.linspace(1, 0, n(0.8)), 0.8, 0), (pops, 1.0, 0.1))


def glass():
    return mix((band(noise(0.05), 3000, 12000) * env(0.05, 0.0005, 0.012), 1.0, 0),
               (metal([2130, 3370, 4510, 6230, 7710], 0.45, 0.07), 0.8, 0.01), (debris()[: n(0.4)], 0.6, 0.05))


def buttons(f):
    return mix((tone(0.16, f, shape="saw") * env(0.16, 0.003, 0.05), 0.35, 0), (tick(f * 2), 0.5, 0))


# ───────────── owner-supplied recordings (assets/audio/supplied): punches, uppercut, downslam, keys ─────────────
# The owner supplied these and confirmed they hold the rights. They are trimmed, levelled and layered here, never
# re-synthesized. New layers and pitch variants use their own random stream so no other clip in the sheets changes.
rng_new = np.random.default_rng(7)
SUPPLIED = os.path.join(ROOT, "assets", "audio", "supplied")
SUPPLIED_LICENCE = "owner-supplied recording, rights confirmed by the owner"
SUPPLIED_METHOD = "owner recording trimmed and levelled by assets/make_audio.py"


def own(fn):
    """run a synthesized layer on the private random stream"""
    global rng
    saved, rng = rng, rng_new
    try:
        return fn()
    finally:
        rng = saved


def supplied(name):
    with wave.open(os.path.join(SUPPLIED, name + ".wav")) as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768


def smooth_env(x, ms=2.0):
    k = max(1, n(ms / 1000))
    return np.sqrt(np.convolve(x * x, np.ones(k) / k, "same"))


def trim_hit(x, pre=0.004, floor_db=-48):
    """start just before the hit, end where it has faded to the floor"""
    e = smooth_env(x)
    peak = e.max()
    start = max(0, int(np.argmax(e > 0.06 * peak)) - n(pre))
    live = np.where(e > peak * 10 ** (floor_db / 20))[0]
    end = int(live[-1]) + n(0.01)
    y = x[start:end].copy()
    y[-n(0.012) :] *= np.linspace(1, 0, n(0.012))
    return y


def pitched(x, ratio):
    """resample to change pitch and length together (a cheap, natural variation)"""
    idx = np.arange(0, len(x) - 1, ratio)
    return np.interp(idx, np.arange(len(x)), x)


def gated(x, floor_db=-50, ms=15):
    """close the gate on the hiss between hits so a big boost raises the sound, not the noise"""
    e = smooth_env(x, ms)
    peak = e.max()
    g = np.clip((20 * np.log10(e / peak + 1e-9) - floor_db) / 8, 0, 1)
    return x * g


def punch_take(name):
    return trim_hit(supplied(name))


def hit_variants(name, ratios=(1.0, 0.97, 1.03, 0.985)):
    base = punch_take(name)
    return [pitched(base, r) for r in ratios]


def uppercut_hit(variant):
    """a rising whoosh, then punch 4's weight under punch 1's snap"""
    whoosh = own(lambda: swing(0.2, 500, 3600))
    heavy = pitched(punch_take("punch_4"), variant)
    snap = pitched(punch_take("punch_1"), variant)
    return mix((whoosh, 0.7, 0), (heavy, 1.0, 0.17), (snap, 0.7, 0.17))


def downslam_hit(variant):
    """punch 2's deep thud with punch 3 dropped a third lower, ground rumble and falling rubble under it"""
    thud = pitched(punch_take("punch_2"), variant)
    body = pitched(punch_take("punch_3"), 1.35 * variant)
    ground = own(ground_slam)
    rubble = own(debris)
    return mix((thud, 1.0, 0), (body, 0.7, 0.01), (ground, 0.8, 0.02), (rubble, 0.35, 0.14))


def keys_sfx_take(ratio):
    x = gated(supplied("keys_sfx_src"))
    live = np.where(smooth_env(x, 10) > 0.02 * smooth_env(x, 10).max())[0]
    return pitched(x[: live[-1] + n(0.05)], ratio)


KEYS_SPLIT = 2.385  # seconds into the recording where its loud final part (the explosion) begins


def keys_command_full():
    x = gated(supplied("keys_command_src"))
    live = np.where(smooth_env(x, 10) > 0.02 * smooth_env(x, 10).max())[0]
    return x[: live[-1] + n(0.05)]


def keys_command_take():
    """I HAVE THE KEYS!, part 1: the build-up. It is timed to end as the final key is sent down."""
    x = keys_command_full()[: n(KEYS_SPLIT)].copy()
    x[-n(0.012) :] *= np.linspace(1, 0, n(0.012))
    return x


def keys_boom_take():
    """I HAVE THE KEYS!, part 2: the loud final part, played when the final key explodes."""
    x = keys_command_full()[n(KEYS_SPLIT) :].copy()
    x[: n(0.003)] *= np.linspace(0, 1, n(0.003))
    return x

# ───────────── the library: name -> (sheet, group, volume, max at once, loop, [variations]) ─────────────
def v(count, fn):
    return [fn() for _ in range(count)]


LIB = {}


def add(name, sheet, group, volume, variations, max_at_once=4, loop=False, use=""):
    LIB[name] = dict(sheet=sheet, group=group, volume=volume, max=max_at_once, loop=loop, takes=variations, use=use)


add("m1_swing", "combat", "Combat", 0.35, v(4, lambda: swing(0.14, 700, 2600)), use="every M1 swing")
add("m1_swing_heavy", "combat", "Combat", 0.45, v(3, lambda: swing(0.22, 350, 2000)), use="4th swing, heavy swings")
add("m1_hit_1", "combat", "Combat", 0.65, v(4, lambda: punch(0.0, 1.0, 0.7)), use="1st punch lands")
add("m1_hit_2", "combat", "Combat", 0.7, v(4, lambda: punch(0.4, 0.8, 0.9)), use="2nd punch lands")
add("m1_hit_3", "combat", "Combat", 0.75, v(4, lambda: punch(0.7, 1.2, 1.0)), use="3rd punch lands")
add("m1_finisher", "combat", "Combat", 0.95, v(3, finisher), use="4th punch / heavy hit lands")
add("hit_light", "combat", "Combat", 0.6, v(3, lambda: punch(0.2, 0.9, 0.8)), use="light ability hits")
add("uppercut", "combat", "Combat", 0.9, v(2, lambda: mix((finisher(), 1, 0), (swing(0.3, 300, 3000), 0.6, 0.02))), use="uppercut lands")
add("downslam", "combat", "Combat", 0.95, v(2, lambda: mix((finisher(), 0.8, 0), (ground_slam(), 0.7, 0.03))), use="downslam lands")
add("block", "combat", "Combat", 0.6, v(4, block_hit), use="attack blocked")
add("guard_break", "combat", "Combat", 0.9, v(2, guard_break), use="guard broken")
add("clash", "combat", "Combat", 0.9, v(2, lambda: mix((guard_break(), 0.8, 0), (finisher(), 0.7, 0))), use="both punches collide")
add("knockout", "combat", "Combat", 0.9, [mix((finisher(), 1, 0), (tone(0.8, 300, 60, 0.25) * env(0.8, 0.01, 0.25), 0.4, 0.05))], use="fighter defeated")
add("ground_slam", "combat", "Environment", 0.85, v(3, ground_slam), 3, use="craters and heavy ground impacts")
add("debris", "combat", "Environment", 0.5, v(3, lambda: debris()), 3, use="rubble")

add("dash_forward", "movement", "Movement", 0.45, v(3, lambda: dash(500, 3200)), use="forward Q dash")
add("dash_back", "movement", "Movement", 0.4, v(3, lambda: dash(2600, 500)), use="back dash")
add("dash_side", "movement", "Movement", 0.4, v(3, lambda: dash(900, 2200, 0.18)), use="side dash")
add("jump", "movement", "Movement", 0.35, v(3, jump), use="double jump")
add("land", "movement", "Movement", 0.35, v(3, lambda: land(0)), use="landing")
add("land_heavy", "movement", "Movement", 0.6, v(2, lambda: land(1)), use="long fall landing")
add("ui_click", "movement", "UI", 0.35, [tick(820), tick(900)], 2, use="buttons")
add("ui_ult_ready", "movement", "UI", 0.55, [ding([660, 880, 1320], 0.5, 0.08)], 1, use="ultimate meter full")
add("ui_ready", "movement", "UI", 0.2, [ding([990], 0.16)], 1, use="ability off cooldown")

add("speed_charge", "abilities", "Abilities", 0.55, v(2, lambda: mix((riser(0.6, 600, 4000), 0.8, 0), (zap(0.5), 0.5, 0.05))), use="Speed wind-ups")
add("speed_boom", "abilities", "Abilities", 0.8, v(2, lambda: mix((finisher(), 0.9, 0), (zap(0.3), 0.5, 0.01))), use="Speed explosive hits")
add("speed_whoosh", "abilities", "Abilities", 0.55, v(3, lambda: dash(300, 4000, 0.35)), use="Speed rushes")
add("zap", "abilities", "Abilities", 0.5, v(3, zap), 3, use="lightning")
add("heavy_punch", "abilities", "Abilities", 0.85, v(3, lambda: punch(1.5, 0.7, 1.3, 0.14)), use="CaseOh punches")
add("heavy_boom", "abilities", "Abilities", 0.95, v(2, ground_slam), 3, use="CaseOh slams")
add("heavy_step", "abilities", "Movement", 0.45, v(4, lambda: land(0.8)), use="CaseOh footsteps")
add("grab", "abilities", "Abilities", 0.6, [mix((swing(0.18, 300, 900), 0.8, 0), (land(0.3), 0.7, 0.1))], use="grabs")
add("gun_shot", "abilities", "Abilities", 0.55, v(5, gunshot), 6, use="minigun rounds")
add("gun_spin", "abilities", "Abilities", 0.35, [spinup()], 2, True, use="minigun spin-up loop")
add("moo", "abilities", "Abilities", 0.7, [moo()], 2, use="the cow")
add("gulp", "abilities", "Abilities", 0.7, [gulp()], 2, use="midnight snack")
add("burp", "abilities", "Abilities", 0.6, [burp()], 1, use="midnight snack end")
add("splash", "abilities", "Abilities", 0.6, v(3, splash), use="water")
add("bubbles", "abilities", "Abilities", 0.45, v(2, bubbles), use="toxin")
add("gas", "abilities", "Abilities", 0.55, v(2, gas), 3, use="gas release")
add("roar", "abilities", "Abilities", 0.8, v(2, roar), 2, use="monster")
add("pulse", "abilities", "Abilities", 0.7, v(3, lambda: tone(0.35, 95, 45, 0.05) * env(0.35, 0.004, 0.1)), use="bass pulses")
add("button1", "abilities", "Abilities", 0.5, [buttons(330)], use="soundboard 1")
add("button2", "abilities", "Abilities", 0.5, [buttons(415)], use="soundboard 2")
add("button3", "abilities", "Abilities", 0.5, [buttons(494)], use="soundboard 3")
add("button4", "abilities", "Abilities", 0.5, [buttons(587)], use="soundboard 4")
add("glass", "abilities", "Environment", 0.65, v(2, glass), 3, use="shatters")
add("chair_break", "abilities", "Abilities", 0.8, v(2, lambda: mix((punch(1.0, 1.4), 0.9, 0), (debris(), 0.9, 0.01))), use="chair breaks")
add("beat", "abilities", "Abilities", 0.55, [beat()], 2, use="dance steps")
add("sword_swing", "abilities", "Abilities", 0.55, v(3, lambda: mix((swing(0.25, 900, 5000), 1, 0), (metal([3100, 4700], 0.3, 0.08), 0.15, 0.08))), use="sword swings")
add("sword_hit", "abilities", "Abilities", 0.75, v(2, lambda: mix((punch(0.8, 1.4), 0.8, 0), (metal([1450, 2300, 3600], 0.35, 0.09), 0.5, 0))), use="sword hits")
add("firework", "abilities", "Abilities", 0.7, v(3, firework), 3, use="fireworks")
add("horn", "abilities", "Abilities", 0.55, [horn()], 2, use="stage / clip fanfare")
add("keys", "abilities", "Abilities", 0.5, v(3, keys), 3, use="Joe key rattle")
add("key_hit", "abilities", "Abilities", 0.65, v(3, lambda: mix((metal([1900, 3100, 4900], 0.3, 0.06), 0.8, 0), (punch(0.3, 1.2), 0.7, 0))), use="key impacts")
add("lock", "abilities", "Abilities", 0.65, v(2, lock), 3, use="locking")
add("door", "abilities", "Abilities", 0.9, v(2, lambda: mix((land(1), 1, 0), (metal([180, 410, 690], 0.6, 0.16), 0.7, 0))), use="Joe doors")
add("shadow", "abilities", "Abilities", 0.55, v(2, lambda: bell(sweep(0.7, 700, 90, 1.0), 0.5)), use="shadow movement")
add("tension", "abilities", "Abilities", 0.4, [drone()], 2, use="dread / static")

add("ult_build", "cinematic", "Cinematics", 0.7, [riser(4.0, 150, 5000)], 2, use="ultimate build-up")
add("ult_pop", "cinematic", "Cinematics", 1.0, v(2, blast), 2, use="ultimate release")
add("alarm", "cinematic", "Cinematics", 0.4, [ding([392, 311, 392, 311], 0.4, 0.28)], 1, use="warning")
add("monster_build", "cinematic", "Cinematics", 0.75, [riser(2.5, 100, 1500, 0.7)], 1, use="Cuffem transformation")


# Owner-supplied recordings replace the synthesized punches, uppercut and downslam, and add Joe's two key sounds.
# (The old definitions above still run first so the shared random stream, and every later clip, is unchanged.)
LIB["m1_hit_1"]["takes"] = hit_variants("punch_1")
LIB["m1_hit_2"]["takes"] = hit_variants("punch_2")
LIB["m1_hit_3"]["takes"] = hit_variants("punch_3")
LIB["m1_finisher"]["takes"] = hit_variants("punch_4", (1.0, 0.97, 1.03))
LIB["uppercut"]["takes"] = [uppercut_hit(1.0), uppercut_hit(0.97)]
LIB["downslam"]["takes"] = [downslam_hit(1.0), downslam_hit(0.97)]
for _name in ("m1_hit_1", "m1_hit_2", "m1_hit_3", "m1_finisher", "uppercut", "downslam"):
    LIB[_name]["licence"], LIB[_name]["method"] = SUPPLIED_LICENCE, SUPPLIED_METHOD

# Added last so nothing earlier in the sheet moves.
add("keys_sfx", "abilities", "Abilities", 1.0, [keys_sfx_take(1.0), keys_sfx_take(1.04)], 3, use="Joe key sound (loud): cinematic and I HAVE THE KEYS!")
add("keys_command", "abilities", "Abilities", 1.0, [keys_command_take()], 2, use="I HAVE THE KEYS!: build-up, ends as the final key is sent down")
add("keys_boom", "abilities", "Abilities", 1.0, [keys_boom_take()], 2, use="I HAVE THE KEYS!: the explosion when the final key lands")
add("keys_full", "abilities", "Abilities", 1.0, [keys_command_full()], 2, use="the whole second key recording (Forbidden Door)")
for _name in ("keys_sfx", "keys_command", "keys_boom", "keys_full"):
    LIB[_name]["licence"], LIB[_name]["method"] = SUPPLIED_LICENCE, SUPPLIED_METHOD

# What each existing character registry key plays once the sheets are uploaded.
MAP = {
    "caseoh": dict(Footstep="heavy_step", FootstepHeavy="heavy_step", Punch="heavy_punch", PunchHeavy="heavy_punch", Slam="heavy_boom",
                   Grab="grab", PerfectCue="ui_ready", PerfectImpact="speed_boom", Alarm="alarm", RadioStatic="tension",
                   Breathing="tension", AwakenBoom="ult_pop", AwakenRumble="tension", AwakenGlitch="zap", GunCharge="gun_spin",
                   GunFire="gun_shot", CowMoo="moo", CowHoof="heavy_step", AvalancheRumble="heavy_boom", Debris="debris", Gulp="gulp",
                   AvalancheCrack="debris", AvalancheLaunch="speed_whoosh", AvalancheImpact="heavy_boom", SnackWhoosh="m1_swing_heavy",
                   SnackMiss="m1_swing", Burp="burp", Spit="splash"),
    "cuffem": dict(Punch="m1_hit_2", PunchHeavy="heavy_punch", Bass="pulse", BassHuge="ult_pop", Headbutt="heavy_punch", Kick="m1_hit_3",
                   Button1="button1", Button2="button2", Button3="button3", Button4="button4", SonicPulse="pulse", CounterHit="guard_break",
                   GlassesOff="ui_click", Rumble="tension", Fart="gas", Poof="gas", Splash="splash", Swim="bubbles", Breath="tension",
                   TransformBuild="monster_build", ShellCrack="glass", Roar="roar", Fear="tension", GroundPunch="ground_slam", Debris="debris"),
    "joe": dict(KeyRattle="keys_sfx", KeyCommand="keys_command", KeyBoom="keys_boom", KeyFull="keys_full", KeyDrop="key_hit", KeyLaunch="m1_swing_heavy", KeyImpact="key_hit", Lock="lock", Unlock="lock",
                DoorRise="shadow", DoorSlam="door", DoorKnock="door", Static="tension", Drone="tension", Siren="alarm", Shadow="shadow",
                Snap="lock", Punch="m1_hit_2", Heavy="heavy_punch", Boom="ult_pop", Press="ui_click"),
    "kai": dict(Punch="m1_hit_1", PunchHeavy="m1_finisher", Jump="jump", Stomp="ground_slam", Slam="ground_slam", SlamBig="heavy_boom",
                LapisShatter="glass", ChairPickup="grab", ChairThrow="m1_swing_heavy", ChairBreak="chair_break", DanceStep="beat",
                AwakenBuild="ult_build", BassDrop="ult_pop", Stage="horn", FireworkLaunch="speed_whoosh", FireworkBoom="firework",
                FireworkFinal="firework", SwordSwing="sword_swing", SwordHit="sword_hit", ArmorUp="lock", DomainPulse="pulse",
                DomainFinal="ult_pop", LiveBlip="ui_ready", ClipImpact="speed_boom", ClipConfirm="horn"),
    # Speed's scripts name built-in sounds directly; they are mapped by that file name.
    "speed": {"swordslash": "m1_swing_heavy", "swordlunge": "speed_whoosh", "kerplunk": "speed_boom", "bass": "heavy_boom",
              "clickfast": "speed_charge", "electronicpingshort": "zap"},
}

# Built-in stand-ins heard until the sheets are uploaded (the same files the game used before).
B = "rbxasset://sounds/"
FALLBACK = {
    "swing": ("swordslash.wav", 1.1), "hit": ("kerplunk.wav", 1.1), "finisher": ("bass.wav", 1.0), "slam": ("bass.wav", 0.55),
    "block": ("clickfast.wav", 0.8), "dash": ("swordlunge.wav", 1.2), "ui": ("clickfast.wav", 1.3), "ready": ("electronicpingshort.wav", 1.2),
}


def fallback_for(name):
    for key, hint in (("ui_ult", "ready"), ("ui_ready", "ready"), ("ui", "ui"), ("swing", "swing"), ("finisher", "finisher"),
                      ("slam", "slam"), ("pop", "slam"), ("block", "block"), ("dash", "dash"), ("hit", "hit"), ("uppercut", "finisher"),
                      ("knockout", "finisher"), ("clash", "finisher"), ("guard", "block")):
        if key in name:
            return FALLBACK[hint]
    return None  # silent until uploaded: nothing sensible to stand in


def finish(x, loop):
    x = band(x, 28, 16000)
    peak = np.max(np.abs(x)) or 1
    x = x / peak * 0.89
    live = np.where(np.abs(x) > 0.003)[0]
    if len(live) and not loop:
        x = x[: live[-1] + n(0.01)]
    if not loop:
        fade = min(n(0.008), len(x) // 4)
        x[-fade:] *= np.linspace(1, 0, fade)
        x[:32] *= np.linspace(0, 1, 32)
    return x


def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def main():
    audio = os.path.join(ROOT, "assets", "audio")
    sheets, rows, html, bank = {}, [], [], []
    for name, c in LIB.items():
        regions = []
        html.append("<h3>%s <small>%s</small></h3>" % (name, c["use"]))
        for i, take in enumerate(c["takes"], 1):
            x = finish(take, c["loop"])
            file = "%s_%02d" % (name, i)
            write_wav(os.path.join(audio, "game", file + ".wav"), x)
            parts = sheets.setdefault(c["sheet"], [])
            start = sum(len(p) for p in parts) / SR
            parts.append(x)
            parts.append(np.zeros(n(0.2)))
            regions.append((round(start, 3), round(start + len(x) / SR, 3)))
            html.append('<audio controls preload="none" src="game/%s.wav"></audio>' % file)
            rows.append([file, name, c["sheet"], c["group"], "%.2f" % (len(x) / SR), c["use"],
                         c.get("method", "synthesized by assets/make_audio.py"),
                         c.get("licence", "original work, no third-party material"), "", "not uploaded"])
        bank.append((name, c, regions))

    os.makedirs(os.path.join(audio, "sheets"), exist_ok=True)
    for sheet, parts in sheets.items():
        tmp = os.path.join(audio, "sheets", sheet + ".wav")
        write_wav(tmp, np.concatenate(parts))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "flac",
                        os.path.join(audio, "sheets", "sb_%s.flac" % sheet)], check=True)
        os.remove(tmp)

    # record ids already uploaded (a sheet that changes afterwards has to be uploaded again)
    ids_file = open(os.path.join(ROOT, "src", "shared", "Cosmetics", "AssetIds.luau")).read()
    for row in rows:
        found = re.search(r'\b%s = "(rbxassetid://\d+)"' % row[2], ids_file)
        if found:
            row[8], row[9] = found.group(1), "uploaded"

    with open(os.path.join(audio, "manifest.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["file", "clip", "sheet", "group", "seconds", "usage", "method", "licence", "roblox_asset_id", "status"])
        w.writerows(rows)

    with open(os.path.join(audio, "preview.html"), "w") as f:
        f.write("<!doctype html><meta charset=utf-8><title>Streamer Battlegrounds sounds</title>"
                "<style>body{font:14px system-ui;margin:24px;background:#111;color:#eee}h3{margin:14px 0 4px}"
                "small{color:#999;font-weight:400}audio{height:30px;margin-right:6px}</style>"
                "<h1>Sound preview</h1><p>Mono, as uploaded. In game, volume and pitch also vary slightly.</p>" + "".join(html))

    out = ["--!strict", "-- GENERATED by assets/make_audio.py. Edit that file, not this one.",
           "export type Clip = { Sheet: string, Group: string, Volume: number, Max: number, Loop: boolean, Regions: { { number } }, Fallback: string?, FallbackPitch: number }",
           "local function c(sheet: string, group: string, volume: number, max: number, loop: boolean, regions: { { number } }, fallback: string?, pitch: number): Clip",
           "return { Sheet = sheet, Group = group, Volume = volume, Max = max, Loop = loop, Regions = regions, Fallback = fallback, FallbackPitch = pitch }",
           "end", "", "local clips: { [string]: Clip } = {}"]
    for name, c, regions in bank:
        fb = fallback_for(name)
        out.append('clips.%s = c("%s", "%s", %g, %d, %s, { %s }, %s, %g)' % (
            name, c["sheet"], c["group"], c["volume"], c["max"], "true" if c["loop"] else "false",
            ", ".join("{ %g, %g }" % r for r in regions), '"%s"' % (B + fb[0]) if fb else "nil", fb[1] if fb else 1))
    out += ["", "-- character registry key -> clip", "local map: { [string]: { [string]: string } } = {"]
    for ns, keys_ in MAP.items():
        out.append("%s = {" % ns)
        for k, clip in keys_.items():
            assert clip in LIB, clip
            out.append('%s = "%s",' % (k, clip))
        out.append("},")
    out += ["}", "", "return { Clips = clips, Map = map }", ""]
    path = os.path.join(ROOT, "src", "shared", "Audio", "SoundBank.luau")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write("\n".join(out))
    print(len(LIB), "clips,", len(rows), "variations")
    for sheet, parts in sheets.items():
        print(sheet, "%.1fs" % (sum(len(p) for p in parts) / SR))


if __name__ == "__main__":
    main()
