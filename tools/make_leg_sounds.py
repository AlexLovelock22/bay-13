"""Makes the walker leg's footsteps and jump from scratch -> audio/leg_*.wav.

    python tools/make_leg_sounds.py      (needs numpy)
"""
import numpy as np
from make_build_sounds import band, later, rng, sweep, time, write

for i, pitch in enumerate((1.0, .92, 1.07, .97)):
    t = time(.55)
    thud = sweep(t, 125 * pitch, 43 * pitch, .035) * np.exp(-t / .10)                       # its weight
    grit = band(rng.normal(size=len(t)), 180, 1400) * np.exp(-t / .030)
    toes = sum(later(band(rng.normal(size=len(t)), 900, 3800) * np.exp(-t / .006), d) * a for d, a in ((.0, .7), (.014 * pitch, .5), (.031, .35)))
    ring = sum(a * np.sin(2 * np.pi * hz * pitch * t + p) * np.exp(-t / d) for hz, a, d, p in ((318, .22, .080, 0), (577, .12, .055, 1), (941, .06, .035, 2)))
    hiss = later(band(rng.normal(size=len(t)), 2400, 6500) * np.sin(np.pi * np.minimum(t / .22, 1)) ** 2, .09)   # the strut taking the load
    write("leg_step_%d" % (i + 1), thud * 1.2 + grit * .9 + toes * .5 + ring + hiss * .07, .80)
t = time(.60)                                                                             # all the struts letting go at once
gas = band(rng.normal(size=len(t)), 700, 5200) * np.minimum(t / .010, 1) * np.exp(-t / .13)
kick = sweep(t, 70, 150, .060) * np.minimum(t / .006, 1) * np.exp(-t / .12)
clack = later(band(rng.normal(size=len(t)), 500, 3000) * np.exp(-t / .010), .10)
write("leg_jump", gas * .55 + kick * 1.1 + clack * .6, .75)
