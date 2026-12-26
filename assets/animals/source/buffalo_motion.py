"""How a Cape buffalo moves: heavy, the head low and nodding, the body swaying over its feet. Each
gait: ground speed, stride time, share of it a foot stands (duty), and when each foot comes down (LH
left hind, and so on). Angles in radians, positive raises the nose."""
import math

import buffalo
import rig

GAITS = {
    # four beats, lateral sequence: left hind, left fore, right hind, right fore
    "walk": {"speed": 1.1, "seconds": 1.2666667, "duty": 0.66, "at": {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75},
             "lift": (0.090, 0.075), "fold": (1.05, 0.65), "hoof": 0.45, "pastern": 0.45, "give": 0.0},
    # two beats, diagonal pairs
    "trot": {"speed": 3.3, "seconds": 0.6666667, "duty": 0.40, "at": {"LH": 0.0, "RF": 0.0, "RH": 0.5, "LF": 0.5},
             "lift": (0.13, 0.11), "fold": (1.35, 0.85), "hoof": 0.55, "pastern": 0.65, "give": 0.0},
    # transverse gallop: hind, hind, fore, fore, then all four off the ground
    "gallop": {"speed": 11.0, "seconds": 0.4666667, "duty": 0.19, "at": {"LH": 0.0, "RH": 0.11, "LF": 0.40, "RF": 0.54},
               "lift": (0.22, 0.18), "fold": (1.60, 1.00), "hoof": 0.8, "pastern": 0.85, "give": 0.0},
}
MID = {True: buffalo.FRONT["sole"][1] - 0.02, False: buffalo.HIND["sole"][1] - 0.01}
KEY_EVERY = {"idle": 2, "graze": 2, "alert": 2, "walk": 2}


def wave(t, cycles=1, at=0.0):
    return math.cos(2 * math.pi * (cycles * t - at))


def gait_body(name, t):
    if name == "walk":
        # the great head swings down as each fore foot takes the weight; the barrel rolls side to side
        return {"shift": (0.028 * wave(t, 1, 0.45), 0, -0.022 + 0.013 * wave(t, 2, 0.08)),
                "pitch": 0.010 * wave(t, 2, 0.3), "spine": 0.008 * wave(t, 2, 0.6),
                "neck1": -0.10 - 0.075 * wave(t, 2, 0.34), "neck2": -0.02 * wave(t, 2, 0.4), "head": 0.05 + 0.035 * wave(t, 2, 0.42),
                "look": 0.035 * wave(t, 1, 0.3), "pelvis": 0.030 * wave(t, 2, 0.15),
                "ear_L": (0.06 * wave(t, 2, 0.1), 0.06 * wave(t, 2, 0.45)), "ear_R": (0.06 * wave(t, 2, 0.6), 0.06 * wave(t, 2, 0.95)),
                "tail": [0.14 * wave(t, 1, 0.1), 0.19 * wave(t, 1, 0.2), 0.24 * wave(t, 1, 0.3)]}
    if name == "trot":
        return {"shift": (0.010 * wave(t, 1, 0.2), 0, -0.035 - 0.028 * wave(t, 2, 0.42)), "pitch": 0.012 * wave(t, 2, 0.1),
                "neck1": -0.12 - 0.035 * wave(t, 2, 0.55), "head": 0.04 + 0.02 * wave(t, 2, 0.7), "tail_lift": 0.30,
                "ear_L": (0.0, 0.10 * wave(t, 2, 0.6)), "ear_R": (0.0, 0.10 * wave(t, 2, 0.6)),
                "tail": [0.10 * wave(t, 1), 0.15 * wave(t, 1, 0.15), 0.2 * wave(t, 1, 0.3)]}
    # the charge: head down and forward, the back gathering and stretching, the tail up
    return {"shift": (0, 0, -0.072 + 0.038 * wave(t, 1, 0.84)), "pitch": 0.065 * wave(t, 1, 0.10),
            "spine": 0.012 * wave(t, 1, 0.85), "chest": -0.022 * wave(t, 1, 0.85), "pelvis": 0.11 * wave(t, 1, 0.90),
            "neck1": -0.30 - 0.10 * wave(t, 1, 0.20), "neck2": -0.06, "head": 0.22 + 0.05 * wave(t, 1, 0.25),
            "tail_lift": 1.05 + 0.15 * wave(t, 1, 0.5), "ear_L": (-0.15, -0.30), "ear_R": (-0.15, -0.30),
            "tail": [0.06 * wave(t, 1), 0.09 * wave(t, 1, 0.15), 0.13 * wave(t, 1, 0.3)]}


def gait(name, t):
    g = GAITS[name]
    feet = {}
    travel = g["speed"] * g["seconds"] * g["duty"]
    for leg, at in g["at"].items():
        front = leg[1] == "F"
        k = 0 if front else 1
        feet[leg] = rig.step_cycle(t - at, g["duty"], travel, MID[front], g["lift"][k], g["fold"][k], g["hoof"], g["pastern"],
                                   buffalo.FOOT, g["give"])
    return gait_body(name, t), feet


def standing(spread=None):
    rest = {leg: (buffalo.FRONT["sole"][1] if leg[1] == "F" else buffalo.HIND["sole"][1], 0, 0, 0, 0) for leg in rig.LEGS}
    for leg, dy in (spread or {}).items():
        rest[leg] = (rest[leg][0] + dy, 0, 0, 0, 0)
    return rest


def bump(t, start, length):
    """0, up to 1 and back to 0 over part of the clip."""
    u = (t - start) % 1.0
    return math.sin(math.pi * u / length) ** 2 if u < length else 0.0


def blink(body, t, moments, seconds):
    shut = max(bump(t, at, 0.26 / seconds) for at in moments)
    body["turns"] = {"lid_L": buffalo.lid_turn(-1, shut), "lid_R": buffalo.lid_turn(1, shut)}


def swishing(t, start, length, turns):
    s = bump(t, start, length)
    return [0.40 * s * math.sin(2 * math.pi * t * turns), 0.65 * s * math.sin(2 * math.pi * t * turns - 0.9),
            0.90 * s * math.sin(2 * math.pi * t * turns - 1.8)]


def idle(t):
    """Standing, chewing the cud, flicking its ears, swishing flies off, the head swinging slowly."""
    first, second = swishing(t, 0.08, 0.20, 9), swishing(t, 0.58, 0.16, 9)
    chew = (0.5 - 0.5 * wave(t, 10)) * (1.0 - 0.8 * bump(t, 0.38, 0.14))
    body = {"shift": (0.016 * wave(t, 1), 0, -0.006 - 0.004 * wave(t, 3)), "neck1": -0.03 + 0.025 * wave(t, 1, 0.3),
            "head": 0.015 * wave(t, 2, 0.1) + 0.010 * wave(t, 10, 0.25), "jaw": 0.085 * chew,
            "look": 0.20 * math.sin(2 * math.pi * t) * (0.6 + 0.4 * wave(t, 1, 0.25)),
            "tail": [a + b for a, b in zip(first, second)],
            "ear_L": (0.55 * bump(t, 0.20, 0.07) + 0.45 * bump(t, 0.27, 0.06), 0.35 * bump(t, 0.20, 0.13) - 0.12 * bump(t, 0.6, 0.3)),
            "ear_R": (0.60 * bump(t, 0.47, 0.06) + 0.30 * bump(t, 0.80, 0.07), 0.30 * bump(t, 0.47, 0.06))}
    blink(body, t, (0.15, 0.53, 0.86), 8.0)
    return body, standing()


def graze(t):
    """Head to the ground, cropping with a sideways pull, one fore foot stepping on and later back."""
    pull = wave(t, 8)
    body = {"shift": (0.010 * wave(t, 1, 0.2), 0, -0.055), "pitch": -0.085,
            "neck1": -0.80 + 0.018 * wave(t, 2), "neck2": -0.22, "head": 0.40 + 0.05 * pull,
            "jaw": 0.05 * (1 + wave(t, 20)), "look": 0.17 * math.sin(2 * math.pi * t),
            "tail": swishing(t, 0.55, 0.25, 8),
            "ear_L": (0.4 * bump(t, 0.2, 0.08), 0.15), "ear_R": (0.45 * bump(t, 0.66, 0.08), 0.15)}
    feet = standing({"LF": -0.10, "RF": 0.10})

    def step(leg, start, end, length=0.09):
        base = feet[leg]
        for begin, frm, to in ((start, 0.0, 1.0), (end, 1.0, 0.0)):
            u = (t - begin) % 1.0
            if u < length:
                s = u / length
                part = frm + (to - frm) * s * s * (3 - 2 * s)
                return (base[0] + 0.18 * part, 0.07 * math.sin(math.pi * s), -0.3 * math.sin(math.pi * s),
                        -0.25 * math.sin(math.pi * s), 0.6 * math.sin(math.pi * s))
        stepped = (t - start) % 1.0 < (end - start) % 1.0
        return (base[0] + (0.18 if stepped else 0.0),) + base[1:]

    feet["LF"] = step("LF", 0.30, 0.82)
    blink(body, t, (0.24, 0.52, 0.88), 9.0)
    return body, feet


def alert(t):
    """The famous stare: head lifted, nose raised, dead still but for the ears."""
    body = {"shift": (0, 0, -0.004 * wave(t, 2)), "neck1": 0.20 + 0.010 * wave(t, 2), "neck2": 0.08, "head": 0.14,
            "look": 0.14 * math.sin(2 * math.pi * t), "tail": [0.0, 0.05 * wave(t, 1), 0.1 * wave(t, 1, 0.2)],
            "ear_L": (-0.10 + 0.3 * bump(t, 0.4, 0.08), 0.40), "ear_R": (-0.10 + 0.3 * bump(t, 0.85, 0.08), 0.40)}
    blink(body, t, (0.56,), 5.0)
    return body, standing()


FLIGHT = ("gallop",)  # clips with a moment when no foot is down
MOST_UP = {}


# clip: (seconds, ground speed, pose)
def clips():
    out = {"idle": (8.0, 0.0, idle), "graze": (9.0, 0.0, graze), "alert": (5.0, 0.0, alert)}
    for name, g in GAITS.items():
        out[name] = (g["seconds"], g["speed"], lambda t, n=name: gait(n, t))
    return out


def stance(name):
    """For each foot, when it comes down and for what share of the clip it stands."""
    if name in GAITS:
        return {leg: [at, GAITS[name]["duty"]] for leg, at in GAITS[name]["at"].items()}
    if name == "graze":
        return {"RF": [0.0, 1.0], "LH": [0.0, 1.0], "RH": [0.0, 1.0]}
    return {leg: [0.0, 1.0] for leg in rig.LEGS}
