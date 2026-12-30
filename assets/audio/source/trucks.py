"""Renders the sounds of the lorries the player drives into assets/audio/trucks/. Needs numpy only.

    python assets/audio/source/trucks.py [name part]

Everything is made here; no recordings are used. A loop holds a whole number of engine cycles and is
filtered as a circle (by FFT), so its end leads into its beginning without a click. What sets one engine
apart from another: how many cylinders fire and when, which of them share an exhaust pipe, how unequal
they are, the length of the pipe, the silencer, and the rattle of the combustion in the block.
"""
import os
import sys
import wave
from concurrent.futures import ProcessPoolExecutor

import numpy as np

RATE = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "trucks")
ANCHORS = [600, 850, 1150, 1500, 1900, 2400]

# fire: (crank share of the cycle, bank). pipe: m. cut: silencer, Hz on load. knock: Hz of the block's modes.
# rough: how unequal the cylinders are. rattle, fan, breath: levels against the exhaust.
SIX = [(n / 6, n % 2) for n in range(6)]
ENGINES = {
    # A small four: quick, tinny and clattering.
    "city_180": dict(fire=[(n / 4, 0) for n in range(4)], pipe=1.5, cut=1050, body=[(118, 5), (310, 6), (640, 4)],
                     knock=[1450, 2300, 3600], rough=.10, rattle=.62, fan=.20, breath=.26, top=2450),
    # A middling six: even and busy, with a hum of gears.
    "beba_240": dict(fire=SIX, pipe=2.1, cut=820, body=[(92, 6), (235, 6), (520, 4)],
                     knock=[1150, 1900, 3000], rough=.07, rattle=.42, fan=.24, breath=.24, gear=.10, top=2450),
    # Five cylinders: a warble between that of a four and of a six.
    "rift_320": dict(fire=[(n / 5, 0) for n in range(5)], pipe=2.6, cut=700, body=[(76, 7), (190, 7), (430, 4)],
                     knock=[950, 1600, 2700], rough=.17, rattle=.38, fan=.22, breath=.22, top=2450),
    # Thirteen litres, calm and round.
    "nyati_460": dict(fire=SIX, pipe=3.2, cut=520, body=[(62, 7), (150, 6), (340, 3)],
                      knock=[760, 1300, 2200], rough=.06, rattle=.24, fan=.22, breath=.20, top=2100),
    # Fifteen litres with an open pipe: a hard bark on every stroke, more on every third.
    "kifaru_540": dict(fire=SIX, pipe=4.1, cut=880, body=[(71, 5), (205, 9), (470, 7)],
                       knock=[840, 1500, 2500], rough=.15, rattle=.30, fan=.16, breath=.30, split=.30, top=2100),
    # A V8: the banks fire unevenly, left left right left right right left right, so it burbles.
    "simba_660": dict(fire=[(n / 8, b) for n, b in enumerate([0, 1, 0, 0, 1, 0, 1, 1])], pipe=3.6, cut=640,
                      body=[(55, 9), (128, 8), (290, 5)], knock=[680, 1150, 2000], rough=.12, rattle=.22, fan=.18,
                      breath=.20, split=.55, top=2100),
}


def spectrum(n):
    return np.fft.rfftfreq(n, 1 / RATE)


def shaped(x, curve):
    """x, as a circle, through a filter given by its (complex) gain at every frequency."""
    return np.fft.irfft(np.fft.rfft(x) * curve, len(x))


def low(f, hz, order=2):
    return 1 / np.sqrt(1 + (f / hz) ** (2 * order))


def high(f, hz, order=2):
    return 1 - low(f, hz, order)


def peak(f, hz, q, db):
    return 1 + (10 ** (db / 20) - 1) / (1 + (q * (f / hz - hz / np.maximum(f, 1))) ** 2)


def band(f, hz, q):
    return 1 / (1 + (q * (f / hz - hz / np.maximum(f, 1))) ** 2)


def rms(x):
    return float(np.sqrt(np.mean(x * x)) + 1e-12)


def master(x, db):
    """Sets the loudness and rounds the peaks off, so nothing clips."""
    x = x - x.mean()
    for _ in range(3):
        x = x * (10 ** (db / 20) / rms(x))
        size = np.abs(x)
        x = np.where(size > .6, np.sign(x) * (.6 + .32 * np.tanh((size - .6) / .32)), x)
    return x


def pulses(n, starts, amps, rise, fall):
    """A row of pressure pulses: a steep front, then the cylinder blowing down."""
    out = np.zeros(n)
    span = int((rise + fall * 6) * RATE)
    for start, amp in zip(starts, amps):
        first = int(np.floor(start))
        t = (np.arange(span) + first - start) / RATE
        shape = np.where(t < 0, 0, np.where(t < rise, np.sin(np.pi / 2 * np.clip(t / rise, 0, 1)), np.exp(-(t - rise) / fall)))
        out[(first + np.arange(span)) % n] += amp * shape
    return out


def rattles(n, starts, amps, modes, rng, seconds=.0032):
    """Combustion knock: every firing rings the block, never twice the same."""
    out = np.zeros(n)
    span = int(seconds * 6 * RATE)
    t = np.arange(span) / RATE
    for start, amp in zip(starts, amps):
        ring = sum(rng.normal(1, .3) / (k + 1) ** .6 * np.sin(2 * np.pi * hz * rng.normal(1, .012) * t + rng.uniform(0, 6.28))
                   * np.exp(-t / (seconds / (1 + .4 * k))) for k, hz in enumerate(modes))
        ring += rng.normal(0, .5, span) * np.exp(-t / (seconds * .35))
        out[(int(start) + np.arange(span)) % n] += amp * ring
    return out


def engine(name, rpm, load, seed, brake=False):
    e = ENGINES[name]
    rng = np.random.default_rng(seed)
    who = np.random.default_rng(sum(map(ord, name)))  # the same uneven cylinders at every speed
    count = len(e["fire"])
    strong = 1 + who.normal(0, e["rough"], count)
    late = who.normal(0, e["rough"] * 9, count)  # degrees
    if "split" in e:  # the same few cylinders are heard more than the rest
        strong *= 1 + e["split"] * np.array([1 if k % (3 if count == 6 else 4) == 0 else -.25 for k in range(count)])
    cycle = 120 / rpm
    cycles = max(round(1.7 / cycle), 6)
    n = round(cycles * cycle * RATE)
    per = n / cycles
    f = spectrum(n)
    idle = np.clip((1100 - rpm) / 500, 0, 1)
    starts, amps, banks = [], [], []
    drift = np.interp(np.arange(cycles) / cycles, np.linspace(0, 1, 9), np.append(d := rng.normal(0, 1, 8), d[0]))
    for c in range(cycles):
        for k, (at, bank) in enumerate(e["fire"]):
            slip = late[k] + rng.normal(0, .8 + 2.2 * idle)
            starts.append((c + at + .04 + slip / 720) * per)
            amps.append(strong[k] * (1 + rng.normal(0, .05 + .08 * idle) + .04 * drift[c]))
            banks.append(bank)
    starts, amps, banks = map(np.array, (starts, amps, banks))
    flow = shaped(rng.normal(0, 1, n), low(f, 2600) * high(f, 90))
    out = np.zeros(n)
    fall = (.0055 if load else .0085) if not brake else .0022
    fall *= (900 / (rpm + 300)) ** .35
    for bank in (0, 1):
        mine = banks == bank
        if not mine.any():
            continue
        x = pulses(n, starts[mine], amps[mine], .0011 if load else .0024 if not brake else .0004, fall)
        x = x * (1 + flow * ((.30 if load else .45) if not brake else .6))
        # The pipe sends every pulse back upside down, duller each time; the two are not equally long.
        trip = 2 * e["pipe"] * (1 + .13 * bank) / 560
        keep = (.55 if not brake else .68) * low(f, 900, 1)
        out += shaped(x, 1 / (1 + keep * np.exp(-2j * np.pi * f * trip)))
    cut = e["cut"] * (1.0 if load else .62) * (.82 + .3 * (rpm - 600) / 1500) * (2.1 if brake else 1)
    # Mostly the change of pressure leaves the pipe, with some of the pressure itself for the depth.
    curve = (.30 + 1j * f / 240) * low(f, cut, 1.6) * high(f, 24)
    for hz, db in e["body"]:
        curve = curve * peak(f, hz, 1.5, db)
    out = shaped(out, curve)
    level = rms(out)

    def add(x, share):
        nonlocal out
        out = out + x * (level * share / rms(x))

    # A diesel knocks most when idling and when it is asked for much.
    knock = rattles(n, starts + .012 * per, amps, e["knock"], rng)
    add(shaped(knock, high(f, 420) * low(f, 4800)), e["rattle"] * ((1.0 if load else .55) + .55 * idle) * (.5 if brake else 1))
    ticks = rattles(n, [(c + k / (2 * count) + .01) * per for c in range(cycles) for k in range(2 * count)],
                    rng.uniform(.4, 1, 2 * count * cycles), [2900, 4300], rng, .0011)
    add(ticks, .05 + .06 * idle)
    turn = np.arange(n) / per * 2 * np.pi * 2  # crank angle
    breath = shaped(rng.normal(0, 1, n), band(f, 380 + rpm * .12, .9)) * (1 + .6 * np.cos(turn * count / 2))
    add(breath, e["breath"] * (1 if load else .35))
    blades = shaped(rng.normal(0, 1, n), band(f, 210 + rpm * .10, .8)) * (1 + .35 * np.cos(turn * 9 / 2))
    add(blades, e["fan"] * (rpm / 1500) ** .8 * (1 if load else 1.2))
    if "gear" in e:
        whole = round(21.5 * cycles * 2) / (cycles * 2)
        add(np.sin(turn * whole) * (1 + .3 * np.cos(turn / 2)), e["gear"] * (1 if load else .6))
    return master(out, (-16.0 if load else -20.0) if not brake else -17.0)


def turbo():
    """The whistle at full boost; the game bends it with the boost."""
    n = RATE * 2
    rng = np.random.default_rng(5)
    t = np.arange(n) / RATE
    f = spectrum(n)
    wander = shaped(rng.normal(0, 1, n), low(f, 5))
    wander *= .10 / rms(wander)
    x = np.sin(2 * np.pi * 3400 * t + wander * 9) + .30 * np.sin(2 * np.pi * 5100 * t + wander * 13 + 1)
    x += shaped(rng.normal(0, 1, n), band(f, 3400, 9)) * 1.7 + shaped(rng.normal(0, 1, n), band(f, 1900, 1)) * .5
    return master(x, -20)


def air(seconds, start, end, seed, sharp=.004, wet=0.0):
    """Air let out of the brakes: a hiss whose pitch falls with the pressure."""
    n = int(seconds * RATE)
    rng = np.random.default_rng(seed)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    f = spectrum(n)
    noise = rng.normal(0, 1, n)
    steps = 7
    for k in range(steps):
        hz = start * (end / start) ** (k / (steps - 1))
        weight = np.clip(1 - np.abs(t / seconds * (steps - 1) - k), 0, 1)
        x += shaped(noise, band(f, hz, .8) + .25 * band(f, hz * 2.1, 2)) * weight
    x *= (1 - np.exp(-t / sharp)) * np.exp(-t / (seconds * .27)) * np.clip((seconds - t) / .03, 0, 1)
    if wet:  # the valve flutters shut
        x *= 1 - wet * (.5 + .5 * np.sign(np.sin(2 * np.pi * 31 * t))) * np.clip(t / seconds * 2 - .3, 0, 1)
    thud = np.sin(2 * np.pi * 95 * t) * np.exp(-t / .03)
    return master(x / rms(x) + .8 * thud / rms(thud) * .5, -20)


def horn(notes, seed):
    """An air horn: reeds that buzz, each a little out of tune with the others."""
    n = RATE * 2
    rng = np.random.default_rng(seed)
    t = np.arange(n) / RATE
    f = spectrum(n)
    x = np.zeros(n)
    for hz in notes:
        hz = round(hz * 2) / 2  # whole waves in the loop
        shake = np.sin(2 * np.pi * 5.5 * t + rng.uniform(0, 6)) * .06
        for k in range(1, 26):
            x += np.sin(k * (2 * np.pi * hz * t + shake) + rng.uniform(0, 6)) / k ** .75
    x = shaped(x, low(f, 2600, 1) * high(f, 110) * peak(f, 620, 1.2, 7) * peak(f, 1500, 1.5, 5))
    return master(x + shaped(rng.normal(0, 1, n), band(f, 1800, .7)) * rms(x) * .10, -14)


HORNS = {"city_180": [392, 466], "beba_240": [330, 415], "rift_320": [277, 349],
         "nyati_460": [233, 294, 349], "kifaru_540": [196, 247, 311], "simba_660": [156, 196, 233, 311]}


def jobs():
    found = {}
    for name, e in ENGINES.items():
        for rpm in ANCHORS:
            if rpm > e["top"]:
                continue
            for load in (True, False):
                found["%s_%d_%s" % (name, rpm, "on" if load else "off")] = (engine, name, rpm, load, rpm + load + len(name))
        if e["top"] < 2400:
            found[name + "_brake"] = (engine, name, 1500, False, 77, True)
        found[name + "_horn"] = (horn, HORNS[name], len(name))
    found["turbo"] = (turbo,)
    found["air_brake"] = (air, .75, 4200, 1500, 1, .004, .5)
    found["air_park"] = (air, 1.7, 5200, 900, 2, .006)
    found["air_shift"] = (air, .26, 3600, 2200, 3, .002)
    return found


def save(path, x):
    with wave.open(path, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(np.clip(np.round(x * 32767), -32767, 32767).astype("<i2").tobytes())


def make(item):
    label, (work, *args) = item
    save(os.path.join(OUT, label + ".wav"), work(*args))
    return label


if __name__ == "__main__":
    part = sys.argv[1] if len(sys.argv) > 1 else ""
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(6) as crew:
        done = list(crew.map(make, [item for item in jobs().items() if part in item[0]]))
    print("%d sounds made" % len(done))
