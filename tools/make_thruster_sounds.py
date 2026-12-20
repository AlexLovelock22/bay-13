"""Makes the thruster's sounds from scratch -> audio/thruster.wav, a crackling roar that loops, and audio/thruster_light.wav,
the thump as it lights.

    python tools/make_thruster_sounds.py      (needs numpy)
"""
import os, wave
import numpy as np

RATE, LONG = 44100, 5                                                    # seconds
n = RATE * LONG
rng = np.random.default_rng(13)
hz = np.fft.rfftfreq(n, 1 / RATE)


def noise(shape):
    """Noise with this much of each pitch. It's whole waves only, so it joins up with itself."""
    x = np.fft.irfft(shape(hz) * np.exp(1j * rng.uniform(0, 2 * np.pi, len(hz))), n)
    return x / np.sqrt(np.mean(x ** 2))


def write(name, x, loud):
    out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio", name + ".wav")
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x / np.max(np.abs(x)) * loud * 32767).astype("<i2").tobytes())
    print("MADE", name)


bump = lambda middle, width: lambda f: np.exp(-(np.log(np.maximum(f, 1) / middle) / width) ** 2) / np.sqrt(np.maximum(f, 20))
rumble, roar, hiss = noise(bump(70, .55)), noise(bump(360, .75)), noise(bump(2600, .6))
throb = np.clip(1 + .30 * noise(lambda f: (f > .5) * (f < 14)), .25, 2)  # uneven burning

# Crackle: sharp little shocks, a few big and many small, in flurries. Each is a steep rise and a ragged fall.
crackle = np.zeros(n)
flurry = np.clip(1 + .9 * noise(lambda f: (f > .3) * (f < 5)), 0, None)
for at in rng.integers(0, n, 150 * LONG):
    if rng.random() * 2.2 > flurry[at]:
        continue
    size = rng.pareto(2.2) * .35 + .12
    fall = rng.uniform(.0012, .0060)
    m = int(RATE * fall * 6)
    t = np.arange(m) / RATE
    pop = np.exp(-t / fall) * (.55 + .45 * np.convolve(rng.normal(size=m), np.ones(5) / 2.2, "same")) - .35 * np.exp(-t / (fall * 2.4))
    crackle[(at + np.arange(m)) % n] += min(size, 1.8) * pop             # wraps round, so the loop has no seam
x = (rumble * .95 + roar * .42) * throb + hiss * .07 * throb
x = x / np.sqrt(np.mean(x ** 2)) * .20 + crackle * .62
write("thruster", np.tanh(x * 1.35), .8)

t = np.arange(int(RATE * .7)) / RATE
thump = np.sin(2 * np.pi * np.cumsum(48 + 95 * np.exp(-t / .045)) / RATE) * np.minimum(t / .004, 1) * np.exp(-t / .16)
whoosh = roar[:len(t)] * np.minimum(t / .03, 1) * np.exp(-t / .15)
write("thruster_light", np.tanh(thump * 1.5 + whoosh * .32 + np.roll(crackle, -RATE)[:len(t)] * .5 * np.exp(-t / .25)), .8)
