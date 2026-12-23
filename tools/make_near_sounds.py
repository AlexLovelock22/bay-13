"""Makes the sounds of shots going past you from scratch -> audio/near_*.wav: a snap and a zip for an SMG's, a crack for a rail's.

    python tools/make_near_sounds.py      (needs numpy)
"""
import numpy as np
from make_build_sounds import band, later, rng, sweep, time, write

if __name__ == "__main__":
    for i in range(4):
        t = time(.32)
        air = band(rng.normal(size=len(t)), 1100, 7000 - 700 * i)
        x = 1.2 * air * np.exp(-t / .006) + .5 * air * np.minimum(t / .02, 1) * np.exp(-t / .07)
        x += .55 * sweep(t, 3100 - 260 * i, 620 + 50 * i, .055) * np.minimum(t / .004, 1) * np.exp(-t / .055)
        write("near_zip_%d" % (i + 1), x, .5)
    for i in range(2):
        t = time(1.1)
        air = rng.normal(size=len(t))
        x = 1.6 * band(air, 500, 9000) * np.exp(-t / .010) + 1.0 * sweep(t, 420, 60 + 8 * i, .035) * np.exp(-t / .12)
        x += .7 * band(air, 300, 3000) * np.minimum(t / .05, 1) * np.exp(-t / .22) + .3 * later(band(air, 200, 1500) * np.exp(-t / .2), .16)
        write("near_crack_%d" % (i + 1), np.tanh(1.3 * x), .6)
