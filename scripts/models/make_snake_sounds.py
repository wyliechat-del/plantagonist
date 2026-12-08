"""Makes the snake's flee sounds (build 25G round 5): a hiss, then a rattle.
Both are made from filtered noise, so they are our own and can be uploaded
to Roblox as audio without any licence worries.

Usage (from the repo root):
  python3 scripts/models/make_snake_sounds.py models/creatures/sounds
Writes snake-hiss.wav (HISS_SECONDS) and snake-rattle.wav (RATTLE_SECONDS,
made to loop: the game plays it looped while the snake is coiled).
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 44100
HISS_SECONDS = 0.9
RATTLE_SECONDS = 1.0
RATTLE_HZ = 28          # clicks a second (a real rattle is about 40-60; slower reads better)
rng = np.random.default_rng(25)


def band(x, lo, hi):
    return sosfilt(butter(4, [lo, hi], btype="band", fs=RATE, output="sos"), x)


def write(path, x):
    x = x / np.max(np.abs(x)) * 0.8
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def hiss():
    n = int(RATE * HISS_SECONDS)
    t = np.arange(n) / RATE
    x = band(rng.standard_normal(n), 2500, 9000)
    env = np.minimum(1, t / 0.06) * np.clip((HISS_SECONDS - t) / 0.35, 0, 1) ** 1.5
    return x * env


def rattle():
    n = int(RATE * RATTLE_SECONDS)
    t = np.arange(n) / RATE
    x = band(rng.standard_normal(n + RATE), 1800, 8000)[RATE:]   # skip the filter's start
    # Each click: a fast attack and a short decay, RATTLE_HZ times a second
    # (a whole number of clicks in the clip, so it loops without a jump).
    clicks = round(RATTLE_HZ * RATTLE_SECONDS)
    phase = (t * clicks / RATTLE_SECONDS) % 1
    env = np.exp(-phase / 0.18) * np.minimum(1, phase / 0.01)
    return x * (0.15 + env)


if __name__ == "__main__":
    out = sys.argv[1]
    write(f"{out}/snake-hiss.wav", hiss())
    write(f"{out}/snake-rattle.wav", rattle())
    print("written to", out)
