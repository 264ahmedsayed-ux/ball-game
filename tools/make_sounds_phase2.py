"""Phase 2 sound effects, 100 % synthesized from math (no samples, no recordings).

Replaces the quarantined prototype files glass.ogg / crystal.ogg / throw.ogg and adds one
break sound per material.  Pure Python, no dependencies.

Run:  python tools/make_sounds_phase2.py
Output: sounds/*.wav  (44.1 kHz, mono, 16-bit); deterministic (fixed seeds).
"""
import math
import random

import make_sounds as m
from make_sounds import SR, buf, mix, noise, lowpass, highpass, env, sweep, save, bell, semitone


def tone(freq, dur, decay, attack=0.001):
    return env([math.sin(2 * math.pi * freq * i / SR) for i in range(int(SR * dur))], decay, attack)


def ring(buf_, freq, amp, decay, start=0.0):
    i0 = int(start * SR)
    for j in range(min(len(buf_) - i0, int(6.0 / decay * SR))):
        t = j / SR
        buf_[i0 + j] += math.sin(2 * math.pi * freq * t) * math.exp(-t * decay) * amp


def click(buf_, start, amp, decay, seed):
    r = random.Random(seed)
    i0 = int(start * SR)
    prev = 0.0
    for j in range(min(len(buf_) - i0, int(6.0 / decay * SR))):
        t = j / SR
        n = r.uniform(-1, 1)
        buf_[i0 + j] += (n - prev) * 0.5 * math.exp(-t * decay) * amp
        prev = n


def fade_tail(x, ms=12):
    n = int(SR * ms / 1000)
    for k in range(min(n, len(x))):
        x[len(x) - 1 - k] *= k / n
    return x


def main():
    # ---- spark launch: a short rising zip with a crackling ember tail ----------------
    d = 0.34
    out = buf(d)
    zip_ = sweep(520, 1900, d)
    mix(out, [v * math.sin(math.pi * min(1.0, i / (SR * d))) ** 0.7 * math.exp(-(i / SR) * 7) for i, v in enumerate(zip_)], 0.0, 0.5)
    fizz = highpass(noise(d, 31), 0.25)
    mix(out, [v * math.exp(-(i / SR) * 9) * min(1.0, (i / SR) / 0.004) for i, v in enumerate(fizz)], 0.0, 0.55)
    for k in range(9):  # tiny ember pops
        click(out, 0.03 + k * 0.03 + random.Random(k).uniform(0, 0.015), 0.35, 400.0, 90 + k)
    save("launch_spark", fade_tail(out), 0.7)

    # ---- spark impact: dull tick + warm sizzle ----------------------------------------
    d = 0.28
    out = buf(d)
    click(out, 0.0, 0.9, 120.0, 41)
    mix(out, env(sweep(420, 160, d), 22), 0.0, 0.5)
    sz = highpass(noise(d, 42), 0.35)
    mix(out, [v * math.exp(-(i / SR) * 14) for i, v in enumerate(sz)], 0.0, 0.35)
    save("impact_spark", fade_tail(out), 0.6)

    # ---- chip: an obstacle is damaged but still standing -------------------------------
    d = 0.22
    out = buf(d)
    click(out, 0.0, 1.0, 160.0, 51)
    ring(out, 1350, 0.25, 40.0)
    ring(out, 2210, 0.18, 55.0)
    save("hit_chip", fade_tail(out), 0.6)

    # ---- FROST: bright ice crack, then a shower of tiny glassy tinkles ----------------
    d = 1.0
    out = buf(d)
    click(out, 0.0, 1.0, 60.0, 61)
    click(out, 0.006, 0.6, 80.0, 62)
    r = random.Random(63)
    for _ in range(30):
        st = r.uniform(0.01, 0.65)
        click(out, st, r.uniform(0.08, 0.3), 260.0, r.randint(0, 9999))
        ring(out, r.uniform(3000, 8200), r.uniform(0.04, 0.14), r.uniform(55, 130), st)
    ring(out, 1650, 0.2, 18.0)
    cr = highpass(noise(d, 64), 0.4)  # icy hiss
    mix(out, [v * math.exp(-(i / SR) * 11) for i, v in enumerate(cr)], 0.0, 0.18)
    save("break_frost", fade_tail(out), 0.85)

    # ---- RESIN: thick, wet crack and a bubbly squelch ----------------------------------
    d = 0.8
    out = buf(d)
    click(out, 0.0, 0.7, 70.0, 71)
    mix(out, env(sweep(330, 70, d), 6.5, 0.003), 0.0, 0.8)
    wet = lowpass(noise(d, 72), 0.12)
    bub = [v * (0.5 + 0.5 * math.sin(2 * math.pi * 23 * i / SR + 6 * math.sin(2 * math.pi * 5 * i / SR))) * math.exp(-(i / SR) * 5.5)
           for i, v in enumerate(wet)]
    mix(out, bub, 0.04, 2.4)
    r = random.Random(73)
    for _ in range(7):  # glooping drips
        st = r.uniform(0.1, 0.6)
        f0 = r.uniform(380, 820)
        mix(out, env(sweep(f0, f0 * 2.1, 0.07), 38, 0.002), st, 0.45)
    save("break_resin", fade_tail(out), 0.85)

    # ---- OBSIDIAN: heavy stone-glass fracture, low thump, dark ringing ------------------
    d = 1.15
    out = buf(d)
    click(out, 0.0, 1.0, 45.0, 81)
    mix(out, env(sweep(140, 42, d), 4.2, 0.002), 0.0, 1.0)
    rk = lowpass(noise(d, 82), 0.28)
    mix(out, [v * math.exp(-(i / SR) * 6.5) for i, v in enumerate(rk)], 0.0, 1.1)
    for f, a, dk in [(780, 0.22, 9.0), (1310, 0.17, 12.0), (2240, 0.1, 16.0), (3470, 0.06, 22.0)]:
        ring(out, f, a, dk, 0.0)
    r = random.Random(83)
    for _ in range(14):  # chunks landing
        st = r.uniform(0.08, 0.8)
        click(out, st, r.uniform(0.15, 0.45), 160.0, r.randint(0, 9999))
        ring(out, r.uniform(180, 520), r.uniform(0.1, 0.22), r.uniform(28, 60), st)
    save("break_obsidian", fade_tail(out), 0.9)

    # ---- BRASS: a metallic clang with inharmonic partials and scrap rattles -------------
    d = 1.1
    out = buf(d)
    click(out, 0.0, 0.8, 90.0, 91)
    base = 540.0
    for ratio, amp, dk in [(1.0, 0.32, 5.5), (2.76, 0.26, 7.0), (5.40, 0.18, 9.5), (8.93, 0.11, 14.0), (13.34, 0.07, 20.0)]:
        ring(out, base * ratio, amp, dk)
    ring(out, base * 1.004, 0.22, 5.8)  # slight beating
    r = random.Random(92)
    for _ in range(11):  # rattling scrap
        st = r.uniform(0.05, 0.7)
        click(out, st, r.uniform(0.1, 0.3), 200.0, r.randint(0, 9999))
        ring(out, r.uniform(1800, 5200), r.uniform(0.05, 0.14), r.uniform(35, 80), st)
    save("break_brass", fade_tail(out), 0.85)

    # ---- PRISM: a clean glass-chime shatter ------------------------------------------------
    d = 1.4
    out = buf(d)
    click(out, 0.0, 0.5, 90.0, 101)
    for k, n in enumerate([0, 7, 12, 16]):
        mix(out, bell(semitone(1046.5, n), 1.0, 5.0 - k * 0.5, ((1, 1.0, 1.0), (2.4, 0.3, 1.8), (4.1, 0.12, 3.0))), k * 0.035, 0.38)
    r = random.Random(102)
    for _ in range(16):
        st = r.uniform(0.02, 0.9)
        ring(out, r.uniform(3500, 9000), r.uniform(0.04, 0.1), r.uniform(30, 70), st)
    save("break_prism", fade_tail(out), 0.8)

    # ---- BLOOM: a soft pop and a falling sparkle -------------------------------------------
    d = 0.7
    out = buf(d)
    mix(out, env(sweep(520, 180, 0.16), 24, 0.002), 0.0, 0.9)
    click(out, 0.0, 0.45, 110.0, 111)
    for k, n in enumerate([12, 9, 5, 0]):
        mix(out, bell(semitone(880.0, n), 0.35, 9.0, ((1, 1.0, 1.0),)), 0.04 + k * 0.05, 0.3)
    save("break_bloom", fade_tail(out), 0.75)

    # ---- EMBER mine: a hot "whump" with crackles ------------------------------------------
    d = 0.9
    out = buf(d)
    mix(out, env(sweep(130, 36, d), 5.0, 0.003), 0.0, 1.0)
    rk = lowpass(noise(d, 121), 0.22)
    mix(out, [v * math.exp(-(i / SR) * 5.0) for i, v in enumerate(rk)], 0.0, 1.0)
    r = random.Random(122)
    for _ in range(18):
        st = r.uniform(0.02, 0.8)
        click(out, st, r.uniform(0.15, 0.5), 300.0, r.randint(0, 9999))
    save("break_ember", fade_tail(out), 0.9)


if __name__ == "__main__":
    main()
