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
