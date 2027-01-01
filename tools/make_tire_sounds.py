"""Builds the tire sounds in res://sounds/tires/ from scratch (needs NumPy):

    python tools/make_tire_sounds.py

pop:  the tire bursts: a crack, a thump, and the air rushing out after it.
flap: one slap of an empty tire against the ground. TireSound plays it once for
      every turn of the wheel.
"""
import os

import numpy as np

from make_engine_sounds import OUT, RATE, noise, save

TIRES = os.path.join(OUT, "..", "tires")


def thump(t, tones):
    """Low tones that drop in pitch as they die away: [frequency, strength, decay (s)]."""
    drop = 1 + 0.5 * np.exp(-t / 0.018)
    return sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * np.cumsum(drop) / RATE) for f, a, d in tones)


def main():
    os.makedirs(TIRES, exist_ok=True)
    rng = np.random.default_rng(7)

    t = np.arange(int(RATE * 1.5)) / RATE
    n = len(t)
    crack = noise(rng, n, 250, 12000, -0.35) * np.exp(-t / 0.016)
    boom = thump(t, [[68, 2.6, .075], [145, 1.5, .04], [310, .7, .018]])
    # The air goes fast at first, then splutters out past the rubber.
    splutter = 1 + 0.45 * np.sin(2 * np.pi * (31 * t - 7 * t ** 2)) * np.minimum(t / 0.1, 1)
    rush = noise(rng, n, 900, 9000, -0.6) * splutter * np.minimum(t / 0.01, 1) * (0.5 * np.exp(-t / 0.09) + 0.2 * np.exp(-t / 0.42))
    pop = np.tanh((1.5 * crack + boom) * np.minimum(t / 0.0005, 1)) * 0.9 + rush * 0.3
    save("pop", pop * np.minimum((t[-1] - t) / 0.1, 1), TIRES)

    t = np.arange(int(RATE * 0.2)) / RATE
    slap = noise(rng, len(t), 180, 2200, -0.9) * np.exp(-t / 0.018)
    flap = np.tanh(0.8 * slap + thump(t, [[74, 1.1, .04], [150, .6, .022]])) * np.minimum(t / 0.0015, 1)
    save("flap", flap * np.minimum((t[-1] - t) / 0.03, 1) * 0.7, TIRES)


if __name__ == "__main__":
    main()
