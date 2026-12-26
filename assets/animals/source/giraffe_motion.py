"""How a giraffe moves. Each gait: ground speed, stride time, share of it a foot stands (duty), and when
each foot comes down (LH left hind, and so on). Angles in radians, positive raises the nose."""
import math

import giraffe
import rig

GAITS = {
    # pacing-like: the two legs of one side swing nearly together, then the other side's
    "walk": {"speed": 1.6, "seconds": 1.9, "duty": 0.60, "at": {"LH": 0.0, "LF": 0.11, "RH": 0.5, "RF": 0.61},
             "lift": (0.20, 0.16), "fold": (1.05, 0.70), "hoof": 0.55, "pastern": 0.55, "give": 0.0},
    # the same walk hurried: a giraffe has no trot
    "trot": {"speed": 3.2, "seconds": 1.25, "duty": 0.46, "at": {"LH": 0.0, "LF": 0.09, "RH": 0.5, "RF": 0.59},
             "lift": (0.30, 0.24), "fold": (1.35, 0.90), "hoof": 0.7, "pastern": 0.7, "give": 0.0},
    # the rocking canter: hind, hind, then fore, fore
    "gallop": {"speed": 12.0, "seconds": 0.70, "duty": 0.15, "at": {"LH": 0.0, "RH": 0.08, "LF": 0.42, "RF": 0.56},
               "lift": (0.55, 0.42), "fold": (1.80, 1.15), "hoof": 0.9, "pastern": 1.0, "give": 0.0},
}
# where under the body a fore and a hind foot work; at a gallop the hind feet reach far forward
MID = {"walk": (0.43, -0.76), "trot": (0.43, -0.76), "gallop": (0.42, -0.58)}


def wave(t, cycles=1, at=0.0):
    return math.cos(2 * math.pi * (cycles * t - at))


def gait_body(name, t):
    if name == "walk":
        # the neck swings forward and back once a step, so twice a stride
        swing = wave(t, 2, 0.30)
        return {"shift": (0.035 * wave(t, 1, 0.86), 0, -0.095 + 0.014 * wave(t, 2, 0.05)),
                "pitch": 0.010 * wave(t, 2, 0.30), "neck1": -0.10 - 0.085 * swing, "neck2": 0.025 + 0.045 * swing,
                "head": 0.07 + 0.045 * wave(t, 2, 0.42), "pelvis": 0.025 * wave(t, 2, 0.10),
                "ear_L": (0.12 * wave(t, 1, 0.2), 0.0), "ear_R": (0.12 * wave(t, 1, 0.7), 0.0),
                "tail": [0.07 * wave(t, 1, 0.15), 0.12 * wave(t, 1, 0.28), 0.18 * wave(t, 1, 0.40)]}
    if name == "trot":
        swing = wave(t, 2, 0.30)
        return {"shift": (0.040 * wave(t, 1, 0.86), 0, -0.130 + 0.030 * wave(t, 2, 0.05)),
                "pitch": 0.018 * wave(t, 2, 0.30), "neck1": -0.20 - 0.11 * swing, "neck2": 0.04 + 0.06 * swing,
                "head": 0.14, "tail_lift": 0.35, "ear_L": (0.0, -0.2), "ear_R": (0.0, -0.2),
                "tail": [0.10 * wave(t, 1, 0.15), 0.14 * wave(t, 1, 0.28), 0.20 * wave(t, 1, 0.40)]}
    # gallop: the body rocks, the long neck pumps against it, the tail curls up over the rump
    return {"shift": (0, 0, -0.220 + 0.075 * wave(t, 1, 0.85)), "pitch": 0.075 * wave(t, 1, 0.28),
            "spine": 0.012 * wave(t, 1, 0.85), "chest": -0.02 * wave(t, 1, 0.85), "pelvis": 0.10 * wave(t, 1, 0.92),
            "neck1": -0.26 - 0.20 * wave(t, 1, 0.62), "neck2": 0.05 + 0.07 * wave(t, 1, 0.62),
            "head": 0.22 + 0.10 * wave(t, 1, 0.70), "tail_lift": 1.45 + 0.20 * wave(t, 1, 0.5),
            "ear_L": (0.0, -0.45), "ear_R": (0.0, -0.45), "splay": {"LH": 0.075, "RH": 0.075},
            "tail": [0.05 * wave(t, 1), 0.08 * wave(t, 1, 0.15), 0.12 * wave(t, 1, 0.3)]}


def gait(name, t):
    g = GAITS[name]
    feet = {}
    travel = g["speed"] * g["seconds"] * g["duty"]
    for leg, at in g["at"].items():
        k = 0 if leg[1] == "F" else 1
        feet[leg] = rig.step_cycle(t - at, g["duty"], travel, MID[name][k], g["lift"][k], g["fold"][k], g["hoof"], g["pastern"],
                                   giraffe.FOOT, g["give"])
    return gait_body(name, t), feet


def standing():
    return {leg: (giraffe.LIMBS[leg[1]]["joints"]["sole"][1], 0, 0, 0, 0) for leg in rig.LEGS}


def bump(t, start, length):
    """0, up to 1 and back to 0 over part of the clip."""
    u = (t - start) % 1.0
    return math.sin(math.pi * u / length) ** 2 if u < length else 0.0


def blink(body, t, moments, seconds):
    shut = max(bump(t, at, 0.26 / seconds) for at in moments)
    body["turns"] = {"lid_L": giraffe.lid_turn(-1, shut), "lid_R": giraffe.lid_turn(1, shut)}


def idle(t):
    swish = bump(t, 0.12, 0.22) - bump(t, 0.63, 0.16)
    look = 0.22 * bump(t, 0.28, 0.40) - 0.14 * bump(t, 0.74, 0.22)
    body = {"shift": (0.030 * wave(t, 1), 0, -0.012 - 0.005 * wave(t, 3)), "neck1": -0.035 + 0.025 * wave(t, 1, 0.3),
            "neck2": 0.015 * wave(t, 1, 0.45), "head": 0.025 * wave(t, 2, 0.1), "look": look,
            # chewing the cud
            "jaw": 0.035 * (1 - wave(t, 11)) * (1 - bump(t, 0.45, 0.15)),
            "tail": [0.30 * swish * math.sin(2 * math.pi * t * 9), 0.45 * swish * math.sin(2 * math.pi * t * 9 - 0.9),
                     0.60 * swish * math.sin(2 * math.pi * t * 9 - 1.8)],
            "ear_L": (0.55 * bump(t, 0.22, 0.07) + 0.35 * bump(t, 0.71, 0.06), -0.25 * bump(t, 0.5, 0.3)),
            "ear_R": (0.6 * bump(t, 0.47, 0.06), 0.0)}
    blink(body, t, (0.15, 0.58, 0.81), 8.0)
    return body, standing()


def graze(t):
    """Browsing: the neck reaches out and up to the leaves, the head tips up to take them, then chews."""
    reach = 0.5 - 0.5 * wave(t, 2)
    tug = bump(t, 0.20, 0.06) + bump(t, 0.33, 0.06) + bump(t, 0.68, 0.06) + bump(t, 0.83, 0.06)
    body = {"shift": (0.020 * wave(t, 1, 0.2), 0, -0.012),
            "neck1": -0.24 - 0.16 * reach + 0.17 * math.sin(2 * math.pi * t), "neck2": -0.03 + 0.10 * math.sin(2 * math.pi * t),
            "head": 0.34 + 0.30 * reach - 0.20 * tug, "look": 0.26 * math.sin(2 * math.pi * t + 1.0),
            "jaw": 0.075 * (1 - wave(t, 19)),
            "tail": [0.25 * math.sin(2 * math.pi * t * 6) * bump(t, 0.55, 0.3), 0.35 * math.sin(2 * math.pi * t * 6 - 1) * bump(t, 0.55, 0.3),
                     0.45 * math.sin(2 * math.pi * t * 6 - 2) * bump(t, 0.55, 0.3)],
            "ear_L": (0.3 * bump(t, 0.2, 0.08), 0.15), "ear_R": (0.35 * bump(t, 0.66, 0.08), 0.15)}
    blink(body, t, (0.24, 0.52, 0.90), 10.0)
    return body, standing()


def alert(t):
    look = 0.38 * math.sin(2 * math.pi * t)
    body = {"shift": (0, 0, -0.006 - 0.003 * wave(t, 2)), "neck1": 0.11 + 0.012 * wave(t, 2), "neck2": 0.05,
            "head": -0.13, "look": look, "tail": [0.0, 0.05 * wave(t, 1), 0.1 * wave(t, 1, 0.2)],
            "ear_L": (-0.25 + 0.3 * bump(t, 0.4, 0.1), 0.15), "ear_R": (-0.25 + 0.3 * bump(t, 0.85, 0.1), 0.15)}
    blink(body, t, (0.56,), 6.0)
    return body, standing()


FLIGHT = ("gallop",)  # clips with a moment when no foot is down
MOST_UP = {"walk": 2}


# clip: (seconds, ground speed, pose)
def clips():
    out = {"idle": (8.0, 0.0, idle), "graze": (10.0, 0.0, graze), "alert": (6.0, 0.0, alert)}
    for name, g in GAITS.items():
        out[name] = (g["seconds"], g["speed"], lambda t, n=name: gait(n, t))
    return out


def stance(name):
    """For each foot, when it comes down and for what share of the clip it stands."""
    if name in GAITS:
        return {leg: [at, GAITS[name]["duty"]] for leg, at in GAITS[name]["at"].items()}
    return {leg: [0.0, 1.0] for leg in rig.LEGS}
