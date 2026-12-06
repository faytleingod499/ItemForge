#!/usr/bin/env python3
"""Generates the Lighthouse Rod example's inventory icon (64x64) and its foghorn sound (ogg) with numpy/PIL/ffmpeg.
Everything is made from code, so there are no third-party assets. Usage: make_example_assets.py <out_dir>"""
import sys, os, wave, subprocess, math
import numpy as np
from PIL import Image, ImageDraw

out = sys.argv[1]
os.makedirs(out, exist_ok=True)

# ---- icon: a red and white striped rod leaning to the right, yellow light at the tip (drawn big, then shrunk) ----
S = 8
img = Image.new("RGBA", (64 * S, 64 * S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
x0, y0, x1, y1 = 12 * S, 56 * S, 50 * S, 12 * S
n = 9
for i in range(n):
    a, b = i / n, (i + 1) / n
    col = (205, 40, 40, 255) if i % 2 == 0 else (245, 245, 245, 255)
    p0 = (x0 + (x1 - x0) * a, y0 + (y1 - y0) * a)
    p1 = (x0 + (x1 - x0) * b, y0 + (y1 - y0) * b)
    w = int((5.2 - 3.0 * a) * S)
    d.line([p0, p1], fill=col, width=w)
# dark outline pass for readability
glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
g = ImageDraw.Draw(glow)
cx, cy = x1 + 2 * S, y1 - 2 * S
for r, al in ((9, 50), (6, 110), (4, 255)):
    g.ellipse([cx - r * S, cy - r * S, cx + r * S, cy + r * S], fill=(255, 215, 60, al))
img = Image.alpha_composite(img, glow)
img = img.resize((64, 64), Image.LANCZOS)
img.save(os.path.join(out, "icon.png"))

# ---- foghorn: a low two-note horn, slow swell, a little brass buzz, soft tail ----
sr = 44100
dur = 2.6
t = np.arange(int(sr * dur)) / sr
def horn(f, start, length):
    tt = t - start
    env = np.clip(tt / 0.35, 0, 1) * np.clip((length - tt) / 0.7, 0, 1)
    env = np.where((tt >= 0) & (tt <= length), env, 0.0)
    sig = np.zeros_like(t)
    for h, amp in ((1, 1.0), (2, 0.55), (3, 0.38), (4, 0.22), (5, 0.12)):
        sig += amp * np.sin(2 * math.pi * f * h * t + 0.3 * np.sin(2 * math.pi * 5.0 * t))
    return sig * env
sig = horn(98.0, 0.0, 1.5) * 0.6 + horn(73.4, 0.55, 1.9)
# gentle low-pass by moving average so it sounds distant
k = 60
sig = np.convolve(sig, np.ones(k) / k, mode="same")
sig = sig / np.max(np.abs(sig)) * 0.8
pcm = (sig * 32767).astype("<i2")
wav = os.path.join(out, "foghorn.wav")
with wave.open(wav, "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(pcm.tobytes())
subprocess.check_call(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", os.path.join(out, "foghorn.ogg")])
os.remove(wav)
print("wrote icon.png and foghorn.ogg to", out)
