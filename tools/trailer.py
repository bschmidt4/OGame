#!/usr/bin/env python3
"""Cuts the trailer together: pictures from tests/trailer.gd, the score from tools/score.py, and the game's own
sounds where the film says they were heard. 96 beats a minute at 24 frames a second: 15 frames to a beat.
    tools/trailer.py FILM_DIR SOUND_DIR OUT.mp4 [--score score.npy] [--draft]
Needs ffmpeg, numpy and Pillow."""
import json, os, subprocess, sys, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
sys.path.insert(0, os.path.dirname(__file__))
FPS, BEAT, R = 24, 15, 44100
W, H = 1280, 720
film, sounds, out = sys.argv[1:4]
opt = lambda k: sys.argv[sys.argv.index(k) + 1] if k in sys.argv else None

# shot, beats, first frame of it used; None is black
CUT = [("wake", 4, 0), ("loom", 3, 0), (None, 1, 0),
    ("dawn", 8, 0), ("fall", 4, 0), ("climb", 4, 0), ("glide", 6, 0), ("blossom", 3, 0), ("snow", 2, 6), ("desert", 3, 0), ("gloam", 3, 0), ("ash", 3, 0),
    ("home", 5, 0), ("herd", 2, 8), ("wolf", 3, 0), ("nave", 2, 8), ("storm", 2, 14), ("keg", 2, 6), ("gate", 4, 0),
    ("howl", 4, 0), ("pounce", 4, 0), ("leap", 4, 0), ("roll", 8, 0), ("breath", 3, 0), ("quake", 3, 0), ("nova", 4, 0), ("crit", 4, 0), (None, 2, 0),
    ("fell", 5, 0), ("title", 10, 0)]
# beat in, beat out, words, height on the screen
WORDS = [(9.5, 15, "WAKE WITH NOTHING", .90), (26.4, 32, "ONE ENDLESS WORLD", .80), (44.4, 48.6, "BUILD WHAT LASTS", .80), (60.4, 63.6, "FACE WHAT WAITS", .80)]

def font(name, size):
    for d in ("/usr/share/fonts/truetype/crosextra/", "/usr/share/fonts/truetype/dejavu/", ""):
        for n in (name, "Caladea-Regular.ttf", "DejaVuSerif.ttf"):
            try: return ImageFont.truetype(d + n, size)
            except OSError: pass
    return ImageFont.load_default(size)

def spaced(words, size, gap, name="Caladea-Regular.ttf", fill=(255, 247, 232)):
    """Letters set wide, with a soft shade behind so they read on snow and on night."""
    f = font(name, size); xs = [f.getlength(c) for c in words]; w = int(sum(xs) + gap * (len(words) - 1))
    mask = Image.new("L", (w + 160, size * 2 + 80), 0); d = ImageDraw.Draw(mask); x = 80
    for c, a in zip(words, xs): d.text((x, 40), c, font=f, fill=255); x += a + gap
    shade = ImageChops.lighter(mask.filter(ImageFilter.GaussianBlur(size * .16)).point(lambda v: min(255, int(v * 1.6))), mask.filter(ImageFilter.GaussianBlur(size * .75)).point(lambda v: min(255, int(v * 2.6))))
    return mask, shade, fill

def lay(im, art, cy, a, scale=1.0):
    mask, shade, fill = art
    if scale != 1.0:
        z = (int(mask.width * scale), int(mask.height * scale)); mask, shade = mask.resize(z, Image.LANCZOS), shade.resize(z)
    x, y = (W - mask.width) // 2, int(H * cy) - mask.height // 2
    im.paste((8, 9, 14), (x, y), shade.point(lambda v: int(v * .70 * a))); im.paste(fill, (x, y), mask.point(lambda v: int(v * a)))

ease = lambda k: max(0.0, min(1.0, k)) ** 2 * (3 - 2 * max(0.0, min(1.0, k)))
total = sum(c[1] for c in CUT) * BEAT
yy, xx = np.mgrid[0:H, 0:W]
corner = 1 - .26 * np.clip((((xx / W - .5) * 1.15) ** 2 + (yy / H - .5) ** 2) * 2.2 - .12, 0, 1)
VIG = Image.fromarray((np.repeat(corner[..., None], 3, 2) * 255).astype(np.uint8))

def picture():
    beat = 0; at = 0
    cards = [(a, b, spaced(t, 48, 17), y) for a, b, t, y in WORDS]
    name, under = spaced("OGAME", 118, 58), spaced("ONE WORLD.  NO EDGE.", 28, 12, fill=(255, 226, 176))
    foot = spaced("In development. Filmed in the game engine.", 19, 2, "Carlito-Regular.ttf", (240, 240, 240))
    title_at = sum(c[1] for c in CUT[:-1]) * BEAT
    for shot, beats, first in CUT:
        for i in range(beats * BEAT):
            if shot is None: im = Image.new("RGB", (W, H))
            else:
                p = f"{film}/{shot}/{first + i:04d}.jpg"
                if not os.path.exists(p):  # a draft, or a shot that ran out: hold the last there is
                    have = sorted(os.listdir(f"{film}/{shot}")) if os.path.isdir(f"{film}/{shot}") else []
                    have = [h for h in have if h <= f"{first + i:04d}.jpg"] or have[:1]
                    p = f"{film}/{shot}/{have[-1]}" if have else None
                im = Image.open(p).convert("RGB") if p else Image.new("RGB", (W, H), (60, 0, 60))
                if im.size != (W, H): im = im.resize((W, H))
                im = ImageChops.multiply(im, VIG)
            b = at / BEAT
            for a, z, art, y in cards:
                if a <= b < z: lay(im, art, y, ease((b - a) / .8) * ease((z - b) / .7), 1 + .025 * (b - a) / (z - a))
            if shot == "fell" and i < 10: im = Image.blend(Image.new("RGB", (W, H)), im, ease(i / 10))
            if shot == "fell" and i >= beats * BEAT - 12: im = Image.blend(im, Image.new("RGB", (W, H)), ease((i - beats * BEAT + 13) / 12))
            if shot == "title":
                if i < 16: im = Image.blend(Image.new("RGB", (W, H)), im, ease(i / 16))
                lay(im, name, .40, ease((i - 14) / 26), 1 + .03 * i / 150); lay(im, under, .555, ease((i - 40) / 22)); lay(im, foot, .945, .8 * ease((i - 55) / 20))
                if i >= beats * BEAT - 24: im = Image.blend(im, Image.new("RGB", (W, H)), ease((i - beats * BEAT + 25) / 24))
            yield im
            at += 1

def load(k):
    with wave.open(f"{sounds}/snd_{k}.wav") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768
        return x.reshape(-1, w.getnchannels())[:, 0], w.getframerate()

def sound():
    n = int(total / FPS * R) + R; mix = np.zeros((n, 2), np.float32); cache = {}
    def add(k, frame, db, pitch=1.0, pan=0.0, secs=None):
        if k not in cache: cache[k] = load(k)
        x, r = cache[k]
        if secs: x = np.tile(x, int(secs * r * pitch / len(x)) + 1)[:int(secs * r * pitch)]
        m = int(len(x) / r / pitch * R); y = np.interp(np.arange(m) * r * pitch / R, np.arange(len(x)), x)
        if secs: f = min(m // 3, R // 6); y[:f] *= np.linspace(0, 1, f); y[-f:] *= np.linspace(1, 0, f)
        i = int(frame / FPS * R); y = y[:max(0, n - i)] * 10 ** (db / 20)
        mix[i:i + len(y), 0] += y * (1 - max(pan, 0) * .6); mix[i:i + len(y), 1] += y * (1 + min(pan, 0) * .6)
    at = 0
    for shot, beats, first in CUT:
        j = f"{film}/{shot}.json"
        if shot and os.path.exists(j):
            for f, k, db, pitch in json.load(open(j)):
                if first - 2 <= f < first + beats * BEAT and os.path.exists(f"{sounds}/snd_{k}.wav"): add(k, max(0, at + f - first), db - 5.0, pitch)
        air = {"dawn": ("wind", -19), "glide": ("wind", -8), "climb": ("wind", -13), "snow": ("wind", -9), "desert": ("wind", -14), "fall": ("brook", -9), "fen": ("brook", -20), "storm": ("drops", -7), "title": ("wind", -17), "gate": ("wind", -15)}.get(shot)
        if air: add(air[0], at, air[1], .8 if air[0] == "brook" else 1.0, 0, beats * BEAT / FPS)
        if shot in ("dawn", "blossom", "snow", "desert", "gloam", "ash", "nave"):  # feet
            step = 6.6 if shot != "desert" else 5.4
            for i in range(int(beats * BEAT / step)): add("tread", at + i * step, -24 + (i % 2) * 1.5, 2.2 + .15 * (i % 3), -.2 + .4 * (i % 2))
        if shot == "fell": add("felled", at, -4)
        at += beats * BEAT
    score = np.load(opt("--score")) if opt("--score") else __import__("score").score()
    m = min(n, len(score)); mix[:m] += score[:m] * .50
    f = int(1.4 * R); end = int(total / FPS * R); mix[end - f:end] *= np.linspace(1, 0, f)[:, None] ** 1.3; mix = mix[:end]
    # a gentle limiter: look ahead 5 ms, let go over 120
    pk = np.abs(mix).max(1); w = R // 200; q = np.maximum.reduceat(pk, np.arange(0, len(pk), w)); g = np.minimum(1, .86 / np.maximum(q, 1e-6))
    g = np.minimum(g, np.minimum(np.r_[g[1:], 1], np.r_[g[2:], 1, 1])); s = np.empty_like(g); v = 1.0
    for i, a in enumerate(g): v = a if a < v else v + (a - v) * .04; s[i] = v
    mix *= np.interp(np.arange(len(pk)), np.arange(len(s)) * w, s)[:, None]
    with wave.open(out + ".wav", "wb") as o:
        o.setnchannels(2); o.setsampwidth(2); o.setframerate(R); o.writeframes((np.clip(mix, -1, 1) * 32000).astype(np.int16).tobytes())

if __name__ == "__main__":
    print("%d frames, %.1f s" % (total, total / FPS)); sound()
    ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", out + ".wav",
        "-c:v", "libx264", "-preset", "veryfast" if "--draft" in sys.argv else "slow", "-crf", "26" if "--draft" in sys.argv else "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "224k", "-movflags", "+faststart", "-shortest", out], stdin=subprocess.PIPE)
    for im in picture(): ff.stdin.write(im.tobytes())
    ff.stdin.close(); sys.exit(ff.wait())
