"""Makes the tesla blade's sounds from scratch -> audio/tesla_hum.wav (its arcs burning, which loops) and tesla_hit_1..4.wav (them
biting into something: a hard crack, a fizzing burst of current and the thump behind it).

    python tools/make_tesla_sounds.py      (needs numpy)
"""
import os, wave
import numpy as np

RATE, LONG = 44100, 4                                                    # seconds
n = RATE * LONG
rng = np.random.default_rng(20)
t = np.arange(n) / RATE
tau = 2 * np.pi


def write(name, x, loud):
    out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio", name + ".wav")
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x / np.max(np.abs(x)) * loud * 32767).astype("<i2").tobytes())
    print("MADE", name)


def noise(middle, width, long=n):
    """Noise about one pitch. Whole waves only, so it joins up with itself."""
    hz = np.fft.rfftfreq(long, 1 / RATE)
    x = np.fft.irfft(np.exp(-(np.log(np.maximum(hz, 1) / middle) / width) ** 2) / np.sqrt(np.maximum(hz, 20)) * np.exp(1j * rng.uniform(0, tau, len(hz))), long)
    return x / np.sqrt(np.mean(x ** 2))


soften = lambda x, top: np.fft.irfft(np.fft.rfft(x) * np.exp(-(np.fft.rfftfreq(len(x), 1 / RATE) / top) ** 2), len(x))
level = lambda x: x / np.sqrt(np.mean(x ** 2))

# The hum: mains buzz, rougher and lower than the healer's, with current spitting along it. Every pitch goes round a whole
# number of times, so there's no seam.
saw = lambda f: 2 * ((f * t + .010 * np.sin(tau * 5 * t)) % 1) - 1
buzz = level(soften(saw(100) + saw(100.25) * .8 + saw(200.5) * .4, 1500))
gate = np.clip(noise(9, .6), -1.5, 2.5) * .22 + .8
spit = np.zeros(n)
for at in rng.integers(0, n, 75 * LONG):                                 # each fades in as well as out, so none of them click
    m = int(RATE * rng.uniform(.002, .012))
    spit[(at + np.arange(m)) % n] += rng.normal(size=m) * np.hanning(m) * rng.uniform(.2, 1) ** 2
write("tesla_hum", np.tanh((buzz * gate * .55 + level(noise(2600, .8)) * gate * .30 + level(soften(spit, 8000)) * .34) * .6), .7)

for i, low in enumerate((74, 66, 82, 70)):
    g = np.arange(int(RATE * .55)) / RATE
    m = len(g)
    crack = rng.normal(size=m) * np.exp(-g / .0045) * 1.5
    thump = np.sin(tau * np.cumsum(low + 190 * np.exp(-g / .018)) / RATE) * np.exp(-g / .085) * 1.1
    teeth = np.zeros(m)                                                  # the current stuttering as it burns through
    at = .004
    while at < .34:
        a, long = int(at * RATE), int(RATE * rng.uniform(.004, .013))
        k = np.arange(min(long * 4, m - a)) / RATE
        teeth[a:a + len(k)] += rng.normal(size=len(k)) * np.exp(-k / (long / RATE)) * np.exp(-at / .13) * rng.uniform(.4, 1)
        at += rng.uniform(.006, .022) * (1 + at * 4)
    ring = np.sign(np.sin(tau * np.cumsum(120 + 640 * np.exp(-g / .035)) / RATE)) * np.exp(-g / .055) * .35
    x = crack + thump + soften(teeth, 7500) * 1.0 + soften(ring, 4000)
    hz = np.fft.rfftfreq(m, 1 / RATE)
    x = np.fft.irfft(np.fft.rfft(x) / (1 + (45 / np.maximum(hz, 1)) ** 4), m)
    write("tesla_hit_%d" % (i + 1), np.tanh(x / np.max(np.abs(x)) * 2.4) * np.minimum((g[-1] - g) / .05, 1), .9)
