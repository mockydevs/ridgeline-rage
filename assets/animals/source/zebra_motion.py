"""How a plains zebra moves. Each gait: ground speed, stride time, share of it a foot stands (duty),
and when each foot comes down (LH left hind, and so on). Angles in radians, positive raises the nose."""
import math

import rig
import zebra

GAITS = {
    # four beats, lateral sequence: left hind, left fore, right hind, right fore
    "walk": {"speed": 1.3, "seconds": 1.0666667, "duty": 0.62, "at": {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75},
             "lift": (0.085, 0.075), "fold": (1.15, 0.75), "hoof": 0.45, "pastern": 0.55, "give": 0.0},
    # two beats, diagonal pairs
    "trot": {"speed": 3.5, "seconds": 0.6, "duty": 0.40, "at": {"LH": 0.0, "RF": 0.0, "RH": 0.5, "LF": 0.5},
             "lift": (0.15, 0.12), "fold": (1.55, 1.0), "hoof": 0.6, "pastern": 0.8, "give": 0.0},
    # transverse gallop: hind, hind, fore, fore, then all four off the ground
    "gallop": {"speed": 11.0, "seconds": 0.4333333, "duty": 0.21, "at": {"LH": 0.0, "RH": 0.11, "LF": 0.39, "RF": 0.53},
               "lift": (0.26, 0.20), "fold": (1.85, 1.15), "hoof": 0.9, "pastern": 1.0, "give": 0.0},
}
MID = {True: 0.525, False: -0.555}  # where under the body a fore and a hind foot work


def wave(t, cycles=1, at=0.0):
    return math.cos(2 * math.pi * (cycles * t - at))


def gait_body(name, t):
    if name == "walk":
        # the head nods twice a stride, lowest as each fore foot takes the weight
        return {"shift": (0.008 * wave(t, 1, 0.3), 0, -0.022 + 0.014 * wave(t, 2, 0.06)),
                "pitch": 0.012 * wave(t, 2, 0.3), "neck1": -0.22 - 0.075 * wave(t, 2, 0.34), "head": 0.07 + 0.04 * wave(t, 2, 0.40),
                "pelvis": 0.035 * wave(t, 2, 0.15), "tail": [0.10 * wave(t, 1, 0.1), 0.14 * wave(t, 1, 0.2), 0.18 * wave(t, 1, 0.3)]}
    if name == "trot":
        return {"shift": (0, 0, -0.030 - 0.028 * wave(t, 2, 0.40)), "pitch": 0.012 * wave(t, 2, 0.1),
                "neck1": -0.10 - 0.030 * wave(t, 2, 0.5), "head": 0.03, "tail_lift": 0.35,
                "ear_L": (0.0, -0.1), "ear_R": (0.0, -0.1),
                "tail": [0.08 * wave(t, 1), 0.12 * wave(t, 1, 0.15), 0.16 * wave(t, 1, 0.3)]}
    # gallop: the back gathers and stretches, the neck reaches and pumps
    return {"shift": (0, 0, -0.050 + 0.040 * wave(t, 1, 0.84)), "pitch": 0.085 * wave(t, 1, 0.10),
            "spine": 0.015 * wave(t, 1, 0.85), "chest": -0.03 * wave(t, 1, 0.85), "pelvis": 0.14 * wave(t, 1, 0.90),
            "neck1": -0.36 - 0.17 * wave(t, 1, 0.20), "neck2": -0.02, "head": 0.30 + 0.06 * wave(t, 1, 0.25),
            "tail_lift": 0.85 + 0.15 * wave(t, 1, 0.5), "ear_L": (0.0, -0.5), "ear_R": (0.0, -0.5),
            "tail": [0.05 * wave(t, 1), 0.07 * wave(t, 1, 0.15), 0.1 * wave(t, 1, 0.3)]}


def gait(name, t):
    g = GAITS[name]
    feet = {}
    travel = g["speed"] * g["seconds"] * g["duty"]
    for leg, at in g["at"].items():
        front = leg[1] == "F"
        k = 0 if front else 1
        feet[leg] = rig.step_cycle(t - at, g["duty"], travel, MID[front], g["lift"][k], g["fold"][k], g["hoof"], g["pastern"], zebra.FOOT, g["give"])
    return gait_body(name, t), feet


def standing(spread=None):
    rest = {"LF": (zebra.FRONT["sole"][1], 0, 0, 0, 0), "RF": (zebra.FRONT["sole"][1], 0, 0, 0, 0),
            "LH": (zebra.HIND["sole"][1], 0, 0, 0, 0), "RH": (zebra.HIND["sole"][1], 0, 0, 0, 0)}
    for leg, dy in (spread or {}).items():
        rest[leg] = (rest[leg][0] + dy, 0, 0, 0, 0)
    return rest


def bump(t, start, length):
    """0, up to 1 and back to 0 over part of the clip."""
    u = (t - start) % 1.0
    return math.sin(math.pi * u / length) ** 2 if u < length else 0.0


def blink(body, t, moments, seconds):
    """Both upper lids down and up again, about 0.2 s, at each moment (a share of the clip)."""
    shut = max(bump(t, at, 0.22 / seconds) for at in moments)
    body["turns"] = {"lid_L": zebra.lid_turn(-1, shut), "lid_R": zebra.lid_turn(1, shut)}


def idle(t):
    weight = wave(t, 1, 0.0)
    swish = bump(t, 0.10, 0.22) - bump(t, 0.60, 0.16)
    body = {"shift": (0.018 * weight, 0, -0.006 - 0.004 * wave(t, 3)), "neck1": -0.06 + 0.03 * wave(t, 1, 0.3),
            "head": 0.02 * wave(t, 2, 0.1), "look": 0.10 * bump(t, 0.3, 0.45),
            "tail": [0.45 * swish * math.sin(2 * math.pi * t * 7), 0.65 * swish * math.sin(2 * math.pi * t * 7 - 0.9),
                     0.8 * swish * math.sin(2 * math.pi * t * 7 - 1.8)],
            "ear_L": (0.55 * bump(t, 0.22, 0.09) + 0.35 * bump(t, 0.71, 0.08), -0.25 * bump(t, 0.5, 0.3)),
            "ear_R": (0.6 * bump(t, 0.46, 0.08), 0.0)}
    blink(body, t, (0.17, 0.63), 6.0)
    return body, standing()


def graze(t):
    """Head down, pulling and chewing, one foot stepping on and later back."""
    pull = wave(t, 7)
    body = {"shift": (0.010 * wave(t, 1, 0.2), 0, -0.035), "pitch": -0.085,
            "neck1": -1.485 + 0.02 * wave(t, 2), "neck2": -0.28, "head": 0.88 + 0.06 * pull,
            "jaw": 0.07 * (1 + wave(t, 24)), "look": 0.16 * math.sin(2 * math.pi * t),
            "tail": [0.2 * math.sin(2 * math.pi * t * 4) * bump(t, 0.55, 0.3), 0.3 * math.sin(2 * math.pi * t * 4 - 1) * bump(t, 0.55, 0.3),
                     0.4 * math.sin(2 * math.pi * t * 4 - 2) * bump(t, 0.55, 0.3)],
            "ear_L": (0.3 * bump(t, 0.2, 0.1), 0.2), "ear_R": (0.35 * bump(t, 0.66, 0.1), 0.2)}
    feet = standing({"LF": -0.12, "RF": 0.08})

    def step(leg, start, end, length=0.09):
        for begin, frm, to in ((start, 0.0, 1.0), (end, 1.0, 0.0)):
            u = (t - begin) % 1.0
            if u < length:
                s = u / length
                base = feet[leg][0]
                part = frm + (to - frm) * s * s * (3 - 2 * s)
                return (base + 0.22 * part, 0.07 * math.sin(math.pi * s), -0.3 * math.sin(math.pi * s),
                        -0.3 * math.sin(math.pi * s), 0.7 * math.sin(math.pi * s))
        stepped = (t - start) % 1.0 < (end - start) % 1.0
        base = feet[leg]
        return (base[0] + (0.22 if stepped else 0.0),) + base[1:]

    feet["LF"] = step("LF", 0.30, 0.82)
    blink(body, t, (0.24, 0.52, 0.88), 8.0)
    return body, feet


def alert(t):
    look = 0.45 * math.sin(2 * math.pi * t)
    body = {"shift": (0, 0, -0.004 * wave(t, 2)), "neck1": 0.20 + 0.015 * wave(t, 2), "neck2": 0.10, "head": -0.24,
            "look": look, "tail": [0.0, 0.05 * wave(t, 1), 0.1 * wave(t, 1, 0.2)],
            "ear_L": (-0.2 + 0.3 * bump(t, 0.4, 0.1), 0.18), "ear_R": (-0.2 + 0.3 * bump(t, 0.85, 0.1), 0.18)}
    blink(body, t, (0.56,), 5.0)
    return body, standing()


FLIGHT = ("gallop",)  # clips with a moment when no foot is down
MOST_UP = {}  # clips that may never have more than this many feet off the ground


# clip: (seconds, ground speed, pose)
def clips():
    out = {"idle": (6.0, 0.0, idle), "graze": (8.0, 0.0, graze), "alert": (5.0, 0.0, alert)}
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
