"""Makes the menus' sounds from scratch -> audio/menu_*.wav. They're meant to be the same machinery as the menus look like.

    python tools/make_menu_sounds.py      (needs numpy)
"""
import numpy as np
from make_build_sounds import band, clunk, later, rng, sweep, time, write


def noise(t, low, high):
    return band(rng.normal(size=len(t)), low, high)


def latch(t, pitch, long=1.0):
    """A small steel catch."""
    ring = sum(a * np.sin(2 * np.pi * hz * pitch * t + p) * np.exp(-t / (d * long)) for hz, a, d, p in ((1240, .5, .016, 0), (2130, .3, .011, 1), (3370, .16, .007, 2)))
    return noise(t, 1100, 5200) * np.exp(-t / .0035) * .8 + ring + sweep(t, 310 * pitch, 150 * pitch, .01) * np.exp(-t / .018) * .7


def motor(t, start, end, long):
    """A servo running for this long, from one pitch to another."""
    along = np.clip(t / long, 0, 1)
    turn = 2 * np.pi * np.cumsum(start + (end - start) * along) / 44100
    whine = np.sin(turn) + .5 * np.sin(2.01 * turn) + .25 * np.sin(5.03 * turn)
    loud = np.minimum(t / .015, 1) * np.clip((long - t) / .03, 0, 1)
    return (whine * .22 + noise(t, 300, 2400) * .30) * loud


if __name__ == "__main__":
    for i, pitch in enumerate((1.0, 1.06, .95)):
        t = time(.05)
        write("menu_point_%d" % (i + 1), noise(t, 1800, 6500) * np.exp(-t / .0022) * .7 + np.sin(2 * np.pi * 1720 * pitch * t) * np.exp(-t / .007) * .5, .16)
    for i, pitch in enumerate((1.0, 1.05, .96)):
        t = time(.14)
        write("menu_press_%d" % (i + 1), latch(t, pitch) + later(latch(t, pitch * 1.32), .032) * .55, .42)
    t = time(.60)                                                        # the door runs open, then lands
    write("menu_open", motor(t, 95, 175, .19) * .9 + noise(t, 1500, 6500) * np.exp(-((t - .04) / .05) ** 2) * .16 + later(clunk(t, .72), .20) + later(clunk(t, 1.3), .235) * .3, .60)
    t = time(.36)
    write("menu_close", motor(t, 170, 90, .10) * .7 + later(clunk(t, .88), .10), .48)
    t = time(.05)
    write("menu_slide", noise(t, 1500, 5000) * np.exp(-t / .0025) + .6 * np.sin(2 * np.pi * 960 * t) * np.exp(-t / .008), .20)
    t = time(.24)                                                        # a key pushed home on the controls page
    write("menu_set", latch(t, .8) + later(clunk(t, 1.5), .03) * .6 + later(np.sin(2 * np.pi * 1318 * t) * np.exp(-t / .05), .05) * .30, .42)
    t = time(.24)
    buzz = np.sign(np.sin(2 * np.pi * 112 * t)) * (np.minimum(t / .003, 1) * np.exp(-t / .045) + (t > .085) * np.exp(-np.maximum(t - .085, 0) / .05))
    write("menu_no", band(buzz, 60, 950), .30)
