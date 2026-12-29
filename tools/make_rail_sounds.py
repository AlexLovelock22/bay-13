"""Makes the rail gun's sounds -> audio/rail_*.wav. Stand-ins, built from scratch and from the plasma cannon's.

    python tools/make_rail_sounds.py      (needs numpy)
"""
import os, wave
import numpy as np

AUDIO = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")
RATE = 44100
rng = np.random.default_rng(26)


def read(name):
    with wave.open(os.path.join(AUDIO, name + ".wav")) as w:
        return np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768


def write(name, x, peak=.9):
    x = x * peak / np.abs(x).max()
    with wave.open(os.path.join(AUDIO, name + ".wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(RATE)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print(name, "%.2f s" % (len(x) / RATE))


def slowed(x, speed, n):
    at = np.arange(n) * speed
    return np.interp(at, np.arange(len(x)), x, right=0)


def sweep(t, high, low, quick):
    return np.sin(2 * np.pi * np.cumsum(low + (high - low) * np.exp(-t / quick)) / RATE)


def low_pass(x, hz):
    f = np.fft.rfft(x)
    f /= np.sqrt(1 + (np.fft.rfftfreq(len(x), 1 / RATE) / hz) ** 4)
    return np.fft.irfft(f, len(x))


def clunk(t, at, pitch):
    u = np.maximum(t - at, 0)
    on = t >= at
    return on * (np.sin(2 * np.pi * pitch * u) * np.exp(-u / .035) + .5 * np.sin(2 * np.pi * pitch * 2.76 * u) * np.exp(-u / .02) + .6 * rng.normal(size=len(t)) * np.exp(-u / .006))


n = int(1.9 * RATE)
t = np.arange(n) / RATE
for i in range(3):                                                       # a crack, a falling zap, a thump and a long rumble
    noise = rng.normal(size=n)
    x = .8 * noise * np.exp(-t / .006) + .6 * sweep(t, 4200 + 300 * i, 90, .035) * np.exp(-t / .12)
    x += 1.0 * sweep(t, 190, 42, .05) * np.exp(-t / .28) + 1.6 * low_pass(noise, 900) * np.exp(-t / .30)
    x += .7 * slowed(read("plasma_fire_%d" % (i + 1)), .72, n)
    write("rail_fire_%d" % (i + 1), np.tanh(1.6 * x) * np.minimum(1, (t[-1] - t) / .2))

n = 15 * RATE
t = np.arange(n) / RATE
hum = sum(np.sin(2 * np.pi * np.cumsum((55 + 85 * (t / 15) ** 1.5) * k) / RATE) / k for k in (1, 2, 3, 5))
x = .16 * hum * np.minimum(1, t / 1.0) * np.minimum(1, (15 - t) / .15) * (.6 + .4 * t / 15)
for at, pitch in ((.02, 240), (.28, 330), (14.55, 290), (14.8, 420)):    # opened, emptied ... loaded, shut
    x += .9 * clunk(t, at, pitch)
write("rail_reload", x, .7)

t = np.arange(int(.18 * RATE)) / RATE
write("rail_empty", clunk(t, .0, 900) + .7 * clunk(t, .06, 620), .5)


# Charging: a rotor that winds up from a growl to a whine for as long as it takes, with air rushing past it and a shimmer coming in on top.
def tone(pitch, partials):
    turn = 2 * np.pi * np.cumsum(pitch) / RATE
    return sum(a * np.sin(k * turn) for k, a in partials)


LONG = 10.8                                                              # seconds: CHARGE_SOUND in build/weapons.gd
AFTER = 2.0                                                              # and it's kept turning under the shots as they go in, but quieter, then runs down
n = int((LONG + AFTER) * RATE)
t = np.arange(n) / RATE
up = np.minimum(t / LONG, 1)
past = np.maximum(t - LONG, 0)
pitch = 48 * 11 ** (up ** 1.25) * (1 - .5 * (np.maximum(past - 1.2, 0) / .8) ** 1.5)
beat = np.cumsum(3 * 13 ** up) / RATE                                    # how often a blade comes past
blade = (.5 + .5 * np.cos(2 * np.pi * beat)) ** 2
x = tone(pitch, [(k, 1 / k ** 1.15) for k in range(1, 9)]) * (.45 + .55 * blade)
x += .6 * tone(pitch * 1.007, [(k, 1 / k ** 1.3) for k in range(1, 6)])
x += .30 * up ** 1.5 * tone(pitch * 4.02, [(1, 1), (2.01, .5), (3.03, .2)]) * (.7 + .3 * np.sin(2 * np.pi * 7 * t))
noise = rng.normal(size=n)
air = low_pass(noise, 3200) - low_pass(noise, 700)
x += air * (.25 + .9 * up ** 2) * (.4 + .6 * blade)
x = np.tanh(.7 * x) * (.30 + .70 * up ** 1.4) * np.minimum(1, t / .5) * (1 - .6 * np.minimum(past / .15, 1)) * np.clip((AFTER - past) / .8, 0, 1) ** 1.3
for at, hz in ((.02, 240), (.26, 330)):                                  # opened, emptied
    x += .8 * clunk(t, at, hz)
write("rail_charge", x, .42)


# Each shot going in is a lock slamming to: a zip straight into a rough, torn grind of metal and current, and it runs
# right down even once the next has started: cut short, they sound silly. The whirr goes on underneath, but well below them.
LOUD, PITCH = 1.0, 1.0                                                   # lower PITCH is deeper
# How loud each half octave is from 62 Hz up, in dB, every 30 ms. This is what makes it a lock and not a buzz, a hiss or a thud.
SHAPE = ((-56, -52, -52, -51, -52, -42, -44, -48, -48, -40, -44, -54, -56, -51, -61),
         (-32, -32, -37, -33, -29, -33, -32, -29, -29, -30, -30, -36, -33, -35, -44),
         (-38, -36, -36, -36, -32, -32, -29, -30, -31, -26, -28, -33, -35, -41, -47),
         (-46, -40, -35, -35, -32, -34, -42, -40, -38, -36, -38, -38, -44, -51, -55),
         (-44, -35, -35, -34, -30, -37, -35, -33, -33, -35, -35, -35, -38, -44, -52),
         (-38, -35, -34, -32, -35, -34, -31, -30, -30, -30, -31, -30, -32, -37, -44),
         (-37, -30, -36, -29, -29, -33, -34, -28, -27, -29, -25, -29, -31, -37, -48),
         (-36, -35, -33, -32, -31, -31, -35, -30, -31, -22, -28, -30, -31, -31, -38),
         (-28, -27, -27, -28, -29, -31, -32, -29, -29, -28, -30, -33, -33, -36, -42),
         (-34, -29, -32, -32, -29, -29, -32, -34, -33, -31, -34, -37, -39, -44, -46),
         (-26, -27, -24, -27, -31, -26, -29, -34, -36, -32, -37, -39, -45, -50, -57),
         (-28, -27, -26, -25, -26, -27, -28, -29, -30, -33, -34, -38, -42, -46, -55),
         (-27, -26, -28, -29, -29, -29, -29, -29, -29, -31, -30, -32, -34, -36, -42),
         (-29, -30, -33, -32, -31, -31, -35, -37, -38, -38, -40, -42, -45, -46, -53),
         (-32, -35, -33, -32, -31, -32, -39, -39, -37, -37, -39, -40, -43, -46, -52),
         (-32, -33, -34, -35, -33, -33, -35, -35, -34, -34, -35, -37, -38, -41, -48))


def level(x):
    return x / x.std()


def halves(x, pitch):                                                    # split into half octaves
    f = np.fft.rfft(x)
    at = np.log2(np.maximum(np.fft.rfftfreq(len(x), 1 / RATE), 1) / (62.5 * pitch)) * 2
    return [np.fft.irfft(f * np.clip(1 - np.abs(at - k), 0, 1), len(x)) for k in range(len(SHAPE))]


def lock(n, pitch):
    t = np.arange(n) / RATE
    waver = level(low_pass(rng.normal(size=n), 25))
    turn = 2 * np.pi * np.cumsum(97 * pitch * (1 + .03 * waver)) / RATE   # a hum driven till it tears
    high = 2 * np.pi * np.cumsum(985 * pitch * np.ones(n)) / RATE
    torn = np.tanh(3 * np.sin(turn + 2.2 * np.sin(1.63 * turn))) * np.sin(.5 * high + 3 * np.sin(2.3 * turn))
    metal = sum(np.sin(k * high + .5 * k * np.sin(1.31 * turn)) / k ** .5 for k in (1, 2, 3))
    raw = level(torn) + .9 * level(metal) * np.clip((.17 - t) / .05, .08, 1) + .8 * rng.normal(size=n) + .8 * np.sin(turn)
    x = np.zeros(n)
    for part, louds in zip(halves(raw, pitch), SHAPE):
        now = np.sqrt(np.maximum(low_pass(part * part, 25), 1e-9))       # evened out, then as loud as it should be
        want = 10 ** (np.interp(t, .015 + .03 * np.arange(len(louds)), louds) / 20)
        x += part / (now + .1 * part.std()) * want
    return x


ZIP, NEXT = .03, .2                                                      # seconds. NEXT is RAIL_LOAD in build/weapons.gd
for i in range(6):
    last = i == 5
    t = np.arange(int(.55 * RATE)) / RATE
    pitch = PITCH * (1 + .01 * i)
    up = np.clip(t / ZIP, 0, 1)
    x = .06 * np.sin(2 * np.pi * np.cumsum(140 * 28 ** up) / RATE) * np.sin(np.pi * up)
    x[int(.018 * RATE):] += lock(len(t) - int(.018 * RATE), pitch) * np.minimum(1, t[:len(t) - int(.018 * RATE)] / .008)
    x = .5 * np.tanh(LOUD * x / .5) * np.minimum(1, (t[-1] - t) / .08)
    if not last:
        x *= 1 - .45 * np.clip((t - NEXT) / .06, 0, 1)                   # stepping back for the next, or they pile up
    write("rail_load_%d" % (i + 1), x, np.abs(x).max())                  # as loud as it is: they have to sit right with the whirr
