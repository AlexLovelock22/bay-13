"""Makes the match's own sounds from scratch -> audio/match_*.wav and level_up.wav: destroying someone, being hurt badly, spotting someone, the count at the start of
a round, how it ended, and going up a level.

    python tools/make_match_sounds.py      (needs numpy)
"""
import sys

import numpy as np
from make_build_sounds import band, clunk, later, rng, sweep, time, write


def bell(t, hz, long):
    """A struck steel bar."""
    return sum(a * np.sin(2 * np.pi * hz * m * t) * np.exp(-t / (long / m ** .6)) for m, a in ((1, .6), (2.76, .25), (5.4, .10))) * np.minimum(t / .002, 1)


def horn(t, hz, start, long):
    """The bay's loudhailer, holding one note."""
    s = np.maximum(t - start, 0)
    tone = sum(np.sin(2 * np.pi * hz * k * s * d) / k for k in (1, 2, 3, 4, 5) for d in (1, 1.004))
    return tone * .3 * np.minimum(s / .02, 1) * np.exp(-np.maximum(s - long, 0) / .09) * (t >= start)


def boom(t, big):
    """Something enormous landing: a thump that drops away, and the crack on top of it."""
    return big * (np.sin(2 * np.pi * (46 * t + 70 * .05 * (1 - np.exp(-t / .05)))) * np.exp(-t / .28) * 1.5 + band(rng.standard_normal(len(t)), 300, 5000) * np.exp(-t / .07) * .8)


def level_up(t):
    """In step with build/level_up.gd: a rush upwards, LEVEL UP landing at .42 s, the number at .95, then a chord that climbs."""
    rush = np.clip(t / .42, 0, 1) ** 3 * (t < .42)
    rise = band(rng.standard_normal(len(t)), 800, 7000) * rush * .7 + np.sin(2 * np.pi * (160 * t + 900 * t ** 2)) * rush * .35
    again = np.clip((t - .55) / .40, 0, 1) ** 3 * (t < .95)
    rise += band(rng.standard_normal(len(t)), 1200, 9000) * again * .6
    chord = sum(horn(t, hz, at, long) for hz, at, long in ((196, .42, .30), (293.7, .42, .30), (261.6, .95, 1.1), (392, .95, 1.1), (523.3, 1.05, 1.0), (659.3, 1.15, .9)))
    bells = sum(later(bell(t, hz, .5), at) for hz, at in ((1046.5, .97), (1318.5, 1.05), (1568, 1.13), (2093, 1.21)))
    return rise + later(boom(t, .7), .42) + later(boom(t, 1.2), .95) + chord * .75 + bells * .5


if __name__ == "__main__":
    if "--level" in sys.argv: # only that one
        write("level_up", level_up(time(3.2)), .75)
        sys.exit()
    t = time(.7)
    write("match_kill", clunk(t, 1.1) * .8 + later(bell(t, 880, .16), .02) * .7 + later(bell(t, 1318, .22), .10) * .8, .55)
    t = time(.16)
    write("match_count", bell(t, 660, .05), .40)
    t = time(.9)
    write("match_go", bell(t, 1320, .2) * .6 + horn(t, 220, 0, .32) * .7, .55)
    t = time(.5)
    write("match_low", sum(later(bell(t, 392, .06), d) for d in (0, .13)), .45)
    t = time(2.4)
    write("match_won", sum(horn(t, hz, at, long) for hz, at, long in ((196, 0, .16), (246.9, .2, .16), (293.7, .4, .9), (392, .4, .9))) + later(clunk(t, .7), .4), .60)
    write("match_lost", sum(horn(t, hz, at, long) for hz, at, long in ((220, 0, .26), (185, .34, .26), (146.8, .68, .8), (110, .68, .8))) + later(clunk(t, .6), .68), .55)
    t = time(.32)
    write("match_spot", sum(later(bell(t, hz, .05), d) for hz, d in ((988, 0), (1480, .07))), .45)
    write("level_up", level_up(time(3.2)), .75)
