"""Makes the sounds of shots going into the river from scratch -> audio/water_*.wav.

    python tools/make_water_sounds.py      (needs numpy)
"""
import numpy as np
from make_build_sounds import band, later, rng, sweep, time, write


def bubbles(t, many, low, high, over):
    """Blips that rise in pitch as they close up."""
    x = np.zeros(len(t))
    for _ in range(many):
        hz = rng.uniform(low, high)
        x += later(sweep(t, hz, hz * 1.9, .05) * np.exp(-t / .022) * np.minimum(t / .003, 1), rng.uniform(.01, over)) * rng.uniform(.3, 1)
    return x


def wash(t, low, high, rise, quick):
    return band(rng.normal(size=len(t)), low, high) * np.minimum(t / rise, 1) * np.exp(-t / quick)


if __name__ == "__main__":
    for i in range(3):
        t = time(.45)
        write("water_hit_%d" % (i + 1), 1.0 * wash(t, 700, 6500, .004, .07) + .5 * wash(t, 250, 1800, .015, .11) + .55 * bubbles(t, 5, 420, 1100, .16), .45)
    t = time(2.0)
    x = 1.1 * sweep(t, 120, 38, .08) * np.exp(-t / .22) + 1.3 * wash(t, 150, 3200, .02, .28) + .8 * wash(t, 900, 7500, .12, .45)
    x += .6 * later(wash(t, 1400, 8000, .25, .35), .45) + .5 * bubbles(t, 26, 160, 700, 1.1)     # and the drops coming back down
    write("water_blast", np.tanh(1.2 * x), .6)
