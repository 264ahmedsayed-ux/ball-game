"""Generates original sound effects for Glass Rush (pure Python, no dependencies).

Run:  python tools/make_sounds.py
Output: sounds/*.wav (44.1 kHz, mono, 16-bit). Existing .ogg files with the same
base name win at runtime, so you can replace any of these with your own recording.
"""
import math
import os
import random
import struct
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")


def buf(seconds):
    return [0.0] * int(SR * seconds)


def mix(dst, src, start=0.0, gain=1.0):
    i0 = int(start * SR)
    for i, v in enumerate(src):
        j = i0 + i
        if j >= len(dst):
            break
        dst[j] += v * gain


def bell(freq, dur, decay, partials=((1, 1.0, 1.0), (2.76, 0.35, 1.8), (5.4, 0.15, 3.0))):
    out = buf(dur)
    for i in range(len(out)):
        t = i / SR
        s = 0.0
        for ratio, amp, dk in partials:
            s += math.sin(2 * math.pi * freq * ratio * t) * amp * math.exp(-t * decay * dk)
        out[i] = s * min(1.0, t * 800)
    return out


def noise(dur, seed=1):
    r = random.Random(seed)
    return [r.uniform(-1, 1) for _ in range(int(SR * dur))]


def lowpass(x, a):
    y, out = 0.0, []
    for v in x:
        y += a * (v - y)
        out.append(y)
    return out


def highpass(x, a):
    lp = lowpass(x, a)
    return [v - l for v, l in zip(x, lp)]


def env(x, decay, attack=0.002):
    return [v * math.exp(-(i / SR) * decay) * min(1.0, (i / SR) / attack) for i, v in enumerate(x)]


def sweep(f0, f1, dur, wave_fn=math.sin):
    out, ph = [], 0.0
    n = int(SR * dur)
    for i in range(n):
        f = f0 + (f1 - f0) * (i / n)
        ph += 2 * math.pi * f / SR
        out.append(wave_fn(ph))
    return out


def save(name, x, peak=0.8):
    m = max(0.0001, max(abs(v) for v in x))
    g = peak / m
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v * g)) * 32767)) for v in x))
    print("wrote", os.path.relpath(path))


def semitone(base, n):
    return base * 2 ** (n / 12)


def main():
    os.makedirs(OUT, exist_ok=True)

    # Streak ladder: a soft bell on a rising pentatonic scale (12 steps).
    scale = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26]
    for i, n in enumerate(scale):
        save("streak%d" % i, bell(semitone(523.25, n), 0.4, 7.0))

    # Combo up: quick bright major arpeggio. Combo reset: two dull falling notes.
    up = buf(0.7)
    for k, n in enumerate([0, 4, 7, 12]):
        mix(up, bell(semitone(659.25, n), 0.5, 6.0), k * 0.07)
    save("combo_up", up)
    rs = buf(0.5)
    mix(rs, bell(392.0, 0.35, 10.0, ((1, 1.0, 1.0),)), 0.0)
    mix(rs, bell(293.66, 0.4, 10.0, ((1, 1.0, 1.0),)), 0.12)
    save("combo_reset", rs)

    # Pickup: two-note rising blip.
    pk = buf(0.25)
    mix(pk, bell(880.0, 0.15, 12.0, ((1, 1.0, 1.0),)), 0.0)
    mix(pk, bell(1318.5, 0.18, 12.0, ((1, 1.0, 1.0),)), 0.07)
    save("pickup", pk)

    # UI clicks.
    cd = buf(0.08)
    mix(cd, env(sweep(900, 500, 0.08), 60), 0.0)
    mix(cd, env(highpass(noise(0.08, 3), 0.3), 150), 0.0, 0.3)
    save("click_down", cd)
    cu = buf(0.06)
    mix(cu, env(sweep(1400, 1000, 0.06), 80), 0.0)
    save("click_up", cu, 0.6)

    # Crash: dull thud plus low-passed noise.
    cr = buf(0.6)
    mix(cr, env(sweep(150, 45, 0.6), 7.0), 0.0, 1.0)
    mix(cr, env(lowpass(noise(0.6, 5), 0.25), 9.0), 0.0, 0.9)
    save("crash", cr)

    # Explosions: three variants (different seeds and pitches).
    for i, (seed, f0, dur) in enumerate([(11, 90, 1.0), (12, 70, 1.2), (13, 110, 0.9)]):
        ex = buf(dur)
        sweep_lp = []
        n = noise(dur, seed)
        a = 0.35
        y = 0.0
        for k, v in enumerate(n):
            a = 0.4 * math.exp(-(k / SR) * 3.5) + 0.02
            y += a * (v - y)
            sweep_lp.append(y)
        mix(ex, env(sweep_lp, 3.0), 0.0, 1.0)
        mix(ex, env(sweep(f0, 30, dur), 3.5), 0.0, 0.9)
        save("explosion%d" % i, ex)

    # Transition: a rising then falling filtered whoosh.
    tr = buf(0.9)
    nz = noise(0.9, 21)
    y = 0.0
    for k, v in enumerate(nz):
        t = k / SR
        a = 0.02 + 0.3 * math.sin(math.pi * t / 0.9) ** 2
        y += a * (v - y)
        tr[k] = y * math.sin(math.pi * t / 0.9)
    mix(tr, [v * 0.3 for v in sweep(300, 900, 0.9)], 0.0, 0.3)
    save("transition", tr)

    # Game over: falling minor notes with a slow decay.
    go = buf(1.4)
    for k, n in enumerate([0, -3, -7, -12]):
        mix(go, bell(semitone(440.0, n), 0.9, 3.5), k * 0.16)
    save("gameover", go)

    # Win: major arpeggio with a held top note.
    wn = buf(1.6)
    for k, n in enumerate([0, 4, 7, 12, 16]):
        mix(wn, bell(semitone(523.25, n), 1.2, 3.0), k * 0.1)
    save("win", wn)

    # Rewind: a rising warbling sweep. Slow-mo: a falling sweep with a sub tone.
    rw = sweep(200, 1400, 0.8)
    rw = [v * (0.6 + 0.4 * math.sin(2 * math.pi * 14 * i / SR)) * math.sin(math.pi * i / len(rw)) for i, v in enumerate(rw)]
    save("rewind", rw)
    sm = sweep(700, 90, 1.0)
    sm = [v * math.exp(-(i / SR) * 1.5) for i, v in enumerate(sm)]
    save("slowmo", sm)


if __name__ == "__main__":
    main()
