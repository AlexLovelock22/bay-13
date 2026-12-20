"""Soft seamless noise for the hangar's mist and the clouds outside -> hangar/cloud_noise.png (red: billows, green: wisps)
Run from the project folder: python tools/make_cloud_noise.py"""
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(13)
f = np.hypot(*np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N))


def noise(low, high, fall):
    weight = np.where((f >= low) & (f <= high), np.maximum(f, 1.0) ** -fall, 0.0)
    out = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * weight).real
    return out / out.std()


billows = np.clip(.5 + .2 * noise(2, 120, 1.9), 0, 1)
wisps = np.clip(1 - np.abs(noise(2, 120, 1.8)) * .75, 0, 1) ** 1.5
Image.fromarray((np.dstack([billows, wisps, billows * 0]) * 255).round().astype(np.uint8)).save("hangar/cloud_noise.png")
