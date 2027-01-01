"""How a wildebeest moves: a zebra's gaits with the head carried low, in a rocking canter, and its own way down to
the grass, for its neck starts lower and its face is longer."""
import wildebeest  # noqa: F401  before the zebra's motion, which reads the measures this one sets
import zebra_motion as z

GAITS = z.GAITS
GAITS["gallop"] = dict(GAITS["gallop"], speed=10.5, duty=0.185)
FLIGHT, MOST_UP = z.FLIGHT, z.MOST_UP
stance = z.stance


def gait(name, t):
    body, feet = z.gait(name, t)
    body["neck1"] *= 0.45
    body["head"] *= 0.5
    if name == "gallop":  # the rocking-horse canter it is known for
        body["pitch"] *= 1.1
        body["tail_lift"] = 0.55 + 0.25 * z.wave(t, 1, 0.5)
    return body, feet


def graze(t):
    body, feet = z.graze(t)
    body.update({"pitch": -0.105, "shift": (body["shift"][0], 0, -0.022), "neck1": -1.395 + 0.02 * z.wave(t, 2), "neck2": -0.22,
                 "head": 0.96 + 0.05 * z.wave(t, 7)})
    return body, feet


def clips():
    out = {"idle": (6.0, 0.0, z.idle), "graze": (8.0, 0.0, graze), "alert": (5.0, 0.0, z.alert)}
    for name, g in GAITS.items():
        out[name] = (g["seconds"], g["speed"], lambda t, n=name: gait(n, t))
    return out
