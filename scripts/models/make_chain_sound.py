"""Makes the farm gate's chain rattle (build 25P): a hard clank as the
chain pulls tight, then smaller clinks as the links settle. Made from
decaying inharmonic tones (metal rings at partials that aren't whole
multiples), so it is our own and can be uploaded to Roblox freely.

Usage (from the repo root):
  python3 scripts/models/make_chain_sound.py models/map/sounds
Writes gate-chain.wav (SECONDS long).
"""
import sys
import wave

import numpy as np

RATE = 44100
SECONDS = 0.8
# Ratios of a small steel link's ring (inharmonic) and how fast each dies.
PARTIALS = [(1.0, 1.0, 0.05), (2.76, 0.6, 0.035), (5.40, 0.4, 0.025), (8.93, 0.25, 0.018)]
rng = np.random.default_rng(25)


def clink(n, at, pitch, loud):
    t = np.arange(n) / RATE - at
    out = np.zeros(n)
    on = t >= 0
    for ratio, gain, decay in PARTIALS:
        f = pitch * ratio * rng.uniform(0.98, 1.02)
        out[on] += gain * np.sin(2 * np.pi * f * t[on]) * np.exp(-t[on] / decay)
    # A short scrape of noise on the hit.
    out[on] += 0.5 * rng.standard_normal(on.sum()) * np.exp(-t[on] / 0.004)
    return loud * out


def rattle():
    n = int(RATE * SECONDS)
    x = np.zeros(n)
    x += clink(n, 0.0, 1150, 1.0)          # the chain snapping tight
    x += clink(n, 0.012, 1530, 0.7)
    at = 0.05
    loud = 0.55
    while at < SECONDS - 0.15:              # links settling, quieter and quieter
        x += clink(n, at, rng.uniform(1300, 2600), loud * rng.uniform(0.6, 1.0))
        at += rng.uniform(0.025, 0.07)
        loud *= 0.82
    fade = np.clip((SECONDS - np.arange(n) / RATE) / 0.1, 0, 1)
    return x * fade


def write(path, x):
    x = x / np.max(np.abs(x)) * 0.8
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    out = sys.argv[1]
    write(f"{out}/gate-chain.wav", rattle())
    print("written to", out)
