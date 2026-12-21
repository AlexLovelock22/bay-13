"""Makes maps/textures/waves.png, which way the river's surface leans (maps/river_water.gdshader): red and green, short
ripples, across and along; blue and alpha, longer waves. 0.5 is level. It repeats without a seam.
    python tools/make_waves.py"""
import os
import numpy as np
from PIL import Image

SIZE = 1024
rng = np.random.default_rng(31)
y = np.fft.fftfreq(SIZE)[:, None] * SIZE
x = np.fft.fftfreq(SIZE)[None] * SIZE
far = np.hypot(x, y) + 1e-6 # how many waves across

def slopes(low, high):
    shape = np.where(far > low, far ** -2.3, 0) * np.exp(-(far / high) ** 2)
    waves = np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * shape
    both = [np.fft.ifft2(waves * 1j * way).real for way in (x, y)]
    scale = 0.17 / np.std(both)
    return [np.clip(slope * scale + 0.5, 0, 1) for slope in both]

out = np.stack(slopes(9, 110) + slopes(4, 28), 2)
path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'maps', 'textures', 'waves.png')
Image.fromarray((out * 255 + 0.5).astype('u1')).save(path)
print(path)
