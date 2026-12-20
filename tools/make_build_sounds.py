"""Makes the build gun's sounds from scratch -> audio/build_*.wav.

    python tools/make_build_sounds.py      (needs numpy)
"""
import os, wave
import numpy as np

AUDIO = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")
RATE = 44100
rng = np.random.default_rng(13)


def write(name, x, peak):
    x = x * peak / np.abs(x).max()
    fade = min(len(x), 600)
    x[-fade:] *= np.linspace(1, 0, fade)                                 # no click at the end
    with wave.open(os.path.join(AUDIO, name + ".wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(RATE)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print(name, "%.2f s" % (len(x) / RATE))


def time(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def sweep(t, start, end, quick):
    return np.sin(2 * np.pi * np.cumsum(end + (start - end) * np.exp(-t / quick)) / RATE)


def band(x, low, high):
    f, hz = np.fft.rfft(x), np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(f / np.sqrt(1 + (hz / high) ** 4) * (1 - 1 / np.sqrt(1 + (hz / low) ** 4)), len(x))


def later(x, seconds):
    return np.concatenate([np.zeros(int(seconds * RATE)), x])[:len(x)]


def clunk(t, pitch):
    """Metal settling onto metal: a thud, a knock, and a short dull ring."""
    thud = sweep(t, 190 * pitch, 72 * pitch, .022) * np.exp(-t / .055)
    knock = band(rng.normal(size=len(t)), 500, 2600) * np.exp(-t / .009)
    ring = sum(a * np.sin(2 * np.pi * hz * pitch * t + p) * np.exp(-t / d) for hz, a, d, p in ((523, .30, .060, 0), (911, .20, .042, 1), (1487, .13, .028, 2), (2270, .07, .018, 3)))
    return thud * 1.1 + knock * 1.0 + ring


if __name__ == "__main__":
    for i, pitch in enumerate((1.0, .93, 1.08)):
        t = time(.42)
        zap = sweep(t, 620 * pitch, 2100 * pitch, .030) * np.sin(2 * np.pi * 55 * t) ** 2 * np.exp(-t / .030) * np.minimum(t / .003, 1)
        fizz = band(rng.normal(size=len(t)), 2500, 7000) * np.exp(-t / .035) * np.minimum(t / .004, 1)
        write("build_place_%d" % (i + 1), zap * .38 + fizz * .16 + later(clunk(t, pitch), .045), .72)
    for i, pitch in enumerate((1.0, 1.07)):
        t = time(.36)
        zap = sweep(t, 1500 * pitch, 240 * pitch, .060) * np.exp(-t / .070) * np.minimum(t / .003, 1)
        fizz = band(rng.normal(size=len(t)), 900, 4500) * np.exp(-((t - .05) / .045) ** 2)
        write("build_remove_%d" % (i + 1), zap * .45 + fizz * .35 + clunk(t, 1.35 * pitch) * .45, .62)
    t = time(.10)
    write("build_turn", band(rng.normal(size=len(t)), 1200, 5000) * np.exp(-t / .004) + .5 * np.sin(2 * np.pi * 1150 * t) * np.exp(-t / .012), .34)
    t = time(.20)
    write("build_pick", np.sin(2 * np.pi * 880 * t) * np.exp(-t / .03) + later(np.sin(2 * np.pi * 1318 * t) * np.exp(-t / .045), .055), .26)
    t = time(.20)
    write("build_deny", band(np.sign(np.sin(2 * np.pi * 118 * t)) * np.minimum(t / .004, 1) * np.exp(-t / .07), 60, 900), .34)
