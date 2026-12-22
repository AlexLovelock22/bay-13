"""Makes the pattern the wreck's rust, chips and grime go by -> maps/wreck/wear.png. It repeats without a seam.

    blender -b --python tools/make_wear.py

Red: soft patches of every size, evenly spread from 0 to 1, so "over 0.8" is a fifth of the surface. Green: the same, but much finer
and more ragged. Blue: pits and specks. Alpha: scratches, mostly along x.
"""
import bpy, os
import numpy as np
N = 2048
rng = np.random.default_rng(13)
fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")


def even(v):
    """Spreads the values evenly from 0 to 1."""
    out = np.empty(v.size, dtype=np.float32)
    out[np.argsort(v, axis=None)] = np.linspace(0, 1, v.size, dtype=np.float32)
    return out.reshape(v.shape)


def cloud(steep, low, high=N, sx=1.0, sy=1.0):
    f = np.sqrt((fx * sx) ** 2 + (fy * sy) ** 2)
    size = np.where((f >= low) & (f <= high), np.maximum(f, 1e-6) ** -steep, 0)
    return np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * size).real


patches = even(cloud(1.75, 1.5))
ridged = cloud(1.35, 9)
ragged = even(ridged / ridged.std() - np.abs(cloud(1.5, 14)) * 0 - .6 * np.abs(cloud(1.2, 20) / cloud(1.2, 20).std()))
pits = even(cloud(.55, 60, 700))
lines = sum(even(cloud(.6, 12, 900, .05 * k, 1.0)) ** 14 for k in (1, 1.7))
scratches = np.clip(lines * (even(cloud(1.7, 3)) > .55), 0, 1)
px = np.stack([patches, ragged, pits, scratches], -1).astype(np.float32)
img = bpy.data.images.new("wear", N, N, alpha=True, is_data=True)
img.alpha_mode = "CHANNEL_PACKED"
img.pixels.foreach_set(px.ravel())
img.filepath_raw, img.file_format = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "maps", "wreck", "wear.png"), "PNG"
img.save()
print("MADE wear.png", [round(float(px[..., i].mean()), 2) for i in range(4)])
