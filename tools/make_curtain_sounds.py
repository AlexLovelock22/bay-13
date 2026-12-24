"""Makes the loading screen's sounds -> audio/curtain_come.wav (wide, soft sheets gliding in from left to right and slowing) and
curtain_go.wav (them gathering speed and going).

    python tools/make_curtain_sounds.py      (needs numpy)
"""
import wave
from pathlib import Path
import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "audio"
rng = np.random.default_rng(13)
tau = 2 * np.pi


def write(name, x, loud):
    """Left and right."""
    n = len(x)
    x = x * (np.minimum(np.arange(n) / 400, 1) * np.minimum((n - np.arange(n)) / 6000, 1))[:, None]
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x / np.max(np.abs(x)) * loud * 32767).astype("<i2").tobytes())
    print("MADE", name)


def air(long, pitch, width):
    """Moving air whose pitch follows a curve: slices of noise, each about its own pitch, laid over each other."""
    n, size = int(RATE * long), 2048
    x = np.zeros(n + size)
    hz = np.fft.rfftfreq(size, 1 / RATE)
    window = np.hanning(size)
    for at in range(0, n, size // 4):
        p = np.interp(at / RATE, *pitch)
        shape = np.exp(-(np.log(np.maximum(hz, 1) / p) / width) ** 2)
        one = np.fft.irfft(np.fft.rfft(rng.normal(size=size)) * shape, size)
        x[at:at + size] += one / (one.std() + 1e-9) * window
    return x[:n]


def across(x, along):
    return np.stack([x * np.cos((.12 + .76 * along) * np.pi / 2), x * np.sin((.12 + .76 * along) * np.pi / 2)], 1)


def sheets(long, starts, each, high, low, louder):
    """A few of them, one after another."""
    t = np.arange(int(RATE * long)) / RATE
    x = np.zeros((len(t), 2))
    for i, start in enumerate(starts):
        k = np.clip((t - start) / each, 0, 1)
        shape = np.sin(np.pi * k ** (.55 if louder == "first" else 1.7)) ** 2
        body = air(long, ([start, start + each], [high * (1 - .10 * i), low * (1 - .10 * i)]), .55)
        x += across(body * shape, k) * (1 - .13 * i)
    return x


def swell(long, notes, top, fall):
    """A low chord under it, hardly there."""
    t = np.arange(int(RATE * long)) / RATE
    shape = np.minimum(t / top, 1) ** 2 * np.exp(-np.maximum(t - top, 0) / fall)
    left = sum(np.sin(tau * f * t + i) for i, f in enumerate(notes)) * shape
    right = sum(np.sin(tau * f * 1.003 * t + i * 1.7) for i, f in enumerate(notes)) * shape
    return np.stack([left, right], 1) / len(notes)


write("curtain_come", sheets(2.2, (.0, .13, .30), 1.15, 1500, 330, "first") * .22 + swell(2.2, (73.4, 110, 146.8, 220), .35, .55) * .55, .50)
write("curtain_go", sheets(1.6, (.0, .12, .22), 1.05, 380, 1900, "last") * .22 + swell(1.6, (73.4, 110, 164.8, 246.9), .55, .28) * .45, .46)
