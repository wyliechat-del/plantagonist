"""Makes the farm gate's chain rattle (build 25P, remade in 25R to sound
like Wylie's reference: a light, bright jingle of small links, nearly all
its sound above 8 kHz, clinks 30 to 80 ms apart in bursts as the chain is
shaken). Each clink is a few short-lived high tones at random pitches (a
small steel link rings at partials that aren't whole multiples) plus a tiny
tick, so it is our own and can be uploaded to Roblox freely.

Usage (from the repo root):
  python3 scripts/models/make_chain_sound.py models/map/sounds
Writes gate-chain.wav (SECONDS long).
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 44100
SECONDS = 1.3
# Bursts of clinks: (start s, how many, gap range s, loudness). The first is
# the gate swinging into the chain, the next two the chain settling.
BURSTS = [(0.0, 10, (0.02, 0.05), 1.0), (0.45, 6, (0.03, 0.07), 0.6), (0.85, 3, (0.04, 0.09), 0.3)]
LOW_HZ, HIGH_HZ = 7000, 14000      # where each clink's tones fall
TONES = 5
rng = np.random.default_rng(42)


def highpass(x, hz):
    return sosfilt(butter(4, hz, btype="high", fs=RATE, output="sos"), x)


def clink(n, at, loud):
    t = np.arange(n) / RATE - at
    on = t >= 0
    tt = t[on]
    out = np.zeros(n)
    for _ in range(TONES):
        f = rng.uniform(LOW_HZ, HIGH_HZ)
        decay = rng.uniform(0.008, 0.035)
        out[on] += rng.uniform(0.3, 1.0) * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.3)) * np.exp(-tt / decay)
    # The tick of metal on metal.
    tick = np.zeros(n)
    tick[on] = rng.standard_normal(on.sum()) * np.exp(-tt / 0.0015)
    out += 1.5 * highpass(tick, 4000)
    return loud * out


def rattle():
    n = int(RATE * SECONDS)
    x = np.zeros(n)
    for start, count, gap, loud in BURSTS:
        at = start
        for k in range(count):
            fade = 1 - 0.5 * k / count
            x += clink(n, at, loud * fade * rng.uniform(0.5, 1.0))
            at += rng.uniform(*gap)
    x = highpass(x, 3000)
    end = np.clip((SECONDS - np.arange(n) / RATE) / 0.1, 0, 1)
    return x * end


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
