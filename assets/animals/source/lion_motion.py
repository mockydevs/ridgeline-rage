"""How a lion moves, for the lioness, the male and the cub. Gaits: ground speed, stride time, share of
it a foot stands (duty) and when each foot comes down. Angles in radians, positive raises the nose.

The walk is timed so that each hind paw comes down in the print of the fore paw before it."""
import math

import numpy as np

import build
import rig

animal = __import__(build.ARGS[0])
CAT = animal.CAT
K = CAT.k
FORE, HIND = CAT.front["sole"][1], CAT.hind["sole"][1]  # where under the body each pair works
FRONTS = ("LF", "RF")


def timed(seconds):
    return round(seconds * rig.FPS) / rig.FPS


def gaits():
    v = animal.SPEEDS
    walk = timed((FORE - HIND) / 0.75 / v["walk"])
    small = math.sqrt(K)  # a small animal steps quicker
    return {
        "walk": {"speed": v["walk"], "seconds": walk, "duty": 0.66, "at": {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75},
                 "lift": (0.085, 0.075), "fold": (1.55, 0.55), "hoof": 0.55, "pastern": 0.75},
        "trot": {"speed": v["trot"], "seconds": timed(0.6 * small), "duty": 0.42, "at": {"LH": 0.0, "RF": 0.0, "RH": 0.5, "LF": 0.5},
                 "lift": (0.13, 0.11), "fold": (1.75, 0.8), "hoof": 0.6, "pastern": 0.8},
        # a rotary gallop: hind, hind, the back stretched out in the air, fore, fore, then gathered
        "run": {"speed": v["run"], "seconds": timed(0.375 * small), "duty": 0.175, "at": {"LH": 0.0, "RH": 0.09, "RF": 0.45, "LF": 0.55},
                "lift": (0.24, 0.22), "fold": (2.0, 1.2), "hoof": 0.8, "pastern": 0.9},
        "stalk": {"speed": v["stalk"], "seconds": timed(1.7 * small), "duty": 0.76, "at": {"LH": 0.0, "LF": 0.22, "RH": 0.5, "RF": 0.72},
                  "lift": (0.07, 0.06), "fold": (1.3, 0.5), "hoof": 0.4, "pastern": 0.55}}


def wave(t, cycles=1, at=0.0):
    return math.cos(2 * math.pi * (cycles * t - at))


def bump(t, start, length):
    """0, up to 1 and back to 0 over part of the clip."""
    u = (t - start) % 1.0
    return math.sin(math.pi * u / length) ** 2 if u < length else 0.0


def hold(t, start, full, end, gone):
    """0 until start, eased up to 1 at full, held, eased down from end to gone."""
    def ease(u):
        u = min(1.0, max(0.0, u))
        return u * u * (3 - 2 * u)
    return ease((t - start) / (full - start)) * (1.0 - ease((t - end) / (gone - end)))


def turn_about(axis, angle):
    axis = np.array(axis, float) / np.linalg.norm(axis)
    x, y, z = axis
    cross = np.array(((0, -z, y), (z, 0, -x), (-y, x, 0)))
    return np.eye(3) + math.sin(angle) * cross + (1 - math.cos(angle)) * cross @ cross


def lids(shut):
    """Both eyes, 0 open to 1 shut."""
    _, look = CAT.eye()
    out = {}
    for mark, side in (("_L", -1), ("_R", 1)):
        way = look * (side, 1, 1)
        across = np.cross(way, (0, 0, 1))
        out["lid" + mark] = turn_about(across, -2.75 * shut)
    return out


def align(a, b):
    """The shortest turn taking direction a to direction b."""
    a = np.array(a, float) / np.linalg.norm(a)
    b = np.array(b, float) / np.linalg.norm(b)
    axis = np.cross(a, b)
    s = np.linalg.norm(axis)
    if s < 1e-6:
        return np.eye(3)
    return turn_about(axis, math.atan2(s, float(a @ b)))


def laid_tail(base_z, headings, sway=0.0):
    """The tail let down from a rump base_z high and laid along the ground. headings: for each bone,
    how far it turns from straight back toward the animal's right."""
    out, z = [], base_z
    rest = np.array(CAT.tail)
    for i in range(4):
        way = rest[i + 1] - rest[i]
        length = np.linalg.norm(way)
        fall = math.asin(max(-0.2, min(0.93, (z - 0.062 * K) / length)))
        yaw = headings[i] + sway * (i / 3.0) ** 2
        target = (math.sin(yaw) * math.cos(fall), -math.cos(yaw) * math.cos(fall), -math.sin(fall))
        out.append(align(way, target))
        z -= length * math.sin(fall)
    return out


# ---- gaits -------------------------------------------------------------------------------------

def blades(t, g, rise):
    """The shoulder blades stand up over the back as each fore leg takes the weight."""
    out = {}
    for leg in FRONTS:
        u = (t - g["at"][leg]) % 1.0
        out[leg] = rise * K * math.sin(math.pi * u / g["duty"]) if u < g["duty"] else -0.3 * rise * K * math.sin(math.pi * (u - g["duty"]) / (1 - g["duty"]))
    return out


def gait_body(name, t, g):
    if name == "walk":
        return {"shift": (0.012 * K * wave(t, 1, 0.3), 0, K * (-0.030 + 0.010 * wave(t, 2, 0.08))),
                "pitch": 0.008 * wave(t, 2, 0.3), "neck1": -0.34 - 0.025 * wave(t, 2, 0.34), "neck2": -0.04,
                "head": 0.34 + 0.02 * wave(t, 2, 0.45), "pelvis": 0.025 * wave(t, 2, 0.15), "lift": blades(t, g, 0.078),
                "tail_lift": 0.10, "tail": [0.10 * wave(t, 1, 0.1), 0.16 * wave(t, 1, 0.22), 0.22 * wave(t, 1, 0.34)]}
    if name == "trot":
        return {"shift": (0, 0, K * (-0.045 - 0.022 * wave(t, 2, 0.42))), "pitch": 0.012 * wave(t, 2, 0.1),
                "neck1": -0.22 - 0.02 * wave(t, 2, 0.5), "head": 0.20, "lift": blades(t, g, 0.030),
                "tail_lift": 0.45, "tail": [0.07 * wave(t, 1), 0.11 * wave(t, 1, 0.15), 0.15 * wave(t, 1, 0.3)]}
    if name == "stalk":
        return {"shift": (0.008 * K * wave(t, 1, 0.3), 0, K * (-0.215 + 0.006 * wave(t, 2, 0.1))),
                "neck1": -0.50, "neck2": -0.08, "head": 0.56, "lift": blades(t, g, 0.085),
                "ear_L": (-0.1, 0.1), "ear_R": (-0.1, 0.1), "tail_lift": 0.05,
                "tail": [0.03 * wave(t, 1), 0.05 * wave(t, 1, 0.2), 0.25 * wave(t, 2, 0.3)]}
    # run: the back arches as the hind feet come under, and stretches out as they push away
    gather = wave(t, 1, 0.86)
    return {"shift": (0, 0, K * (-0.085 + 0.045 * wave(t, 1, 0.78))), "pitch": 0.05 * wave(t, 1, 0.22),
            "spine": 0.04 * gather, "chest": -0.04 - 0.13 * gather, "pelvis": 0.07 + 0.34 * gather,
            "neck1": -0.30 + 0.10 * gather, "head": 0.30 - 0.06 * gather, "lift": blades(t, g, 0.045),
            "ear_L": (0.2, -0.45), "ear_R": (0.2, -0.45), "tail_lift": 0.60 + 0.30 * gather,
            "tail": [0.04 * wave(t, 1), 0.06 * wave(t, 1, 0.15), 0.08 * wave(t, 1, 0.3)]}


def gait(name, t):
    g = gaits()[name]
    feet = {}
    travel = g["speed"] * g["seconds"] * g["duty"]
    for leg, at in g["at"].items():
        front = leg[1] == "F"
        k = 0 if front else 1
        feet[leg] = rig.step_cycle(t - at, g["duty"], travel, FORE if front else HIND, g["lift"][k] * K, g["fold"][k],
                                   g["hoof"], g["pastern"], animal.FOOT)
    return gait_body(name, t, g), feet


# ---- standing ----------------------------------------------------------------------------------

def standing(spread=None):
    rest = {leg: (FORE if leg[1] == "F" else HIND, 0, 0, 0, 0) for leg in rig.LEGS}
    for leg, dy in (spread or {}).items():
        rest[leg] = (rest[leg][0] + dy * K, 0, 0, 0, 0)
    return rest


def idle(t):
    weight = wave(t, 1, 0.0)
    breath = wave(t, 3)
    swish = bump(t, 0.12, 0.30) + bump(t, 0.62, 0.22)
    body = {"shift": (0.014 * K * weight, 0, K * (-0.012 - 0.004 * breath)), "neck1": -0.14 + 0.03 * wave(t, 1, 0.3),
            "head": 0.12 + 0.02 * wave(t, 2, 0.1), "look": 0.28 * (bump(t, 0.28, 0.40) - 0.6 * bump(t, 0.75, 0.2)),
            "tail": [0.25 * swish * math.sin(2 * math.pi * t * 5), 0.40 * swish * math.sin(2 * math.pi * t * 5 - 0.9),
                     0.70 * swish * math.sin(2 * math.pi * t * 5 - 1.8)],
            "ear_L": (0.5 * bump(t, 0.22, 0.08) + 0.3 * bump(t, 0.71, 0.07), -0.2 * bump(t, 0.5, 0.3)),
            "ear_R": (0.55 * bump(t, 0.46, 0.07), 0.0), "turns": lids(bump(t, 0.36, 0.035) + bump(t, 0.83, 0.035))}
    return body, standing()


def alert(t):
    body = {"shift": (0, 0, K * (-0.005 - 0.003 * wave(t, 4))), "neck1": 0.34 + 0.012 * wave(t, 2), "neck2": 0.12, "head": -0.36,
            "look": 0.34 * math.sin(2 * math.pi * t), "tail_lift": 0.08,
            "tail": [0.0, 0.05 * wave(t, 1), 0.30 * wave(t, 3) * bump(t, 0.3, 0.5)],
            "ear_L": (-0.18 + 0.25 * bump(t, 0.4, 0.1), 0.15), "ear_R": (-0.18 + 0.25 * bump(t, 0.85, 0.1), 0.15),
            "turns": lids(bump(t, 0.57, 0.035))}
    return body, standing()


def roar(t):
    """The head comes forward and the chest works: one long call, then shorter grunts."""
    call = hold(t, 0.08, 0.17, 0.34, 0.44)
    grunts = sum(bump(t, s, 0.075) for s in (0.47, 0.57, 0.66, 0.745, 0.825))
    voice = call + 0.62 * grunts
    brace = hold(t, 0.02, 0.14, 0.84, 0.98)
    body = {"shift": (0, 0, K * (-0.012 - 0.050 * brace + 0.012 * voice)), "pitch": 0.018 * brace,
            "neck1": -0.14 - 0.02 * brace + 0.04 * call, "neck2": -0.02, "head": 0.12 + 0.18 * brace + 0.10 * voice,
            "jaw": 0.62 * voice + 0.012 * math.sin(2 * math.pi * t * 90) * call,
            "ear_L": (0.25 * brace, -0.35 * voice), "ear_R": (0.25 * brace, -0.35 * voice),
            "turns": lids(0.45 * voice), "tail": [0.0, 0.10 * wave(t, 2), 0.2 * wave(t, 2, 0.2)]}
    return body, standing()


def drink(t):
    """Crouched at the water, lapping."""
    lap = wave(t, 14)
    body = {"shift": (0, 0, K * -0.19), "pitch": -0.10, "neck1": -1.28 + 0.012 * lap, "neck2": -0.34, "head": 0.98 + 0.03 * lap,
            "girdle": {"LF": 0.10, "RF": 0.10},
            "jaw": 0.10 + 0.09 * lap, "ear_L": (0.0, -0.1 + 0.3 * bump(t, 0.3, 0.1)), "ear_R": (0.0, -0.1 + 0.3 * bump(t, 0.7, 0.1)),
            "tail": [0.10 * wave(t, 1), 0.16 * wave(t, 1, 0.2), 0.22 * wave(t, 1, 0.4)], "turns": lids(0.35),
            "splay": {"LF": 0.06, "RF": 0.06}}
    return body, standing({"LF": 0.06, "RF": 0.0})


# ---- down on the ground ------------------------------------------------------------------------

# The poses below are for a lioness's measures; the male and the cub scale them.

def foot(y, z=0.0, hoof=0.0, pastern=0.0, fold=0.0):
    return (y * K, z * K, hoof, pastern, fold)


def lying_pose(t, breaths=3, low=None):
    breath = wave(t, breaths)
    drop = (low if low is not None else animal.LOW) * K
    body = {"shift": (0, 0, -drop - 0.004 * K * breath), "pitch": 0.015, "pelvis": 0.06, "chest": 0.006 * breath,
            "neck1": 0.10, "neck2": 0.05, "head": -0.10,
            "girdle": {"LF": 0.12, "RF": 0.12}, "lift": {"LF": 0.012 * K, "RF": 0.012 * K},
            "splay": {"LH": 0.30, "RH": 0.16 + getattr(animal, "RUMP", 0.0), "LF": 0.03, "RF": 0.03}}
    feet = {"LF": foot(0.80), "RF": foot(0.76), "LH": foot(-0.31, 0.0, 0, 0, 1.55), "RH": foot(-0.36, 0.0, 0, 0, 1.73)}
    return body, feet


def lie(t):
    body, feet = lying_pose(t, 4)
    flick = bump(t, 0.15, 0.2) + bump(t, 0.68, 0.14)
    body["look"] = 0.34 * (bump(t, 0.22, 0.36) - bump(t, 0.64, 0.30))
    body["head"] += 0.03 * wave(t, 2, 0.2)
    body["tail_world"] = laid_tail((0.84 - animal.LOW - 0.04) * K, (0.15, 0.9, 1.65, 2.2), 0.8 * flick * math.sin(2 * math.pi * t * 6))
    body["ear_L"] = (0.5 * bump(t, 0.31, 0.06), 0.0)
    body["ear_R"] = (0.5 * bump(t, 0.52, 0.06) + 0.4 * bump(t, 0.9, 0.06), 0.0)
    body["turns"] = lids(0.18 + 0.82 * (bump(t, 0.44, 0.04) + hold(t, 0.76, 0.80, 0.86, 0.90)))
    return body, feet


def yawn(t):
    """Lying: the head tips back, the mouth gapes, the eyes screw shut, then the lips are licked."""
    body, feet = lying_pose(t, 2)
    wide = hold(t, 0.12, 0.34, 0.54, 0.68)
    lick = bump(t, 0.76, 0.14)
    body["head"] += 0.36 * wide - 0.05 * lick
    body["neck1"] += 0.10 * wide
    body["jaw"] = 0.92 * wide + 0.16 * lick
    body["ear_L"] = body["ear_R"] = (0.45 * wide, -0.45 * wide)
    body["turns"] = lids(min(1.0, 0.18 + 1.3 * wide))
    body["tail_world"] = laid_tail((0.84 - animal.LOW - 0.04) * K, (0.15, 0.9, 1.65, 2.2))
    return body, feet


def sit(t):
    breath = wave(t, 3)
    body = {"shift": (0, -0.02 * K, -animal.SIT * K - 0.003 * K * breath), "pitch": 0.50, "chest": 0.004 * breath, "pelvis": 0.04,
            "neck1": -0.34, "neck2": -0.04, "head": -0.10 + 0.02 * wave(t, 2, 0.3),
            "look": 0.40 * (bump(t, 0.12, 0.34) - bump(t, 0.56, 0.34)),
            "splay": {"LH": 0.22, "RH": 0.22},
            "tail_world": laid_tail(0.20 * K, (0.2, 1.0, 1.9, 2.5), 0.6 * bump(t, 0.4, 0.3) * math.sin(2 * math.pi * t * 5)),
            "ear_L": (0.4 * bump(t, 0.3, 0.06), 0.0), "ear_R": (0.4 * bump(t, 0.8, 0.06), 0.0),
            "turns": lids(bump(t, 0.46, 0.04) + bump(t, 0.93, 0.04))}
    feet = {"LF": foot(0.43), "RF": foot(0.41), "LH": foot(-0.27, 0.0, 0, 0, 1.45), "RH": foot(-0.29, 0.0, 0, 0, 1.48)}
    return body, feet


def sleep(t):
    """Flat on the right side, the legs stretched out loose."""
    breath = wave(t, 2)
    twitch = bump(t, 0.56, 0.08)
    body = {"roll": 1.50, "drop": (animal.SLEEP - 0.003) * K + 0.004 * K * breath, "chest": 0.012 * breath, "pitch": 0.0,
            "prop": getattr(animal, "PROP", 0.0),
            "neck1": -0.06, "neck2": -0.02, "head": -0.04 + 0.01 * breath, "look": -0.26 - 3.6 * getattr(animal, "PROP", 0.0),
            "splay": {"LF": -0.22, "LH": -0.26, "RF": -0.07, "RH": -0.05},
            "ear_L": (0.4 * bump(t, 0.3, 0.05), 0.0), "turns": lids(1.0),
            "tail_world": laid_tail((0.84 - animal.SLEEP) * K, (-0.1, -0.15, -0.3, -0.5), 0.5 * twitch * math.sin(2 * math.pi * t * 9))}
    feet = {"LF": foot(0.66, 0.16, -0.5, -0.4, 0.45), "RF": foot(0.58, 0.07 + 0.015 * twitch, -0.4, -0.3, 0.3),
            "LH": foot(-0.30, 0.10, -0.4, -0.3, 0.55), "RH": foot(-0.42, 0.04, -0.3, -0.2, 0.35)}
    return body, feet


FLIGHT = ("run",)  # clips with a moment when no foot is down
MOST_UP = {}
# slow clips are keyed thirty times a second
KEY_EVERY = {name: 5 for name in ("idle", "alert", "lie", "sleep", "sit", "yawn", "roar", "drink")}
KEY_EVERY.update({"walk": 2, "stalk": 3, "trot": 1, "run": 1})
STILL = {"idle": (8.0, idle), "alert": (5.0, alert), "lie": (10.0, lie), "sleep": (8.0, sleep), "sit": (8.0, sit),
         "yawn": (5.0, yawn), "roar": (7.0, roar), "drink": (4.0, drink)}


# clip: (seconds, ground speed, pose)
def clips():
    out = {name: (seconds, 0.0, pose) for name, (seconds, pose) in STILL.items()}
    for name, g in gaits().items():
        out[name] = (g["seconds"], g["speed"], lambda t, n=name: gait(n, t))
    return out


def stance(name):
    """For each foot, when it comes down and for what share of the clip it stands."""
    g = gaits()
    if name in g:
        return {leg: [at, g[name]["duty"]] for leg, at in g[name]["at"].items()}
    if name == "sleep":
        return {}
    return {leg: [0.0, 1.0] for leg in rig.LEGS}
