"""Makes maps/textures/ground_noise.png, the noise the river map's ground is worked out from (maps/canyon.gdshader):
red, clouds of every size; green, smooth blobs, all much alike; blue, thin cracks; alpha, fine speckle.
Each runs evenly from 0 to 1, and it repeats without a seam.
    python tools/make_ground_noise.py"""
import os
import numpy as np
from PIL import Image

SIZE = 1024
rng = np.random.default_rng(13)
y = np.fft.fftfreq(SIZE)[:, None] * SIZE
x = np.fft.fftfreq(SIZE)[None] * SIZE
far = np.hypot(x, y) + 1e-6 # how many waves across

def noise(shape):
    a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * shape).real
    return a / a.std()

def even(a):
    ranks = np.empty(a.size)
    ranks[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size)
    return ranks.reshape(a.shape)

clouds = noise(np.where(far > 2.5, far ** -1.7, 0))
blobs = noise(np.exp(-((far - 11) / 3.5) ** 2))
bends = [np.rint(noise(np.where(far > 3, far ** -1.9, 0)) * 14).astype(int) for _ in range(2)]
rows, columns = np.mgrid[:SIZE, :SIZE]
cracks = np.full((SIZE, SIZE), 9.0)
for waves in (7, 15, 31):
    line = np.abs(noise(np.exp(-((far - waves) / (waves * 0.3)) ** 2)))
    cracks = np.minimum(cracks, line * (waves / 7) ** 0.5)
cracks = np.clip(cracks[(rows + bends[0]) % SIZE, (columns + bends[1]) % SIZE] / 0.35, 0, 1)
speckle = noise(np.where(far > 12, far ** -1.05, 0))
out = np.stack([even(clouds), even(blobs), cracks, even(speckle)], 2)
path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'maps', 'textures', 'ground_noise.png')
Image.fromarray((out * 255 + 0.5).astype('u1')).save(path)
print(path)
