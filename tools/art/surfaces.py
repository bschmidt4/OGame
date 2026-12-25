"""Paints the sheets everything built is covered with (client/shaders/surface.gdshader) from public domain scans.
Each scan is smoothed the way a brush would, keeping its edges, freed of blotches that would show it repeats, and pulled
to one palette. Sixteen layers, 1024 px each, four across, in the order of Mason's names:
  client/textures/built_color.webp   colour; alpha: height, dark in cracks and joints
  client/textures/built_detail.jpg   red and green: slope (green up); blue: roughness
Scans: Poly Haven and ambientCG, all CC0. Needs numpy, scipy, pillow.
  python3 -I tools/art/surfaces.py --scans DIR --out client/textures [--fetch]"""
import argparse, io, os, urllib.request, zipfile
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, uniform_filter, zoom

N = 1024
AGENT = {"User-Agent": "GameArtReference/1.0"}

def fetch(d, name):
    os.makedirs(d, exist_ok=True)
    def get(url): return urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=120).read()
    if name.islower():
        for m in ("diff", "nor_gl", "arm", "disp"):
            open(f"{d}/{name}_{m}.jpg", "wb").write(get(f"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{name}/{name}_{m}_2k.jpg"))
    else:
        z = zipfile.ZipFile(io.BytesIO(get(f"https://ambientcg.com/get?file={name}_1K-JPG.zip")))
        for k, m in (("Color", "diff"), ("NormalGL", "nor_gl"), ("Roughness", "rough"), ("Displacement", "disp")):
            for f in z.namelist():
                if f.endswith(f"_{k}.jpg"): open(f"{d}/{name}_{m}.jpg", "wb").write(z.read(f))

def load(path, mode):
    im = Image.open(path).convert(mode)
    return np.asarray(im.resize((N, N), Image.LANCZOS) if im.size != (N, N) else im, np.float32) / 255

def lab(c):  # sRGB to Oklab, where equal steps look equal
    l = np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
    m = l @ np.array([[.4122214708, .2119034982, .0883024619], [.5363325363, .6806995451, .2817188376], [.0514459929, .1073969566, .6299787005]])
    return np.cbrt(m) @ np.array([[.2104542553, 1.9779984951, .0259040371], [.793617785, -2.428592205, .7827717662], [-.0040720468, .4505937099, -.808675766]])

def rgb(k):
    m = (k @ np.array([[1, 1, 1], [.3963377774, -.1055613458, -.0894841775], [.2158037573, -.0638541728, -1.291485548]])) ** 3
    l = np.clip(m @ np.array([[4.0767416621, -1.2684380046, -.0041960863], [-3.3077115913, 2.6097574011, -.7034186147], [.2309699292, -.3413193965, 1.7076147010]]), 0, 1)
    return np.where(l <= .0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - .055)

def brush(a, r):
    """Kuwahara's filter, softened: every pixel takes after the calmest of the four squares it is a corner of."""
    if r <= 0: return a
    lum = a[..., 0]
    s = 2 * r + 1
    m = uniform_filter(a, (s, s, 0), mode="wrap")
    v = uniform_filter(lum * lum, s, mode="wrap") - uniform_filter(lum, s, mode="wrap") ** 2
    out = 0; weight = 0
    for dy in (-r, r):
        for dx in (-r, r):
            w = 1 / (1e-5 + np.roll(np.maximum(v, 0), (dy, dx), (0, 1))) ** 3
            out = out + np.roll(m, (dy, dx), (0, 1)) * w[..., None]; weight = weight + w
    return out / weight[..., None]

def seamless(a, over):
    """Folds the borders of a picture that does not repeat over one another."""
    for ax in (0, 1):
        n = a.shape[ax]; a = np.moveaxis(a, ax, 0)
        k = np.linspace(0, 1, over).reshape((-1,) + (1,) * (a.ndim - 1)); k = k * k * (3 - 2 * k)
        a = np.concatenate([a[:over] * k + a[n - over:] * (1 - k), a[over:n - over]]); a = np.moveaxis(a, 0, ax)
    f = [N / a.shape[0], N / a.shape[1]] + [1] * (a.ndim - 2)
    return zoom(a, f, order=1, mode="nearest", grid_mode=True)

def finish(c, nor, rough, high, mean, spread, tint=.6, calm=.7, r=3, relief=1.0, soft=.7, blot=7, flat=0):
    """mean: the sRGB colour the layer averages; spread: how far light and dark part (a standard deviation of lightness);
    tint: how much of the scan's own change of hue stays; calm: how much of its broad blotches goes, a blot-th of it wide; flat: what the deepest
    cracks still have of the height."""
    k = brush(lab(c), r)
    broad = gaussian_filter(k, (N / blot, N / blot, 0), mode="wrap")
    k = k - (broad - broad.mean((0, 1))) * calm
    want = lab(np.array(mean, np.float32)[None, None])[0, 0]
    m, s = k.mean((0, 1)), k[..., 0].std()
    L = (k[..., 0] - m[0]) / s
    L = np.where(L < 0, np.tanh(L / 1.7) * 1.7, np.tanh(L / 2.4) * 2.4) * spread + want[0]
    ab = (k[..., 1:] - m[1:]) * tint + want[1:] * (L / want[0])[..., None]
    c = rgb(np.concatenate([np.clip(L, .02, .98)[..., None], ab], -1))
    lo, hi = np.percentile(high, (2, 98)); high = np.clip((high - lo) / max(hi - lo, 1e-4), 0, 1) * (1 - flat) + flat
    c = np.clip(c * (.80 + .28 * np.clip(high[..., None] * 1.6, 0, 1)), 0, 1)  # paint gathers in the cracks
    xy = gaussian_filter(nor[..., :2] * 2 - 1, (soft, soft, 0), mode="wrap") * relief
    xy = xy - xy.mean((0, 1))
    l = np.maximum(np.sqrt((xy ** 2).sum(-1, keepdims=True)), 1e-6); xy = xy / l * np.minimum(l, .85)
    return c, xy * .5 + .5, gaussian_filter(rough, 1, mode="wrap"), gaussian_filter(high, .6, mode="wrap")

class Scans:
    def __init__(s, d): s.d = d
    def __call__(s, name, turn=False):
        p = f"{s.d}/{name}_"
        c, n = load(p + "diff.jpg", "RGB"), load(p + "nor_gl.jpg", "RGB")
        r = load(p + "arm.jpg", "RGB")[..., 1] if os.path.exists(p + "arm.jpg") else load(p + "rough.jpg", "L")
        h = load(p + "disp.jpg", "L") if os.path.exists(p + "disp.jpg") else lab(c)[..., 0]
        if turn:  # lay the grain along the picture: a quarter turn anticlockwise, slopes too
            c, n, r, h = (np.rot90(a) for a in (c, n, r, h))
            n = np.stack([1 - n[..., 1], n[..., 0], n[..., 2]], -1)
        return c, n, r, h

def crop(set_, y0, y1, x0, x1, over):
    return [seamless(a[int(y0 * N):int(y1 * N), int(x0 * N):int(x1 * N)], over) for a in set_]

def slope(h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    l = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([-dx / l, dy / l, 1 / l], -1) * .5 + .5

def leaded(rng):
    """Small panes between strips of lead: diamonds, five across and four high, no two tilted alike."""
    y, x = np.mgrid[0:N, 0:N] / N
    a, b = x * 5 + y * 4, x * 5 - y * 4
    i, j = np.floor(a).astype(int), np.floor(b).astype(int)
    e = np.minimum(np.minimum(a % 1, 1 - a % 1), np.minimum(b % 1, 1 - b % 1))
    who = ((i - j) % 10) * 8 + (i + j) % 8
    t = rng.random((90, 3))[who]
    wob = gaussian_filter(rng.random((N, N)), 22, mode="wrap"); wob = (wob - wob.mean()) / wob.std()
    lead = np.clip((.075 - e) / .02, 0, 1)
    k = np.stack([.56 + .10 * t[..., 0] + .02 * wob, -.022 - .014 * t[..., 1], .012 - .030 * t[..., 2] + 0 * e], -1)
    c = rgb(k) * (1 - lead[..., None]) + np.array([.22, .23, .24]) * lead[..., None]
    n = slope(wob * .006 + np.clip((.09 - e) / .05, 0, 1) ** .5 * .02, 60)
    n[..., 0] += (t[..., 0] - .5) * .10 * (1 - lead); n[..., 1] += (t[..., 1] - .5) * .10 * (1 - lead)
    return c, n[..., :2], .08 + .5 * lead, .5 + .5 * lead

def layers(s):
    yield "beam", finish(*s("rough_wood", True), (.40, .305, .225), .068, tint=.8, calm=.55, r=3, relief=1.0)
    yield "board", finish(*s("Wood048", False), (.555, .430, .305), .060, tint=.9, calm=.5, r=2, relief=1.6)
    c, n, r, h = crop(s("TreeEnd005"), .22, .80, .22, .80, 40)
    yield "end", finish(c, n, r, h, (.56, .45, .32), .070, tint=.8, calm=.8, r=3, relief=1.2)
    yield "stone", finish(*s("Rock041"), (.660, .622, .545), .042, tint=.8, calm=.6, r=3, relief=1.1)
    yield "rough", finish(*s("Rock048"), (.610, .580, .510), .048, tint=.7, calm=.9, r=5, relief=.85, soft=1.6)
    yield "rubble", finish(*s("medieval_blocks_05"), (.560, .535, .475), .095, tint=.55, calm=.7, r=4, relief=1.0, soft=1.2)
    yield "plaster", finish(*s("Plaster007"), (.800, .755, .660), .022, tint=.5, calm=.85, r=5, relief=1.1, soft=1.5, blot=24, flat=.55)
    yield "thatch", finish(*s("thatch_roof_angled"), (.565, .455, .275), .095, tint=.6, calm=.6, r=2, relief=1.0)
    yield "slate", finish(*s("Rock050"), (.400, .435, .480), .040, tint=.6, calm=.7, r=4, relief=1.1, soft=1.2)
    yield "slates", finish(*crop(s("roof_slates_03"), .10, .98, .02, .98, 24), (.400, .435, .480), .070, tint=.6, calm=.8, r=2, relief=1.2)
    yield "iron", finish(*s("Metal021"), (.330, .324, .315), .026, tint=.30, calm=.85, r=4, relief=1.0)
    yield "rust", finish(*s("Rust009"), (.365, .245, .170), .055, tint=.7, calm=.6, r=3, relief=1.4)
    yield "paving", finish(*s("monastery_stone_floor"), (.545, .520, .470), .070, tint=.6, calm=.8, r=4, relief=1.1, soft=1.2)
    yield "cloth", finish(*s("hessian_230"), (.620, .555, .440), .060, tint=.5, calm=.6, r=1, relief=1.0)
    yield "hide", finish(*crop(s("fabric_leather_02"), 0, 1, .43, 1, 60), (.430, .290, .190), .045, tint=.6, calm=.6, r=3, relief=1.3)
    yield "leaded", leaded(np.random.default_rng(4))

SCANS = "rough_wood Wood048 TreeEnd005 Rock041 Rock048 medieval_blocks_05 Plaster007 thatch_roof_angled Rock050 roof_slates_03 Metal021 Rust009 monastery_stone_floor hessian_230 fabric_leather_02".split()

if __name__ == "__main__":
    a = argparse.ArgumentParser(); a.add_argument("--scans", required=True); a.add_argument("--out", required=True); a.add_argument("--fetch", action="store_true")
    a = a.parse_args()
    if a.fetch:
        for k in SCANS: fetch(a.scans, k)
    color = np.zeros((4 * N, 4 * N, 4), np.uint8); detail = np.zeros((4 * N, 4 * N, 3), np.uint8)
    for i, (name, (c, xy, r, h)) in enumerate(layers(Scans(a.scans))):
        at = np.s_[i // 4 * N:(i // 4 + 1) * N, i % 4 * N:(i % 4 + 1) * N]
        color[at] = np.clip(np.dstack([c, h]) * 255 + .5, 0, 255)
        detail[at] = np.clip(np.dstack([xy, r]) * 255 + .5, 0, 255)
        print(f"{i:2} {name:8} colour {c.mean((0, 1)).round(3)} rough {r.mean():.2f}")
    Image.fromarray(color).save(f"{a.out}/built_color.webp", quality=88, method=6, alpha_quality=70)
    Image.fromarray(detail).save(f"{a.out}/built_detail.jpg", quality=90, subsampling=0)
