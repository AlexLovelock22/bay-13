"""Makes the nano healer's sounds from scratch -> audio/nano_beam.wav (soft electric static that loops), nano_start.wav (a beam
taking hold) and nano_grow_1..3.wav (a block
snapped back on) and nano_mend_1..3.wav (a damaged block made good).

    python tools/make_nano_sounds.py      (needs numpy)
"""
import os, wave
import numpy as np

RATE, LONG = 44100, 4                                                    # seconds
n = RATE * LONG
rng = np.random.default_rng(13)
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


# The drone: smooth, airy static that swells slowly, with soft crackles in it and the faintest electric buzz underneath.
# Every pitch goes round a whole number of times, so there's no seam.
def soften(x, top):
    """Takes off what's above a pitch, gently."""
    return np.fft.irfft(np.fft.rfft(x) * np.exp(-(np.fft.rfftfreq(len(x), 1 / RATE) / top) ** 2), len(x))


level = lambda x: x / np.sqrt(np.mean(x ** 2))
saw = lambda f: 2 * ((f * t + .012 * np.sin(tau * 3 * t)) % 1) - 1
buzz = level(soften(saw(75) + saw(150.25) * .4, 900))
swell = 1 + .14 * np.clip(noise(2.5, .5), -2, 2)
static = level(level(noise(3400, .85)) + level(noise(900, .7)) * .45) * swell
spit = np.zeros(n)
for at in rng.integers(0, n, 30 * LONG):                                 # each fades in as well as out, so none of them click
    m = int(RATE * rng.uniform(.006, .020))
    spit[(at + np.arange(m)) % n] += rng.normal(size=m) * np.hanning(m) * rng.uniform(.3, 1)
mix = static + level(soften(spit, 9000)) * .24 + buzz * .045             # the buzz is 27 dB under the static
write("nano_beam", np.tanh(mix * .42), .7)

g = np.arange(int(RATE * .28)) / RATE                                    # a beam taking hold: a short zap
zap = np.sign(np.sin(tau * np.cumsum(90 + 420 * np.exp(-g / .05)) / RATE)) * .5 + rng.normal(size=len(g)) * .5 * np.exp(-g / .06)
zap = np.convolve(zap, np.ones(7) / 7, "same")
write("nano_start", zap * np.minimum(g / .004, 1) * np.exp(-g / .07), .7)

def tick(x, at, hz, dies, loud):
    """A tiny dry knock of thin metal: noise about one pitch, gone before it can ring."""
    a, m = int(at * RATE), int(RATE * dies * 7)
    m = min(m, len(x) - a)
    if m > 8:
        k = np.arange(m) / RATE
        x[a:a + m] += noise(hz, .28, m) * np.exp(-k / dies) * np.minimum(k / .0003, 1) * loud


def crumple(x, start, long, knocks, low, high, loud):
    """Sheet metal buckling: a crowd of uneven little knocks, thick at first and thinning out."""
    for _ in range(knocks):
        when = rng.random() ** 1.7
        tick(x, start + when * long, np.exp(rng.uniform(np.log(low), np.log(high))), rng.uniform(.0015, .007), loud * rng.uniform(.15, 1) ** 1.6 * (1 - .6 * when))


def plink(g, start, pitch, dies):
    """Glass and a synth blip: a pure, high note that slides up as it starts, with two fainter ones over it."""
    k = np.maximum(g - start, 0)
    slide = tau * np.cumsum((g > start) * pitch * (1 - .45 * np.exp(-k / .014))) / RATE
    return (g > start) * np.minimum(k / .001, 1) * sum(a * np.sin(slide * h) * np.exp(-k / (dies / h ** .7)) for h, a in ((1, 1), (2.76, .35), (4.1, .15)))


def finish(name, g, x, loud):
    hz = np.fft.rfftfreq(len(x), 1 / RATE)
    x = np.fft.irfft(np.fft.rfft(x) / (1 + (170 / np.maximum(hz, 1)) ** 4), len(x))     # no boom
    write(name, np.tanh(x / np.max(np.abs(x)) * 2.2) * np.minimum((g[-1] - g) / .03, 1), loud)


# A block snapped back on: a pop, its metal crumpling into shape, a tiny ratchet, and a glassy plink as it locks.
for i, note in enumerate((2350, 2640, 2100)):
    g = np.arange(int(RATE * .40)) / RATE
    x = np.sin(tau * np.cumsum(210 + 700 * np.exp(-g / .006)) / RATE) * np.exp(-g / .014) * 1.1
    tick(x, 0, 2600, .006, .9)
    crumple(x, .004, .17, 70, 700, 6500, .62)
    for tooth in range(4):
        tick(x, .105 + tooth * .019, 3400 + 350 * tooth, .0022, .50)
    tick(x, .185, 1900, .006, .95)
    x += plink(g, .187, note, .045) * .30
    finish("nano_grow_%d" % (i + 1), g, x, .85)

# A damaged block made good: less of the same, and quicker.
for i, note in enumerate((2950, 3300, 2640)):
    g = np.arange(int(RATE * .24)) / RATE
    x = np.zeros(len(g))
    crumple(x, 0, .09, 30, 1000, 7000, .6)
    for tooth in range(3):
        tick(x, .045 + tooth * .017, 3600 + 400 * tooth, .002, .55)
    tick(x, .100, 2300, .005, .9)
    x += plink(g, .101, note, .030) * .24
    finish("nano_mend_%d" % (i + 1), g, x, .8)
