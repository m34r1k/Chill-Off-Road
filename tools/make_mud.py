"""Makes textures/mud.png: four kinds of mud, one in each channel, that repeat seamlessly.

  red    spatter: round drops and short flicks, each on its own
  green  caked: thick and lumpy, the way it builds up in a wheel arch
  blue   dried: plates with cracks between them
  alpha  runs: streaks that ran down while it was wet

Each is a height map spread evenly from 0 to 1, so "show what is above 1 - a" always
covers about a share `a` of the surface (see shaders/car_wear.gdshader).

    python tools/make_mud.py
"""
import os
import struct
import zlib

import numpy as np

SIZE = 512
rng = np.random.default_rng(7)
freq_y, freq_x = np.meshgrid(np.fft.fftfreq(SIZE) * SIZE, np.fft.fftfreq(SIZE) * SIZE, indexing="ij")


def even(a):
    """The same picture with its values spread evenly from 0 to 1."""
    order = np.empty(a.size)
    order[np.argsort(a, axis=None, kind="stable")] = np.linspace(0.0, 1.0, a.size)
    return order.reshape(a.shape)


def clouds(low, high, slope, stretch=1.0):
    """Smooth noise with details between `low` and `high` to the picture."""
    f = np.hypot(freq_x, freq_y * stretch)
    band = np.where((f >= low) & (f <= high), 1.0 / np.maximum(f, 1.0) ** slope, 0.0)
    a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * band).real
    return (a - a.mean()) / a.std()


yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(float)


def away(y, x):
    """How far every pixel is from a spot, over the edges too."""
    dy = (yy - y + SIZE / 2) % SIZE - SIZE / 2
    dx = (xx - x + SIZE / 2) % SIZE - SIZE / 2
    return dy, dx


def spatter():
    a = np.zeros((SIZE, SIZE))
    wobble = clouds(6, 60, 1.0) * 0.16
    for i in range(1500):
        y, x = rng.uniform(0, SIZE, 2)
        radius = min(1.6 * (1.0 - rng.random()) ** -0.62, 26.0)
        rank = rng.random()
        dy, dx = away(y, x)
        # Some were flying fast and left a tail.
        turn = rng.uniform(0, np.pi)
        longer = 1.0 if rng.random() < 0.6 else rng.uniform(1.5, 3.5)
        u = dx * np.cos(turn) + dy * np.sin(turn)
        v = -dx * np.sin(turn) + dy * np.cos(turn)
        r = np.hypot(u / longer, v) / radius + wobble
        dome = np.clip(1.25 - r * r, 0.0, 1.0)
        a = np.maximum(a, np.where(r < 1.1, rank * (0.55 + 0.45 * dome), 0.0))
    return even(a + clouds(20, 200, 0.5) * 0.004)


def caked():
    lumps = 1.0 - np.abs(clouds(5, 40, 1.1))
    return even(clouds(2, 14, 1.5) * 0.9 + lumps * 0.75 + clouds(30, 200, 0.7) * 0.28)


def dried():
    nearest = np.full((SIZE, SIZE), 1e9)
    second = nearest.copy()
    plate = np.zeros((SIZE, SIZE))
    bend_y, bend_x = clouds(4, 40, 1.2) * 4.0, clouds(4, 40, 1.2) * 4.0
    for i in range(260):
        y, x = rng.uniform(0, SIZE, 2)
        dy, dx = away(y, x)
        d = np.hypot(dy + bend_y, dx + bend_x)
        closer = d < nearest
        second = np.where(closer, nearest, np.minimum(second, d))
        plate = np.where(closer, rng.random(), plate)
        nearest = np.minimum(nearest, d)
    crack = np.clip((second - nearest) / 5.0, 0.0, 1.0)
    curled = np.clip((second - nearest) / 26.0, 0.0, 1.0)
    return even(clouds(2, 10, 1.4) * 0.35 + plate * 0.7 - curled * 0.25 + clouds(30, 200, 0.6) * 0.06) * crack


def runs():
    long = clouds(3, 90, 0.9, stretch=9.0)
    return even(long + clouds(2, 9, 1.4) * 0.7 + clouds(30, 200, 0.6) * 0.12)


def write_png(path, pixels):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = b"".join(b"\0" + row.tobytes() for row in pixels)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", pixels.shape[1], pixels.shape[0], 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    kinds = np.stack([spatter(), caked(), dried(), runs()], axis=-1)
    write_png(os.path.join(here, "textures", "mud.png"), (kinds * 255.0 + 0.5).astype(np.uint8))
