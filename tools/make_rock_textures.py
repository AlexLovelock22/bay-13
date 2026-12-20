"""The stone surface for the test area's rocks, from scratch and seamless -> rocks/rock_color.png, rocks/rock_normal.png
Run from the project folder: python tools/make_rock_textures.py"""
import numpy as np
from PIL import Image

N = 1024
rng = np.random.default_rng(26)
fx, fy = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N)


def noise(low, high, fall, stretch=1.0):
    """Repeating noise with features between N/high and N/low pixels."""
    f = np.hypot(fx, fy * stretch)
    weight = np.where((f >= low) & (f <= high), np.maximum(f, 1.0) ** -fall, 0.0)
    out = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * weight).real
    return out / out.std()


def crack(n, width):
    return np.exp(-(n / width) ** 2)


body = noise(1, 400, 1.35)
layers = noise(2, 90, 1.2, .35)
grain = noise(60, 500, .4)
cracks = np.maximum(crack(noise(2, 40, 1.5), .035), .6 * crack(noise(5, 90, 1.4), .05))
pits = np.clip(noise(30, 140, .6) - 1.5, 0, 1)
height = body * .50 + np.abs(layers) * .45 + grain * .07 - cracks * .9 - pits * .5

dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 5.0
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 5.0
normal = np.dstack([-dx, dy, np.ones_like(dx)])
normal /= np.linalg.norm(normal, axis=2, keepdims=True)
Image.fromarray(((normal * .5 + .5) * 255).round().astype(np.uint8)).save("rocks/rock_normal.png")

t = np.clip(.52 + body * .13 + layers * .06 + grain * .05, 0, 1)[..., None]
color = np.array([92, 85, 79]) * (1 - t) + np.array([176, 167, 154]) * t
warm = np.clip(noise(1, 14, 1.2) * .5, 0, 1)[..., None] * .35
color = color * (1 - warm) + color * np.array([1.08, .97, .84]) * warm
color *= (1 - .55 * cracks - .35 * pits)[..., None]
Image.fromarray(np.clip(color, 0, 255).astype(np.uint8)).save("rocks/rock_color.png")
