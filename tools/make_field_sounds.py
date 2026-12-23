"""Makes the forcefield's sounds from scratch -> audio/field_*.wav: a zap where a shot stops, and a slam for anything bigger.

    python tools/make_field_sounds.py      (needs numpy)
"""
import numpy as np
from make_build_sounds import band, rng, sweep, time, write


def crackle(t, often, quick):
    """Sparks jumping: clicks at random, each dying away at once."""
    hits = (rng.random(len(t)) < often / 44100) * rng.normal(size=len(t))
    return band(np.convolve(hits, np.exp(-np.arange(900) / 44100 / quick))[:len(t)] * rng.normal(size=len(t)), 900, 9000)


def buzz(t, hz):
    return np.tanh(3 * np.sin(2 * np.pi * hz * t + 2.2 * np.sin(2 * np.pi * hz * .5 * t)))


if __name__ == "__main__":
    for i in range(3):
        t = time(.30)
        x = .7 * sweep(t, 3400 + 500 * i, 420 + 60 * i, .03) * np.exp(-t / .05) + .30 * buzz(t, 118 + 9 * i) * np.exp(-t / .08)
        write("field_hit_%d" % (i + 1), x + 1.3 * crackle(t, 260, .003) * np.exp(-t / .11), .5)
    t = time(1.3)
    x = 1.0 * sweep(t, 260, 48, .07) * np.exp(-t / .30) + .5 * sweep(t, 2600, 180, .06) * np.exp(-t / .10)
    x += .40 * buzz(t, 100) * (.6 + .4 * np.sin(2 * np.pi * 13 * t)) * np.exp(-t / .38) + 1.4 * crackle(t, 170, .004) * np.exp(-t / .45)
    write("field_slam", np.tanh(1.4 * x), .6)
