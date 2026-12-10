"""The painted layers of the menu's backdrop, in the manner of an engraving (DorÃ©'s Inferno)

crossed with anime backgrounds: flat tones, hatching in the shadows, an ink line round every

shape, a warm rim where the dusk catches it. Writes RGBA PNGs."""

import numpy as np, os, sys

from PIL import Image, ImageDraw, ImageFilter

from scipy.ndimage import gaussian_filter, binary_erosion, binary_dilation



OUT = sys.argv[1]

os.makedirs(OUT, exist_ok=True)

INK = np.array([0.05, 0.035, 0.03])





def save(name, rgb, a):

    img = np.dstack([np.clip(rgb, 0, 1), np.clip(a, 0, 1)])

    Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name))

    print(name, rgb.shape[1], "x", rgb.shape[0])





def pnoise1(n, seed, octaves=7, beta=1.15, base=3):

    """Periodic 1D noise over n samples, in -1..1."""

    r = np.random.default_rng(seed)

    x = np.arange(n) / n * 2 * np.pi

    out = np.zeros(n)

    for k in range(1, octaves + 1):

        f = base * 2 ** (k - 1) * r.uniform(0.8, 1.25)

        f = max(1, round(f))

        out += np.sin(x * f + r.uniform(0, 6.28)) / f ** beta * r.uniform(0.6, 1.0)

    return out / np.max(np.abs(out))





def pnoise2(h, w, seed, sigma, wrap=True):

    r = np.random.default_rng(seed)

    n = gaussian_filter(r.normal(0, 1, (h, w)), sigma, mode="wrap" if wrap else "reflect")

    return n / (np.max(np.abs(n)) + 1e-9)





def relief(H, W, seed, periodic, scales=((60, 1.0), (24, 0.5), (9, 0.22), (3.5, 0.08))):

    """A height field of eroded rock: ridged noise at a few scales (sharp crests, soft valleys)."""

    r = np.random.default_rng(seed)

    f = np.zeros((H, W))

    for sig, amp in scales:

        n = gaussian_filter(r.normal(0, 1, (H, W)), (sig * 1.4, sig), mode="wrap" if periodic else "reflect")

        n /= np.std(n) * 2.5 + 1e-9

        f += amp * (1 - np.abs(np.clip(n, -1, 1))) ** 2

    return f





def ridge_layer(W, H, seed, skyline, dark, mid, lit, rim, hatch=6, strata=26, fade=0.0, periodic=True):

    """skyline: y (px from top) per column. Rock below it, faceted and lit from the upper right."""

    Y, X = np.mgrid[0:H, 0:W]

    top = skyline

    mask = Y >= top[X]

    below = np.clip((Y - top[X]) / H, 0, 1)

    f = relief(H, W, seed, periodic)

    # the rock bulges toward you under the skyline and sinks lower down

    f = f * 1.0 + np.exp(-below * 6.0) * 0.6

    gy, gx = np.gradient(gaussian_filter(f, 1.0))

    light = np.array([0.75, -0.55])                # from the right and above

    s = 0.5 + 9.0 * (gx * light[0] + gy * light[1]) - 0.45 * below

    s += 0.12 * gaussian_filter(np.random.default_rng(seed + 9).normal(0, 1, (H, W)), 30, mode="wrap" if periodic else "reflect") * 3

    band = np.where(s > 0.62, 2, np.where(s > 0.38, 1, 0))

    band = np.round(gaussian_filter(band.astype(float), 1.2)).astype(int)

    col = np.where(band[..., None] == 2, lit, np.where(band[..., None] == 1, mid, dark)).astype(float)

    h1 = ((X + Y) % hatch) == 0

    h2 = ((X - Y) % hatch) == 0

    col[(band == 1) & h1] *= 0.7

    col[(band == 0) & (h1 | h2)] *= 0.55

    # strata, the way Doré draws the cliffs: long wavy lines, only in the shade

    wav = gaussian_filter(np.random.default_rng(seed + 3).normal(0, 1, (H, W)), (8, 40), mode="wrap" if periodic else "reflect")

    wav = wav / (np.max(np.abs(wav)) + 1e-9) * 10

    st = ((Y + X * 0.06 + wav) % strata) < 1.3

    col[st & mask & (band < 2)] *= 0.68

    # ink where one tone meets another, and round the whole shape

    edge = (band != np.roll(band, 1, 0)) | (band != np.roll(band, 1, 1))

    col[edge & mask & (band != 2)] = col[edge & mask & (band != 2)] * 0.45

    edge_d = Y - top[X]

    sl = np.gradient(top)

    rim_m = (edge_d >= 0) & (edge_d < 3) & (sl[X] < 0.4)

    col[rim_m] = rim

    er = binary_erosion(mask, iterations=2)

    col[mask & ~er] = INK

    a = mask.astype(float)

    if fade > 0:

        a *= np.clip((H - Y) / (H * fade), 0, 1)

    return col, a





def skyline(W, H, seed, base, amp, jag=1.0, spikes=0):

    n = pnoise1(W, seed)

    ridged = 1 - np.abs(pnoise1(W, seed + 7, octaves=6, base=5))

    prof = 0.55 * (n * 0.5 + 0.5) + 0.45 * ridged ** 2 * jag

    r = np.random.default_rng(seed)

    x = np.arange(W)

    for _ in range(spikes):         # needles of rock

        c = r.uniform(0, W); w = r.uniform(W * 0.006, W * 0.02); h = r.uniform(0.25, 0.6)

        d = np.minimum(np.abs(x - c), W - np.abs(x - c))

        prof += h * np.clip(1 - d / w, 0, 1) ** 1.3

    return H * base - H * amp * prof





# ---------------------------------------------------------------- far ridges (behind the pit)

W, H = 2048, 512

sk = skyline(W, H, 11, 0.92, 0.62, spikes=9)

col, a = ridge_layer(W, H, 11, sk, [0.17, 0.12, 0.12], [0.27, 0.19, 0.18], [0.38, 0.27, 0.23], [0.82, 0.52, 0.3], hatch=7, strata=30, fade=0.25)

save("far_ridge.png", col, a)

sk = skyline(W, H, 21, 0.95, 0.5, jag=1.4, spikes=5)

col, a = ridge_layer(W, H, 21, sk, [0.07, 0.05, 0.05], [0.13, 0.09, 0.08], [0.22, 0.15, 0.12], [0.78, 0.44, 0.22], hatch=5, strata=22, fade=0.2)

save("mid_ridge.png", col, a)



# ---------------------------------------------------------------- a crag spire, framing the right

W, H = 768, 1280

x = np.arange(W)

r = np.random.default_rng(31)

prof = np.zeros(W)

for c, w, h in ((0.55, 0.22, 0.95), (0.3, 0.12, 0.62), (0.78, 0.1, 0.55), (0.9, 0.2, 0.4), (0.15, 0.1, 0.35)):

    prof += h * np.exp(-((x / W - c) / w) ** 2 * 2.2)

prof += 0.05 * pnoise1(W, 32, base=6) + 0.03 * (1 - np.abs(pnoise1(W, 33, base=12)))

sk = H - H * np.clip(prof, 0, 1) * 0.97

col, a = ridge_layer(W, H, 31, sk, [0.03, 0.025, 0.025], [0.07, 0.05, 0.045], [0.14, 0.09, 0.07], [0.72, 0.38, 0.18], hatch=4, strata=18, periodic=False)

save("crag_spire.png", col, a)



# ---------------------------------------------------------------- banks of mist, anime-flat

def mist(name, W, H, seed, light, shade, alpha, clumps=14):
    """Banks of cloud, the way anime paints them: lumps on top, flat underneath, a lit rim."""
    r = np.random.default_rng(seed)
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    floor = H * 0.72
    for _ in range(clumps):
        cx = r.uniform(0, W); span = r.uniform(W * 0.06, W * 0.16)
        for _ in range(int(span / 18)):
            x = cx + r.uniform(-span, span)
            rad = r.uniform(6, 46) * (1 - abs(x - cx) / span * 0.7) ** 1.5 + 4
            y = floor - rad * r.uniform(0.2, 1.1) - r.uniform(0, 14)
            for ox in (-W, 0, W):
                d.ellipse([x - rad * 1.9 + ox, y - rad * 0.8, x + rad * 1.9 + ox, y + rad * 0.8], fill=255)
        for ox in (-W, 0, W):
            d.rectangle([cx - span * 0.9 + ox, floor - 8, cx + span * 0.9 + ox, floor + 6], fill=255)
    mask = np.array(m) > 127
    Y, X = np.mgrid[0:H, 0:W]
    # light from above: the top few pixels of each lump are lit, the belly is shade
    up = np.zeros_like(mask)
    for k in range(1, 9):
        up |= ~np.roll(mask, k, axis=0)
    col = np.where((mask & up)[..., None], light, shade).astype(float)
    top_rim = mask & ~np.roll(mask, 2, axis=0)
    col[top_rim] = np.array(light) * 1.35
    er = binary_erosion(mask, iterations=2)
    col[mask & ~er & ~top_rim] = INK * 2.0
    # the belly thins out into the air
    a = mask * alpha * np.clip((floor + 6 - Y) / 30.0, 0.0, 1.0) ** 0.7
    streak = ((Y + (X * 0.02).astype(int)) % 7 == 0) & mask & ~up
    col[streak] *= 0.8
    save(name, col, a)


mist("mist_far.png", 2048, 256, 41, [0.46, 0.32, 0.26], [0.25, 0.18, 0.16], 0.9, clumps=10)

mist("mist_mid.png", 2048, 256, 51, [0.36, 0.24, 0.2], [0.16, 0.11, 0.1], 0.92, clumps=8)

mist("mist_near.png", 2048, 256, 61, [0.3, 0.2, 0.17], [0.11, 0.08, 0.07], 0.9, clumps=6)



# ---------------------------------------------------------------- the bolt

W, H = 512, 1024

core = Image.new("L", (W, H), 0)

d = ImageDraw.Draw(core)

r = np.random.default_rng(81)





def bolt(x, y, ang, length, width, depth):

    pts = [(x, y)]

    seg = 18

    for _ in range(int(length / seg)):

        ang += r.normal(0, 0.45)

        ang = np.clip(ang, np.radians(40), np.radians(140))

        x += np.cos(ang) * seg; y += np.sin(ang) * seg

        pts.append((x, y))

        if depth < 2 and r.random() < 0.12:

            bolt(x, y, ang + r.choice([-0.7, 0.7]), length * 0.4, max(1, width - 2), depth + 1)

    d.line(pts, fill=255, width=width)





bolt(W * 0.5, 0, np.radians(90), H * 0.95, 6, 0)

c = np.array(core) / 255.0

glow = gaussian_filter(c, 10) * 2.2 + gaussian_filter(c, 3) * 1.2

rgb = np.dstack([0.85 + 0.15 * c, 0.82 + 0.18 * c, 1.0 * np.ones_like(c)])

save("bolt.png", rgb, np.clip(c + glow, 0, 1))



# ---------------------------------------------------------------- foreground: a dead branch from the corner

W, H = 1024, 1024

img = Image.new("RGBA", (W, H), (0, 0, 0, 0))

d = ImageDraw.Draw(img)

r = np.random.default_rng(91)

ink = (14, 10, 9, 255)





def branch(x, y, ang, length, width, depth):

    if depth > 6 or width < 1:

        return

    seg = 14

    steps = int(length / seg)

    for i in range(steps):

        ang += r.normal(0, 0.18)

        nx = x + np.cos(ang) * seg; ny = y + np.sin(ang) * seg

        w = max(1, int(width * (1 - i / steps * 0.6)))

        d.line([(x, y), (nx, ny)], fill=ink, width=w)

        d.ellipse([nx - w / 2, ny - w / 2, nx + w / 2, ny + w / 2], fill=ink)

        if r.random() < 0.35:     # thorns

            ta = ang + r.choice([-1, 1]) * r.uniform(0.8, 1.3); tl = r.uniform(6, 14)

            d.polygon([(nx, ny), (nx + np.cos(ta) * tl, ny + np.sin(ta) * tl), (nx + np.cos(ang) * 3, ny + np.sin(ang) * 3)], fill=ink)

        if r.random() < 0.13 * (1 + depth * 0.3):

            branch(nx, ny, ang + r.choice([-1, 1]) * r.uniform(0.4, 0.9), length * r.uniform(0.35, 0.6), w * 0.6, depth + 1)

        x, y = nx, ny





branch(W + 10, -10, np.radians(150), 900, 34, 0)

branch(W + 10, 160, np.radians(170), 520, 18, 1)

a = np.array(img)[..., 3] / 255.0

rim = (binary_dilation(a > 0.5, iterations=1) & ~binary_dilation(a > 0.5, iterations=0)) if False else None

rgb = np.zeros((H, W, 3)) + INK

# a thin warm rim underneath, where the lantern catches it

m = a > 0.5

under = m & ~np.roll(m, 2, axis=0)

rgb[np.roll(under, -1, axis=0) & m] = [0.55, 0.3, 0.15]

save("branch_fg.png", rgb, a)



# ---------------------------------------------------------------- foreground: thorns and stones along the bottom

W, H = 2048, 384

img = Image.new("RGBA", (W, H), (0, 0, 0, 0))

d = ImageDraw.Draw(img)

r = np.random.default_rng(101)

base = H - 30 - 40 * (pnoise1(W, 102, base=3) * 0.5 + 0.5)

pts = [(0, H)] + [(x, base[x]) for x in range(0, W, 4)] + [(W, H)]

d.polygon(pts, fill=ink)

for _ in range(150):

    x = r.uniform(0, W); y = base[int(x) % W]

    for k in range(int(r.integers(3, 9))):

        ang = np.radians(-90 + r.normal(0, 28)); L = r.uniform(30, 150)

        xe = x + np.cos(ang) * L; ye = y + np.sin(ang) * L

        for ox in (-W, 0, W):

            d.polygon([(x - 3 + ox, y), (xe + ox, ye), (x + 3 + ox, y)], fill=ink)

for _ in range(30):

    x = r.uniform(0, W); y = base[int(x) % W]; rr = r.uniform(14, 40)

    d.ellipse([x - rr, y - rr * 0.6, x + rr, y + rr * 0.6], fill=ink)

a = np.array(img)[..., 3] / 255.0

rgb = np.zeros((H, W, 3)) + INK

m = a > 0.5

top = m & ~np.roll(m, 2, axis=0)

rgb[top] = [0.5, 0.28, 0.14]

save("thorns_fg.png", rgb, a)



