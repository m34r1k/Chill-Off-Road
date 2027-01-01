"""Builds the water sounds in res://sounds/water/ from scratch (needs NumPy):

    python tools/make_water_sounds.py

splash: the car drives into the water: a slap, then the spray coming down again.
wade:   a loop of water being pushed aside, with bubbles in it. Wading plays it
        louder and higher the faster the car goes.
"""
import os

import numpy as np

from make_engine_sounds import OUT, RATE, noise, save

WATER = os.path.join(OUT, "..", "water")


def bubbles(rng, n, count, low, high):
    """Little drops and bubbles: each a short tone that rises as it dies away. Wraps round."""
    out = np.zeros(n)
    for _ in range(count):
        f = np.exp(rng.uniform(np.log(low), np.log(high)))
        long = rng.uniform(.018, .07)
        t = np.arange(int(RATE * long * 4)) / RATE
        tone = np.sin(2 * np.pi * f * (t + 1.6 * t ** 2 / long * .25)) * np.exp(-t / long) * np.minimum(t / .003, 1)
        at = rng.integers(0, n)
        out[(at + np.arange(len(t))) % n] += tone * rng.uniform(.15, 1) * (600 / f) ** .5
    return out / np.abs(out).max()


def main():
    os.makedirs(WATER, exist_ok=True)
    rng = np.random.default_rng(21)

    n = int(RATE * 1.7)
    t = np.arange(n) / RATE
    slap = noise(rng, n, 90, 1500, -.9) * np.exp(-t / .07)
    spray = noise(rng, n, 700, 9000, -.55) * np.minimum(t / .05, 1) * (.8 * np.exp(-t / .22) + .25 * np.exp(-t / .6))
    drops = bubbles(rng, n, 130, 500, 2600) * np.minimum(t / .2, 1) * np.exp(-t / .5)
    splash = np.tanh(1.3 * slap + .8 * spray) + .35 * drops
    save("splash", splash * np.minimum(t / .002, 1) * np.minimum((t[-1] - t) / .2, 1) * .8, WATER)

    n = int(RATE * 4)
    t = np.arange(n) / RATE
    # It swells and eases, a whole number of times over the loop.
    swell = 1 + .28 * np.sin(2 * np.pi * t * 3 / 4) + .2 * np.sin(2 * np.pi * t * 7 / 4 + 1) + .12 * np.sin(2 * np.pi * t * 13 / 4 + 2)
    wade = (noise(rng, n, 140, 1100, -.8) * .8 + noise(rng, n, 900, 6000, -.7) * .35) * swell + .4 * bubbles(rng, n, 260, 260, 1500)
    save("wade", np.tanh(wade * .8) * .75, WATER)


if __name__ == "__main__":
    main()
