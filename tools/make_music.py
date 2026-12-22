"""Generates the endless-mode music loops for Glass Rush (pure Python, no dependencies).

Run:  python tools/make_music.py
Output: music/music_<tier>.wav (44.1 kHz, mono, 16-bit), one seamless 4-bar loop per tempo tier.
Tier t plays at MUSIC_BPM_BASE + t * MUSIC_BPM_STEP BPM (keep these in sync with scripts/core/config.gd).
Everything is synthesized from sine/noise maths: original, no samples, no third-party material.
Layers are added as the tier rises, so every level feels busier as well as faster.
"""
import math
import os
import random
import struct
import wave

SR = 44100
BPM_BASE = 120
BPM_STEP = 12
TIERS = 8
BARS = 4
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "music")

# A minor: Am - F - C - G, one chord per bar
ROOTS = [57, 53, 48, 55]                         # MIDI root of each bar (bass plays an octave lower)
CHORDS = [[0, 3, 7], [0, 4, 7], [0, 4, 7], [0, 4, 7]]
CHORDS[0] = [0, 3, 7]                            # A minor
CHORDS[1] = [0, 4, 7]                            # F major
CHORDS[2] = [0, 4, 7]                            # C major
CHORDS[3] = [0, 4, 7]                            # G major


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def add(dst, src, start, gain=1.0):
    """Mix src into dst at sample index start, wrapping around the end (seamless loop)."""
    n = len(dst)
    for i, v in enumerate(src):
        dst[(start + i) % n] += v * gain


def kick():
    out = []
    n = int(SR * 0.20)
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = 45 + 110 * math.exp(-t * 28)
        ph += 2 * math.pi * f / SR
        out.append(math.sin(ph) * math.exp(-t * 11) * 1.0)
    return out


def noise_burst(dur, decay, hp=0.6, rng=None):
    out = []
    prev = 0.0
    for i in range(int(SR * dur)):
        t = i / SR
        x = rng.uniform(-1, 1)
        y = x - prev * hp          # crude high-pass: brighter hiss
        prev = x
        out.append(y * math.exp(-t * decay))
    return out


def tone(freq, dur, decay, harmonics, attack=0.004):
    out = []
    n = int(SR * dur)
    for i in range(n):
        t = i / SR
        env = min(1.0, t / attack) * math.exp(-t * decay)
        s = 0.0
        for k, amp in harmonics:
            s += math.sin(2 * math.pi * freq * k * t) * amp
        out.append(s * env)
    return out


SAW = [(1, 1.0), (2, 0.5), (3, 0.33), (4, 0.25), (5, 0.2)]
SQUARE = [(1, 1.0), (3, 0.33), (5, 0.2), (7, 0.14)]
BELL = [(1, 1.0), (2.76, 0.35), (5.4, 0.15)]


def render(tier):
    bpm = BPM_BASE + tier * BPM_STEP
    beat = 60.0 / bpm
    bar_samples = int(round(beat * 4 * SR))
    total = bar_samples * BARS
    step = beat / 4                                # one 16th note
    rng = random.Random(1000 + tier)
    buf = [0.0] * total

    def at(bar, sixteenth):
        return int(round((bar * 16 + sixteenth) * step * SR)) % total

    k = kick()
    clap = noise_burst(0.14, 22, 0.3, rng)
    hat = noise_burst(0.045, 70, 0.85, rng)
    ohat = noise_burst(0.12, 28, 0.85, rng)

    for bar in range(BARS):
        root = ROOTS[bar]
        chord = CHORDS[bar]
        # kick: four on the floor (tier 0 skips the "and" of 4 for a calmer start)
        for b in range(4):
            add(buf, k, at(bar, b * 4), 0.95)
        if tier >= 3:                               # extra off-beat kick push
            add(buf, k, at(bar, 14), 0.5)
        # clap on 2 and 4
        if tier >= 2:
            for b in (1, 3):
                add(buf, clap, at(bar, b * 4), 0.45)
        # hats: 8ths, then 16ths from tier 4, open hat on the off-beats from tier 5
        if tier >= 1:
            stride = 1 if tier >= 4 else 2
            for s in range(0, 16, stride):
                accent = 1.0 if s % 4 == 2 else 0.55
                add(buf, hat, at(bar, s), 0.22 * accent)
        if tier >= 5:
            for s in (2, 6, 10, 14):
                add(buf, ohat, at(bar, s), 0.16)
        # bass: rolling 8ths on the root, octave jump on the last 8th
        bass_dur = step * 1.8
        for s in range(0, 16, 2):
            note = root - 12 + (12 if s == 14 else 0)
            add(buf, tone(hz(note), bass_dur, 7.0, SAW), at(bar, s), 0.34)
        # arpeggio: 16ths (8ths in the two calmest tiers), up an octave on higher tiers
        arp_oct = 12 if tier >= 4 else 0
        arp_stride = 2 if tier < 2 else 1
        pattern = [0, 1, 2, 1, 0, 2, 1, 2]
        for idx, s in enumerate(range(0, 16, arp_stride)):
            note = root + 12 + arp_oct + chord[pattern[idx % len(pattern)]]
            add(buf, tone(hz(note), step * 2.2, 9.0, SQUARE), at(bar, s), 0.13)
        # lead bell on the chord's top note every bar (tier 3+), a second one halfway (tier 6+)
        if tier >= 3:
            add(buf, tone(hz(root + 24 + chord[2]), beat * 1.8, 2.6, BELL), at(bar, 0), 0.17)
        if tier >= 6:
            add(buf, tone(hz(root + 24 + chord[1]), beat * 1.4, 3.0, BELL), at(bar, 8), 0.14)

    peak = max(abs(x) for x in buf) or 1.0
    return [math.tanh(x / peak * 1.6) * 0.78 for x in buf], bpm


def write(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in samples))


def main():
    os.makedirs(OUT, exist_ok=True)
    for tier in range(TIERS):
        samples, bpm = render(tier)
        path = os.path.join(OUT, "music_%d.wav" % tier)
        write(path, samples)
        print("music_%d.wav  %3d BPM  %.1f s" % (tier, bpm, len(samples) / SR))


if __name__ == "__main__":
    main()
