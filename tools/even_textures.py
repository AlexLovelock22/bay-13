"""Evens out the large blotches in the river map's ground pictures, which line up into stripes when they repeat.
Takes the folder with the ambientCG 2K files (Ground037, Gravel043, Ground110) and writes maps/textures/*_look.webp and
*_bumps.webp. The height, in a look's alpha, is left as it was.
    python tools/even_textures.py folder"""
import os, sys
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'maps', 'textures')
SPREAD = 65.0 # pixels: anything bigger than about this is evened out

def blurred(a):
    """Round the edges too, since it repeats."""
    y = np.fft.fftfreq(a.shape[0])[:, None]
    x = np.fft.rfftfreq(a.shape[1])[None]
    keep = np.exp(-2.0 * (np.pi * SPREAD) ** 2 * (x * x + y * y))
    return np.stack([np.fft.irfft2(np.fft.rfft2(a[..., c]) * keep, a.shape[:2]) for c in range(a.shape[2])], 2)

for name, source in {'grass': 'Ground037', 'gravel': 'Gravel043', 'rubble': 'Ground110'}.items():
    start = os.path.join(sys.argv[1], source, source + '_2K-JPG_')
    look = os.path.join(OUT, name + '_look.webp')
    height = Image.open(look).getchannel('A')
    a = (np.asarray(Image.open(start + 'Color.jpg').convert('RGB')) / 255.0) ** 2.2
    a = a * a.mean((0, 1)) / np.maximum(blurred(a), 0.01)
    image = Image.fromarray((np.clip(a, 0, 1) ** (1 / 2.2) * 255 + 0.5).astype('u1'))
    image.putalpha(height)
    image.save(look, quality=94, method=4)
    b = np.asarray(Image.open(start + 'NormalGL.jpg').convert('RGB')).astype(float)
    b[..., :2] += 127.5 - blurred(b[..., :2])
    Image.fromarray(np.clip(b + 0.5, 0, 255).astype('u1')).save(os.path.join(OUT, name + '_bumps.webp'), quality=94, method=4)
    print(name, 'done')
