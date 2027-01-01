"""Builds the engine sounds in res://sounds/engine/ from scratch (needs NumPy):

    python tools/make_engine_sounds.py

Every engine is made the way a real one sounds: each cylinder that fires sends
a puff of pressure down the exhaust, in the firing order and through the pipes
that engine has. The pipes ring, the gas hisses, the valves tick, and diesels
knock. That is what makes an even four buzz, a six hum and a V8 rumble.

For each engine there is a loop at several engine speeds, once pulling hard
("on") and once off the throttle ("off"). EngineSound blends between them. All
loops wrap round without a seam, because everything is worked out in a circle.
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds", "engine")

# fires: when each cylinder fires, as a share of one full cycle (two turns).
# bank: which exhaust manifold it goes into. pipes: what rings, as
# [frequency (Hz), strength, how long it rings (s)]. speeds: rpm of the loops.
ENGINES = {
    "four": dict(fires=[0, .25, .5, .75], bank=[0, 0, 0, 0], sharp=0.0011, hiss=0.16, tick=0.05, knock=0.0,
                 pipes=[[92, .8, .030], [185, 1.0, .020], [330, .8, .013], [560, .5, .008], [980, .28, .005], [1900, .12, .003]],
                 speeds=[800, 1300, 2000, 3000, 4300, 6000]),
    "six": dict(fires=[i / 6 for i in range(6)], bank=[0, 0, 0, 1, 1, 1], sharp=0.0014, hiss=0.13, tick=0.045, knock=0.0,
                pipes=[[78, 1.0, .036], [150, 1.0, .024], [270, .75, .015], [450, .42, .009], [820, .2, .005], [1600, .08, .003]],
                speeds=[680, 1150, 1800, 2700, 3800, 5100]),
    "v6": dict(fires=[i / 6 for i in range(6)], bank=[0, 1, 0, 1, 0, 1], sharp=0.0011, hiss=0.15, tick=0.04, knock=0.0,
               pipes=[[85, .9, .032], [172, 1.0, .022], [305, .9, .014], [520, .55, .009], [930, .3, .005], [1750, .12, .003]],
               speeds=[700, 1200, 1900, 2900, 4300, 6200]),
    # A cross-plane V8 fires evenly, but each bank of four doesn't: the rumble.
    "v8": dict(fires=[i / 8 for i in range(8)], bank=[0, 1, 1, 0, 1, 0, 0, 1], sharp=0.0015, hiss=0.14, tick=0.03, knock=0.0,
               pipes=[[58, 1.1, .046], [112, 1.1, .032], [205, .85, .019], [365, .5, .011], [690, .26, .006], [1400, .1, .003]],
               speeds=[640, 1100, 1800, 2800, 4200, 6100]),
    "diesel": dict(fires=[0, .25, .5, .75], bank=[0, 0, 0, 0], sharp=0.0016, hiss=0.17, tick=0.05, knock=0.55,
                   pipes=[[72, 1.0, .034], [140, 1.0, .024], [255, .7, .015], [430, .45, .009], [800, .25, .005], [1500, .12, .003]],
                   speeds=[750, 1150, 1700, 2400, 3300, 4300]),
}


def circular(signal, response):
    """Filters a loop so that its end flows into its start."""
    n = len(signal)
    padded = np.zeros(n)
    for i in range(0, len(response), n):
        part = response[i:i + n]
        padded[:len(part)] += part
    return np.fft.irfft(np.fft.rfft(signal) * np.fft.rfft(padded), n)


def ring(pipes, detune=1.0, seconds=0.25):
    t = np.arange(int(RATE * seconds)) / RATE
    out = np.zeros(len(t))
    for frequency, strength, decay in pipes:
        out += strength * np.exp(-t / (decay * 0.6)) * np.sin(2 * np.pi * frequency * detune * t) * frequency ** 0.35
    return out / np.sqrt(np.sum(out ** 2))


def noise(rng, n, low, high, slope):
    """A loop of noise between two frequencies, quieter towards the top."""
    f = np.fft.rfftfreq(n, 1 / RATE)
    shape = np.where((f > low) & (f < high), (np.maximum(f, 1) / low) ** slope, 0.0)
    out = np.fft.irfft(shape * np.exp(2j * np.pi * rng.random(len(f))), n)
    return out / np.std(out)


def even_out(sound, pulling, speed):
    """Keeps any one overtone from drowning the rest, which would turn the engine
    into a flute, and lets the upper ones through as it works harder."""
    f = np.fft.rfftfreq(len(sound), 1 / RATE)
    x = np.fft.rfft(sound)
    size = np.abs(x) + 1e-12
    x *= (size / size.max()) ** -0.36
    corner = 260 + 420 * pulling + 700 * speed
    x *= 1 / (1 + (f / corner) ** 2) ** 0.62
    x *= 1 / (1 + (38 / np.maximum(f, 1)) ** 4)
    for _ in range(6): # no single note may carry more than about a fifth of it all
        energy = np.abs(x) ** 2
        x *= np.sqrt(np.minimum(1.0, 0.17 * energy.sum() / np.maximum(energy, 1e-20)))
    sound = np.fft.irfft(x, len(sound))
    return sound / np.std(sound)


def puffs(n, times, sizes, width):
    """Pressure puffs: up fast, down slower. Placed between samples, so the pitch is exact."""
    out = np.zeros(n)
    reach = int(width * 12 * RATE) + 2
    for at, size in zip(times, sizes):
        first = int(np.ceil(at))
        t = (np.arange(first, first + reach) - at) / RATE / width
        out[np.arange(first, first + reach) % n] += size * t * np.exp(1 - t)
    return out


def build(name, spec, rpm, pulling):
    rng = np.random.default_rng(sum(map(ord, name)) * 1000 + rpm + pulling)
    cycle = 120.0 / rpm
    cycles = max(int(round(1.7 / cycle)), 4)
    n = int(round(cycles * cycle * RATE))
    step = n / cycles
    fires, bank = np.array(spec["fires"]), np.array(spec["bank"])
    own = 1 + rng.normal(0, 0.15, len(fires))       # no two cylinders are quite alike
    speed = rpm / spec["speeds"][-1]
    rough = (0.05 if pulling else 0.14) * (1.3 - speed)

    sound = np.zeros(n)
    flow = np.zeros(n)
    every = []
    for side in range(2):
        mine = np.where(bank == side)[0]
        if len(mine) == 0:
            continue
        times, sizes = [], []
        for c in range(cycles):
            for k in mine:
                times.append((c + fires[k] + rng.normal(0, 0.0016 if pulling else 0.003)) * step % n)
                sizes.append(own[k] * max(1 + rng.normal(0, rough), 0.2))
        every += times
        # Off the throttle there's less gas, and it leaves more softly.
        width = spec["sharp"] * (1.0 if pulling else 1.7) * (1.15 - 0.35 * speed)
        gas = puffs(n, times, sizes, width)
        gas -= gas.mean()
        flow += puffs(n, times, sizes, width * 2.5)
        # The two banks run through pipes of slightly different length.
        pipe = circular(gas, ring(spec["pipes"], 1.0 if side == 0 else 1.06))
        sound += pipe * (1.0 if side == 0 else 0.86)
        sound += circular(np.gradient(gas), ring(spec["pipes"][2:], 1.0 + 0.09 * side, 0.06)) * (0.5 if pulling else 0.2) * np.std(pipe) / max(np.std(np.gradient(gas)), 1e-9)
    sound = even_out(sound, 1.0 if pulling else 0.0, speed)
    # The deep push of the gas itself, under the ringing of the pipes.
    body = flow - flow.mean()
    sound += 0.28 * body / np.std(body) * (1.1 - 0.8 * speed)

    # Gas rushing out, in time with the puffs.
    gust = flow / flow.max()
    hiss = noise(rng, n, 250, 7500, -0.75) * (0.35 + gust)
    sound += hiss * spec["hiss"] * (1.0 if pulling else 0.55) * (0.6 + 0.7 * speed)
    # Valves and chains, twice for every firing.
    ticks = puffs(n, [(t + d * step / len(fires)) % n for t in every for d in (0.31, 0.77)],
                  0.5 + rng.random(len(every) * 2), 0.00012)
    sound += circular(ticks, ring([[2600, 1, .0016], [4300, .8, .001], [6100, .4, .0008]], 1, 0.02)) * spec["tick"] * 9 * (1.1 - 0.6 * speed)
    if spec["knock"]:
        # Diesel fuel goes off all at once: a hard knock on every firing.
        hits = puffs(n, every, 0.45 + 0.9 * rng.random(len(every)), 0.00016)
        metal = ring([[1150, 1, .0035], [1850, .9, .0028], [2900, .7, .002], [4200, .4, .0013]], 1, 0.03)
        sound += circular(hits, metal) * spec["knock"] * 9 * (1.0 if pulling else 0.8) * (1.2 - 0.65 * speed)

    sound -= sound.mean()
    sound /= np.std(sound)
    sound = np.tanh(sound * (0.55 if pulling else 0.4)) # pipes and ears both squash the peaks
    return sound / np.std(sound) * 0.16


def whistle(pitches, seconds, air):
    """Whole numbers of waves, so these loop too. pitches: [Hz, strength]."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    rng = np.random.default_rng(7)
    out = np.zeros(n)
    for hz, strength in pitches:
        whole = round(hz * seconds) / seconds
        out += strength * np.sin(2 * np.pi * whole * t + 0.6 * np.sin(2 * np.pi * 3 / seconds * t))
    out = out / np.std(out) + air * noise(rng, n, 900, 9000, -0.4)
    return out / np.std(out) * 0.12


def one_shots():
    rng = np.random.default_rng(3)
    shots = {}
    t = np.arange(int(RATE * 0.55)) / RATE
    # Turbo pressure let go: a sigh that falls in pitch.
    air = noise(rng, len(t), 1200, 9000, -0.5)
    flutter = 1 + 0.5 * np.sin(2 * np.pi * 27 * t) * np.exp(-t * 7)
    shots["blowoff"] = air * flutter * np.minimum(t / 0.012, 1) * np.exp(-t / 0.12) * 0.16
    # A gear going in: a dull clunk from under the floor.
    t = np.arange(int(RATE * 0.22)) / RATE
    clunk = sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * t) for f, a, d in [[95, 1, .035], [170, .6, .022], [410, .3, .01], [1150, .12, .004]])
    clunk += 0.12 * noise(rng, len(t), 300, 4000, -0.8) * np.exp(-t / 0.008)
    shots["clunk"] = clunk * 0.45
    # Fuel going off in the exhaust.
    for i in range(3):
        t = np.arange(int(RATE * 0.2)) / RATE
        pop = noise(rng, len(t), 90, 5000, -0.7) * np.exp(-t / (0.012 + 0.006 * i))
        pop += sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * t) for f, a, d in [[88 + 12 * i, 2.4, .03], [205, 1.3, .016]])
        shots["pop_%d" % (i + 1)] = np.tanh(pop * np.minimum(t / 0.0007, 1)) * 0.55
    # Broken teeth going round: an uneven grind that loops.
    n = int(RATE * 1.2)
    teeth = np.sort(rng.random(34)) * n
    grind = circular(puffs(n, teeth, 0.3 + rng.random(34), 0.0003), ring([[640, 1, .012], [1230, .9, .009], [2350, .6, .005]], 1, 0.08))
    grind = grind / np.std(grind) + 0.35 * noise(rng, n, 400, 5000, -0.6)
    shots["grind"] = grind / np.std(grind) * 0.11
    return shots


def machines():
    """The starter motor and the winch (loops), and the winch's hook catching."""
    rng = np.random.default_rng(11)
    sounds = {}
    n = RATE
    t = np.arange(n) / RATE
    # The starter labors every time a cylinder squeezes its air: seven times a second.
    squeeze = np.sin(2 * np.pi * 7 * t)
    strain = 0.62 + 0.38 * squeeze
    whirr = sum(a * np.sin(2 * np.pi * f * t + 2.2 * np.cos(2 * np.pi * 7 * t)) for f, a in [[196, .7], [392, 1.0], [784, .55], [1176, .3], [1568, .16]])
    whirr = whirr / np.std(whirr) * strain + 0.5 * noise(rng, n, 200, 5000, -0.7) * (0.5 + 0.5 * strain)
    chug = circular(puffs(n, np.arange(7) * n / 7, np.ones(7), 0.006), ring([[64, 1, .05], [118, .8, .03], [240, .4, .015]]))
    sounds["starter"] = whirr / np.std(whirr) * 0.085 + chug / np.std(chug) * 0.05
    # An electric motor through a lot of small gears.
    hum = sum(a * np.sin(2 * np.pi * f * t + 0.35 * np.sin(2 * np.pi * 12 * t)) for f, a in [[118, .5], [236, .8], [472, 1.0], [710, .5], [944, .45], [1888, .16]])
    teeth = circular(puffs(n, np.arange(59) * n / 59, 0.7 + 0.5 * rng.random(59), 0.0006), ring([[820, 1, .006], [1650, .7, .004], [2900, .4, .002]], 1, 0.05))
    hum = hum / np.std(hum) + 0.55 * teeth / np.std(teeth) + 0.25 * noise(rng, n, 500, 6000, -0.6)
    sounds["winch"] = hum / np.std(hum) * 0.1
    # Steel on steel, and the strap taking hold.
    t = np.arange(int(RATE * 0.4)) / RATE
    clank = sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * t) for f, a, d in [[1480, .5, .05], [2310, .45, .04], [3720, .3, .025], [5200, .16, .014], [150, .8, .03]])
    clank += 0.5 * noise(rng, len(t), 200, 3000, -0.8) * np.exp(-t / 0.02)
    sounds["hook"] = clank * 0.32
    return sounds


def save(name, sound, folder=OUT):
    peak = np.abs(sound).max()
    if peak > 0.97:
        sound = sound * 0.97 / peak
    data = (sound * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(folder, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, spec in ENGINES.items():
        for rpm in spec["speeds"]:
            for pulling in (True, False):
                save("%s_%d_%s" % (name, rpm, "on" if pulling else "off"), build(name, spec, rpm, pulling))
        print(name, "done")
    save("turbo", whistle([[2400, 1.0], [4800, 0.25], [2530, 0.3]], 1.0, 0.5))
    save("supercharger", whistle([[620, 1.0], [1240, 0.7], [1860, 0.45], [2480, 0.25]], 1.0, 0.15))
    save("gears", whistle([[480, 1.0], [960, 0.35], [1440, 0.15]], 1.0, 0.1))
    for name, sound in list(one_shots().items()) + list(machines().items()):
        save(name, sound)


if __name__ == "__main__":
    main()
