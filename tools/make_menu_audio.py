"""Menu audio, synthesized (no licences): a lofi western loop for the porch, a drone for the
cantina, and a few one-shots (batwing doors, steps, crank). Writes 16-bit mono WAVs."""
import numpy as np, wave, sys, os

SR = 22050
OUT = sys.argv[1]
rng = np.random.default_rng(7)


def write(name, x):
    x = np.clip(x, -1, 1)
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32000).astype(np.int16).tobytes())
    print(name, round(len(x) / SR, 1), "s")


def lowpass(x, cut):
    a = np.exp(-2 * np.pi * cut / SR)
    y = np.empty_like(x); s = 0.0
    for i in range(len(x)):
        s = (1 - a) * x[i] + a * s; y[i] = s
    return y


def pluck(freq, dur, bright=0.5, decay=0.996):
    """Karplus-Strong: a nylon string."""
    n = int(SR * dur); p = int(SR / freq)
    buf = rng.uniform(-1, 1, p) * 0.8
    buf = lowpass(buf, 1200 + 3000 * bright)
    out = np.empty(n)
    for i in range(n):
        v = buf[i % p]; out[i] = v
        buf[i % p] = decay * 0.5 * (v + buf[(i + 1) % p])
    env = np.minimum(1, np.arange(n) / (SR * 0.004))
    return out * env


def note(name):
    names = {"C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0, "B": 2}
    base, octv = name[:-1], int(name[-1])
    semi = names[base[0]] + (1 if "#" in base else 0) - (1 if "b" in base[1:] else 0)
    return 440 * 2 ** ((semi + (octv - 4) * 12) / 12)


# ------------------------------------------------------------------ the porch loop
BPM = 70
beat = 60 / BPM
bars = 16
L = int(SR * beat * 4 * bars)
mix = np.zeros(L + SR * 4)
chords = [["A2", "E3", "A3", "C4", "E4"], ["F2", "C3", "F3", "A3", "C4"],
          ["C3", "G3", "C4", "E4", "G4"], ["E2", "B2", "E3", "G#3", "B3"]]
swing = 0.62
for b in range(bars):
    ch = chords[(b // 2) % 4] if b < 8 else chords[[0, 1, 0, 3][(b // 2) % 4]]
    t0 = b * beat * 4
    # an arpeggio of eighths, swung, with the bass on 1 and 3
    pattern = [0, 2, 3, 4, 1, 3, 2, 4]
    for k, idx in enumerate(pattern):
        pos = t0 + (k // 2) * beat + (beat * swing if k % 2 else 0)
        pos += rng.normal(0, 0.006)
        f = note(ch[idx]) * 2
        s = pluck(f, 2.2, bright=0.25 + 0.15 * rng.random()) * (0.55 if k % 2 else 0.7)
        i = int(pos * SR); mix[i:i + len(s)] += s * 0.32
    for k in (0, 2):
        s = pluck(note(ch[0]) / 2 if k == 2 else note(ch[0]), 2.6, bright=0.1, decay=0.997)
        i = int((t0 + k * beat) * SR); mix[i:i + len(s)] += s * 0.42
    # brushed kit: a soft kick on 1, brush on 2 and 4, a hat shuffle
    for k in range(4):
        i = int((t0 + k * beat) * SR)
        if k in (0, 2):
            n = int(SR * 0.25); tt = np.arange(n) / SR
            mix[i:i + n] += np.sin(2 * np.pi * (55 + 60 * np.exp(-tt * 30)) * tt) * np.exp(-tt * 14) * 0.35
        if k in (1, 3):
            n = int(SR * 0.22)
            mix[i:i + n] += lowpass(rng.uniform(-1, 1, n), 2500) * np.exp(-np.arange(n) / SR * 18) * 0.16
        for h in (0, 1):
            j = int((t0 + k * beat + h * beat * swing) * SR); n = int(SR * 0.05)
            hat = rng.uniform(-1, 1, n); hat = hat - lowpass(hat, 3000)
            mix[j:j + n] += hat * np.exp(-np.arange(n) / SR * 70) * 0.05
# a far whistle over the second half (the melody nobody knows where it comes from)
mel = [("E5", 2), ("A4", 1), ("C5", 1), ("B4", 2), ("E4", 2), ("F5", 2), ("E5", 1), ("C5", 1), ("D5", 2), ("B4", 2),
       ("A4", 3), ("C5", 1), ("E5", 2), ("D5", 1), ("C5", 1), ("B4", 4), ("A4", 4)]
t = 0.0
for nm, d in mel + mel:
    n = int(SR * d * beat); tt = np.arange(n) / SR
    f = note(nm) * (1 + 0.006 * np.sin(2 * np.pi * 5.2 * tt) * np.minimum(1, tt * 2))
    ph = 2 * np.pi * np.cumsum(f) / SR
    env = np.minimum(1, tt / 0.08) * np.minimum(1, (d * beat - tt) / 0.25)
    w = (np.sin(ph) + 0.05 * rng.normal(0, 1, n)) * env * (0.05 if t < 8 * beat * 4 else 0.12)
    i = int(t * SR)
    if i + n <= len(mix):
        mix[i:i + n] += w
    t += d * beat
# wrap the tail round so it loops
tail = mix[L:]; mix = mix[:L]; mix[:len(tail)] += tail
# lofi: wow and flutter, a gentle low-pass, warmth, vinyl crackle and hiss
tt = np.arange(L) / SR
wow = 0.0025 * np.sin(2 * np.pi * 0.55 * tt) + 0.0007 * np.sin(2 * np.pi * 6.0 * tt)
idx = np.clip(np.arange(L) + wow * SR * 4, 0, L - 1)
mix = np.interp(idx, np.arange(L), mix)
mix = lowpass(mix, 6500)
mix = mix / np.max(np.abs(mix))
mix = np.tanh(mix * 2.4) / np.tanh(2.4)        # pressed together: loud, still soft
crackle = np.zeros(L)
pops = rng.integers(0, L, 2400)
crackle[pops] = rng.uniform(-0.5, 0.5, len(pops)) * rng.random(len(pops)) ** 3
crackle = crackle - lowpass(crackle, 1500)
hiss = lowpass(rng.normal(0, 1, L), 6000) * 0.006
mix = mix + crackle * 0.6 + hiss
mix *= 0.95 / np.max(np.abs(mix))
write("menu_porch_lofi.wav", mix)

# ------------------------------------------------------------------ the cantina: a drone, a slow pulse
L2 = SR * 24
tt = np.arange(L2) / SR
d = np.zeros(L2)
for f, a in ((55.0, 0.5), (55.4, 0.4), (82.6, 0.18), (110.3, 0.1), (77.8, 0.12)):
    d += a * np.sign(np.sin(2 * np.pi * f * tt)) * 0.5 + a * np.sin(2 * np.pi * f * tt)
d = lowpass(d, 260) * (0.7 + 0.3 * np.sin(2 * np.pi * tt / 12))
for f, a in ((220.0, 0.12), (221.3, 0.1), (329.6, 0.05)):
    d += a * np.sin(2 * np.pi * f * tt) * (0.6 + 0.4 * np.sin(2 * np.pi * tt / 7 + f))
wind = lowpass(rng.normal(0, 1, L2), 900) - lowpass(rng.normal(0, 1, L2), 200)
d += wind * 0.25 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 9))
for k in range(int(24 / 1.6)):
    i = int(k * 1.6 * SR)
    for off, amp in ((0, 1.0), (0.28, 0.6)):
        j = i + int(off * SR); n = int(SR * 0.3); x = np.arange(n) / SR
        d[j:j + n] += np.sin(2 * np.pi * 42 * x) * np.exp(-x * 11) * 0.9 * amp
for k in range(5):     # boards creaking somewhere
    j = rng.integers(0, L2 - SR); n = int(SR * 0.6); x = np.arange(n) / SR
    f = 180 + 60 * np.sin(x * 9)
    d[j:j + n] += lowpass(np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * rng.random(n), 900) * np.sin(np.pi * x / 0.6) * 0.05
d = np.tanh(d / np.max(np.abs(d)) * 1.8) / np.tanh(1.8) * 0.92
write("menu_cantina_drone.wav", d)

# ------------------------------------------------------------------ one-shots


def creak(dur, f0, f1, amp):
    n = int(SR * dur); x = np.arange(n) / SR
    f = np.linspace(f0, f1, n) * (1 + 0.15 * np.sin(2 * np.pi * 23 * x))
    s = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * (rng.random(n) > 0.4)
    return lowpass(s.astype(float), 1400) * np.sin(np.pi * x / dur) * amp


door = np.zeros(int(SR * 1.6))
c = creak(0.55, 320, 210, 0.5); door[:len(c)] += c
for k, t0 in enumerate((0.75, 1.0, 1.18, 1.3)):
    n = int(SR * 0.18); x = np.arange(n) / SR; i = int(t0 * SR)
    door[i:i + n] += (lowpass(rng.uniform(-1, 1, n), 700) + np.sin(2 * np.pi * 95 * x)) * np.exp(-x * 30) * (0.7 / (k + 1))
write("menu_batwing.wav", door / np.max(np.abs(door)) * 0.8)

step = np.zeros(int(SR * 0.25)); n = len(step); x = np.arange(n) / SR
step += (lowpass(rng.uniform(-1, 1, n), 500) * 0.7 + np.sin(2 * np.pi * 110 * x) * 0.5) * np.exp(-x * 35)
write("menu_step.wav", step / np.max(np.abs(step)) * 0.6)

crank = np.zeros(int(SR * 1.2))
for k in range(9):
    i = int(k * 0.13 * SR); n = int(SR * 0.03)
    crank[i:i + n] += rng.uniform(-1, 1, n) * np.exp(-np.arange(n) / SR * 160) * 0.8
write("menu_crank.wav", lowpass(crank, 4000) * 0.9)

thud = np.zeros(int(SR * 1.5)); n = len(thud); x = np.arange(n) / SR
thud += np.sin(2 * np.pi * (38 + 30 * np.exp(-x * 8)) * x) * np.exp(-x * 3.2)
thud += lowpass(rng.uniform(-1, 1, n), 300) * np.exp(-x * 9) * 0.5
write("menu_sting.wav", thud / np.max(np.abs(thud)) * 0.9)

# ------------------------------------------------------------------ hits for the cuts
def env_exp(n, k):
    return np.exp(-np.arange(n) / SR * k)


n = int(SR * 0.45); x = np.arange(n) / SR
w = rng.normal(0, 1, n)
sweep = np.zeros(n); s = 0.0
for i in range(n):          # a band of noise sweeping up then down: a whip
    cut = 300 + 5000 * np.sin(np.pi * i / n) ** 2
    a = np.exp(-2 * np.pi * cut / SR); s = (1 - a) * w[i] + a * s; sweep[i] = s
write("menu_whoosh.wav", sweep / np.max(np.abs(sweep)) * np.sin(np.pi * x / 0.45) * 0.8)

n = int(SR * 0.9); x = np.arange(n) / SR
kick = np.sin(2 * np.pi * (45 + 120 * np.exp(-x * 25)) * x) * env_exp(n, 6) + lowpass(rng.uniform(-1, 1, n), 2500) * env_exp(n, 22) * 0.8
crack = rng.uniform(-1, 1, n) * env_exp(n, 60)
write("menu_impact.wav", np.tanh((kick + crack) * 1.8) * 0.9)

n = int(SR * 0.7); x = np.arange(n) / SR
f = 600 + 500 * np.sin(2 * np.pi * 4.5 * x) * np.exp(-x * 2)
sc = lowpass(rng.uniform(-1, 1, n), 3000) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)))
write("menu_scratch.wav", sc * np.minimum(1, (0.7 - x) / 0.2) * 0.8)

n = int(SR * 0.5); x = np.arange(n) / SR
rip = rng.uniform(-1, 1, n) * (rng.random(n) > 0.55) * env_exp(n, 5)
rip = rip - lowpass(rip, 900)
write("menu_rip.wav", rip / np.max(np.abs(rip)) * 0.8)

ck = np.zeros(int(SR * 0.35))
for t0, a in ((0.0, 0.7), (0.12, 1.0)):
    i = int(t0 * SR); m = int(SR * 0.04)
    ck[i:i + m] += (rng.uniform(-1, 1, m) - lowpass(rng.uniform(-1, 1, m), 2000)) * env_exp(m, 120) * a
write("menu_cock.wav", ck / np.max(np.abs(ck)) * 0.8)

# the cylinder spun: a ratchet of clicks, quick then slowing, a last heavier one when it stops
sp = np.zeros(int(SR * 1.1))
t0 = 0.0; gap = 0.045; k = 0
while t0 < 0.95:
    i = int(t0 * SR); m = int(SR * 0.018)
    click = (rng.uniform(-1, 1, m) - lowpass(rng.uniform(-1, 1, m), 2500)) * env_exp(m, 160)
    ring = np.sin(2 * np.pi * 2300 * np.arange(m) / SR) * env_exp(m, 90) * 0.35
    sp[i:i + m] += (click + ring) * (0.55 + 0.1 * (k % 2))
    t0 += gap; gap *= 1.16; k += 1
i = int(t0 * SR); m = min(int(SR * 0.05), len(sp) - i)
if m > 0:
    sp[i:i + m] += (rng.uniform(-1, 1, m) - lowpass(rng.uniform(-1, 1, m), 1500)) * env_exp(m, 70)
write("menu_spin.wav", sp / np.max(np.abs(sp)) * 0.8)

n = int(SR * 0.25); x = np.arange(n) / SR
kn = (np.sin(2 * np.pi * 180 * x) + 0.5 * np.sin(2 * np.pi * 410 * x)) * env_exp(n, 30) + lowpass(rng.uniform(-1, 1, n), 1500) * env_exp(n, 60) * 0.5
write("menu_knock.wav", kn / np.max(np.abs(kn)) * 0.7)

n = int(SR * 1.4); x = np.arange(n) / SR
sl = np.sin(2 * np.pi * (60 + 80 * np.exp(-x * 20)) * x) * env_exp(n, 5) + lowpass(rng.uniform(-1, 1, n), 1200) * env_exp(n, 14)
for t0 in (0.18, 0.31):
    i = int(t0 * SR); m = int(SR * 0.1)
    sl[i:i + m] += lowpass(rng.uniform(-1, 1, m), 900) * env_exp(m, 40) * 0.4
write("menu_slam.wav", np.tanh(sl * 1.5) * 0.9)

# ------------------------------------------------------------------ the pit: a low roar, wind, far-off wails
L3 = SR * 30
tt = np.arange(L3) / SR
roar = lowpass(rng.normal(0, 1, L3), 120) * 6.0
roar *= 0.6 + 0.4 * np.sin(2 * np.pi * tt / 11.0) ** 2
wind = lowpass(rng.normal(0, 1, L3), 700) - lowpass(rng.normal(0, 1, L3), 250)
wind *= (0.4 + 0.6 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 7.3 + 1.0)) ** 3)
wails = np.zeros(L3)
for _ in range(9):
    d = rng.uniform(1.5, 3.2); t0 = rng.uniform(0, 30 - d - 0.1)
    n = int(d * SR); x = np.arange(n) / SR
    f0 = rng.uniform(220, 420)
    f = f0 * (1 + 0.25 * np.sin(np.pi * x / d)) * (1 + 0.01 * np.sin(2 * np.pi * 5.5 * x))
    w = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * x / d) ** 2
    i = int(t0 * SR); wails[i:i + n] += lowpass(w, 1200) * rng.uniform(0.25, 0.5)
pit = roar * 0.6 + wind * 0.5 + wails * 0.35
tail = 0
pit = pit / np.max(np.abs(pit))
fadeL = SR * 2       # crossfade the ends so it loops
pit[:fadeL] = pit[:fadeL] * np.linspace(0, 1, fadeL) + pit[-fadeL:] * np.linspace(1, 0, fadeL)
pit = pit[:-fadeL]
write("menu_pit.wav", np.tanh(pit * 1.4) * 0.85)

# ------------------------------------------------------------------ static off the phonograph (hover)
L4 = int(SR * 4)
tt = np.arange(L4) / SR
st = rng.normal(0, 1, L4)
st = lowpass(st, 5200) - lowpass(st, 500)                      # a band of hiss
st *= 0.55 + 0.45 * (0.5 + 0.5 * np.sin(2 * np.pi * 0.7 * tt)) * (0.5 + 0.5 * np.sin(2 * np.pi * 3.1 * tt + 1))
pops = rng.integers(0, L4, 700)
cr = np.zeros(L4); cr[pops] = rng.uniform(-1, 1, len(pops))
st += (cr - lowpass(cr, 2000)) * 1.5
hum = np.sin(2 * np.pi * 60 * tt) * 0.06 + np.sin(2 * np.pi * 120 * tt) * 0.03
st = st / np.max(np.abs(st)) * 0.7 + hum
fade = int(SR * 0.25)
st[:fade] = st[:fade] * np.linspace(0, 1, fade) + st[-fade:] * np.linspace(1, 0, fade)
st = st[:-fade]
write("menu_static.wav", np.clip(st, -1, 1) * 0.8)
