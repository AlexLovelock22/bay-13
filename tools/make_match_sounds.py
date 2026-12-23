"""Makes the match's own sounds from scratch -> audio/match_*.wav: destroying someone, being hurt badly, spotting someone, the count at the start of
a round and how it ended.

    python tools/make_match_sounds.py      (needs numpy)
"""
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


if __name__ == "__main__":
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
