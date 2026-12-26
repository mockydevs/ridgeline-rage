"""How a warthog moves: short quick steps, down on its front wrists to graze, and a flat-out run with
the tail straight up. For the hunt: a stumble when hit, a fall onto its side and lying still. Each
gait: ground speed, stride time, share of it a foot stands (duty), and when each foot comes down (LH
left hind, and so on). Angles in radians, positive raises the nose."""
import math

import rig
import warthog

GAITS = {
    # four beats, lateral sequence: left hind, left fore, right hind, right fore
    "walk": {"speed": 1.0, "seconds": 0.6666667, "duty": 0.60, "at": {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75},
             "lift": (0.050, 0.042), "fold": (1.10, 0.60), "hoof": 0.45, "pastern": 0.50, "give": 0.0},
    # two beats, diagonal pairs
    "trot": {"speed": 3.0, "seconds": 0.3666667, "duty": 0.34, "at": {"LH": 0.0, "RF": 0.0, "RH": 0.5, "LF": 0.5},
             "lift": (0.075, 0.062), "fold": (1.40, 0.85), "hoof": 0.55, "pastern": 0.65, "give": 0.0},
    # gallop: hind, hind, fore, fore, then all four off the ground
    "flee": {"speed": 11.0, "seconds": 0.25, "duty": 0.14, "at": {"LH": 0.0, "RH": 0.10, "LF": 0.45, "RF": 0.58},
             "lift": (0.115, 0.095), "fold": (1.60, 1.00), "hoof": 0.8, "pastern": 0.85, "give": 0.0},
}
MID = {True: warthog.FRONT["sole"][1] - 0.01, False: warthog.HIND["sole"][1] - 0.005}
KEY_EVERY = {"idle": 4, "graze": 4, "alert": 3, "walk": 2, "dead": 60}
TAIL_UP = (2.60, 3.00, 3.10)  # how far each tail bone is turned from hanging to stand straight up


def wave(t, cycles=1, at=0.0):
    return math.cos(2 * math.pi * (cycles * t - at))


def smooth(a, b, x):
    u = min(1.0, max(0.0, (x - a) / (b - a)))
    return u * u * (3 - 2 * u)


def tail_up(sway=0.0):
    return [rig.rot_x(-a) @ rig.rot_y(sway * (i + 1)) for i, a in enumerate(TAIL_UP)]


def gait_body(name, t):
    if name == "walk":
        return {"shift": (0.012 * wave(t, 1, 0.45), 0, -0.012 + 0.007 * wave(t, 2, 0.08)),
                "pitch": 0.012 * wave(t, 2, 0.3), "spine": 0.008 * wave(t, 2, 0.6),
                "neck1": -0.06 - 0.045 * wave(t, 2, 0.34), "head": 0.03 + 0.030 * wave(t, 2, 0.42),
                "look": 0.04 * wave(t, 1, 0.3), "pelvis": 0.030 * wave(t, 2, 0.15),
                "ear_L": (0.06 * wave(t, 2, 0.1), 0.08 * wave(t, 2, 0.45)), "ear_R": (0.06 * wave(t, 2, 0.6), 0.08 * wave(t, 2, 0.95)),
                "tail": [0.16 * wave(t, 1, 0.1), 0.22 * wave(t, 1, 0.2), 0.28 * wave(t, 1, 0.3)]}
    if name == "trot":
        # the tail goes up as soon as it hurries
        return {"shift": (0.005 * wave(t, 1, 0.2), 0, -0.020 - 0.014 * wave(t, 2, 0.40)), "pitch": 0.014 * wave(t, 2, 0.1),
                "neck1": 0.02 - 0.03 * wave(t, 2, 0.55), "head": 0.04 + 0.02 * wave(t, 2, 0.7),
                "ear_L": (0.0, 0.10 * wave(t, 2, 0.6)), "ear_R": (0.0, 0.10 * wave(t, 2, 0.6)),
                "tail_world": tail_up(0.03 * wave(t, 2, 0.2))}
    # flat out: level and low, the back gathering and stretching, the head held forward
    return {"shift": (0, 0, -0.038 + 0.024 * wave(t, 1, 0.86)), "pitch": 0.075 * wave(t, 1, 0.12),
            "spine": 0.012 * wave(t, 1, 0.85), "chest": -0.020 * wave(t, 1, 0.85), "pelvis": 0.12 * wave(t, 1, 0.92),
            "neck1": -0.02 - 0.06 * wave(t, 1, 0.20), "neck2": 0.02, "head": 0.06 - 0.04 * wave(t, 1, 0.20),
            "ear_L": (-0.20, -0.45), "ear_R": (-0.20, -0.45), "tail_world": tail_up(0.03 * wave(t, 1, 0.3))}


def gait(name, t):
    g = GAITS[name]
    feet = {}
    travel = g["speed"] * g["seconds"] * g["duty"]
    for leg, at in g["at"].items():
        front = leg[1] == "F"
        k = 0 if front else 1
        feet[leg] = rig.step_cycle(t - at, g["duty"], travel, MID[front], g["lift"][k], g["fold"][k], g["hoof"], g["pastern"],
                                   warthog.FOOT, g["give"])
    return gait_body(name, t), feet


def standing():
    return {leg: (warthog.FRONT["sole"][1] if leg[1] == "F" else warthog.HIND["sole"][1], 0, 0, 0, 0) for leg in rig.LEGS}


def bump(t, start, length):
    """0, up to 1 and back to 0 over part of the clip."""
    u = (t - start) % 1.0
    return math.sin(math.pi * u / length) ** 2 if u < length else 0.0


def lids(body, shut):
    body["turns"] = {"lid_L": warthog.lid_turn(-1, shut), "lid_R": warthog.lid_turn(1, shut)}


def blink(body, t, moments, seconds):
    lids(body, max(bump(t, at, 0.24 / seconds) for at in moments))


def swishing(t, start, length, turns):
    s = bump(t, start, length)
    return [0.45 * s * math.sin(2 * math.pi * t * turns), 0.70 * s * math.sin(2 * math.pi * t * turns - 0.9),
            0.95 * s * math.sin(2 * math.pi * t * turns - 1.8)]


def idle(t):
    """Standing: snout working, ears flicking off flies, the head swinging, a swish of the tail."""
    first, second = swishing(t, 0.10, 0.22, 10), swishing(t, 0.60, 0.18, 10)
    body = {"shift": (0.008 * wave(t, 1), 0, -0.004 - 0.003 * wave(t, 3)),
            "neck1": -0.05 + 0.05 * wave(t, 1, 0.3) - 0.14 * bump(t, 0.34, 0.22),
            "head": 0.02 + 0.015 * wave(t, 3, 0.1) + 0.030 * bump(t, 0.36, 0.18) * math.sin(2 * math.pi * t * 14),
            "jaw": 0.06 * (0.5 - 0.5 * wave(t, 12)) * bump(t, 0.62, 0.25),
            "look": 0.22 * math.sin(2 * math.pi * t) * (0.6 + 0.4 * wave(t, 1, 0.25)),
            "tail": [a + b for a, b in zip(first, second)],
            "ear_L": (0.55 * bump(t, 0.20, 0.07) + 0.45 * bump(t, 0.27, 0.06), 0.35 * bump(t, 0.20, 0.13) - 0.15 * bump(t, 0.6, 0.3)),
            "ear_R": (0.60 * bump(t, 0.48, 0.06) + 0.35 * bump(t, 0.80, 0.07), 0.30 * bump(t, 0.48, 0.06))}
    blink(body, t, (0.15, 0.53, 0.86), 8.0)
    return body, standing()


# a front foot folded back under the animal as it kneels on its wrist: (y, z, hoof, pastern, fold)
KNEEL = (0.020, 0.045, -2.10, -2.05, 2.10)


def graze(t):
    """Down on its front wrists, as warthogs do, the rump left standing, rooting with the snout."""
    pull = wave(t, 7)
    body = {"shift": (0.004 * wave(t, 1, 0.2), 0.0, -0.095), "pitch": -0.27,
            "pelvis": 0.05, "neck1": -0.045 + 0.02 * wave(t, 2), "neck2": -0.06, "head": 0.16 + 0.055 * pull,
            "jaw": 0.05 * (1 + wave(t, 18)), "look": 0.20 * math.sin(2 * math.pi * t),
            "tail": swishing(t, 0.55, 0.25, 9),
            "ear_L": (0.4 * bump(t, 0.2, 0.08), 0.10), "ear_R": (0.45 * bump(t, 0.66, 0.08), 0.10)}
    feet = standing()
    feet["LF"] = feet["RF"] = KNEEL
    blink(body, t, (0.24, 0.52, 0.88), 9.0)
    return body, feet


def alert(t):
    """Head up and dead still, ears forward, the tail half raised."""
    body = {"shift": (0, 0, -0.002 * wave(t, 1)), "neck1": 0.30 + 0.008 * wave(t, 1), "neck2": 0.10, "head": 0.06,
            "look": 0.10 * math.sin(2 * math.pi * t), "tail_lift": 0.30, "tail": [0.0, 0.06 * wave(t, 1), 0.1 * wave(t, 1, 0.2)],
            "ear_L": (0.25 * bump(t, 0.35, 0.12), 0.30), "ear_R": (0.25 * bump(t, 0.75, 0.12), 0.30)}
    blink(body, t, (0.55,), 2.0)
    return body, standing()


def hit(t):
    """Struck at full run: it pitches onto its nose and lurches, and catches itself two strides on."""
    body, feet = gait("flee", (2.0 * t) % 1.0)
    e = math.sin(math.pi * min(1.0, t * 1.25)) ** 2 if t < 0.8 else 0.0
    w = math.sin(math.pi * min(1.0, t * 1.1))  ** 2 * math.sin(2 * math.pi * t * 1.5) if t < 0.9 else 0.0
    body["shift"] = (0.02 * w, 0, body["shift"][2] - 0.065 * e)
    body["pitch"] += -0.20 * e
    body["pelvis"] += 0.10 * e
    body["neck1"] += -0.12 * e
    body["head"] += -0.02 * e
    body["jaw"] = 0.20 * e
    body["roll"], body["drop"] = 0.11 * w, -0.016 * abs(w)
    body["ear_L"] = body["ear_R"] = (-0.20, -0.45 - 0.2 * e)
    lids(body, 0.7 * e)
    return body, feet


# lying on its left side, the legs loose, the upper ones sagging toward the ground
DEAD_ROLL, DEAD_DROP = -1.50, 0.298
DEAD_FEET = {"LF": (0.300, 0.050, -0.35, -0.45, 0.30), "RF": (0.235, 0.070, -0.55, -0.60, 0.55),
             "LH": (-0.440, 0.050, -0.30, -0.35, 0.20), "RH": (-0.375, 0.065, -0.45, -0.50, 0.40)}
DEAD_SPLAY = {"LF": 0.035, "LH": 0.035, "RF": -0.45, "RH": -0.47}
DEAD_TAIL = 0.135  # how far the limp tail bends toward the ground, each bone


def fall(t):
    """From the run: the forehand buckles, it ploughs on and rolls over onto its side, and lies."""
    body, feet = gait("flee", (1.2 / 0.25 * t) % 1.0 if t < 0.2 else 0.96)
    give = smooth(0.0, 0.30, t)  # the legs stop running
    over = smooth(0.16, 0.66, t)  # rolls over
    down = smooth(0.28, 0.68, t) ** 1.3
    lie = smooth(0.45, 0.92, t)  # everything slackens
    nose = math.sin(math.pi * min(1.0, t / 0.55)) ** 2  # down on its nose on the way
    thud = math.sin(math.pi * min(1.0, max(0.0, (t - 0.64) / 0.20))) ** 2

    def to(key, value, share):
        body[key] = body.get(key, 0.0) * (1 - share) + value * share

    body["shift"] = tuple(a * (1 - give) + b * give for a, b in zip(body["shift"], (0, 0, 0)))
    body["shift"] = (body["shift"][0], body["shift"][1], body["shift"][2] - 0.05 * nose)
    to("pitch", 0.0, give)
    body["pitch"] += -0.18 * nose
    to("spine", 0.02, lie)
    to("chest", -0.01, lie)
    to("pelvis", 0.05, lie)
    to("neck1", -0.14, lie)
    to("neck2", -0.02, lie)
    to("head", 0.02, lie)
    body["neck1"] += 0.04 * nose
    to("look", 0.0, give)
    body["look"] = 0.03 * lie - 0.10 * thud  # the head lies on the ground; it bounces once
    body["jaw"] = 0.14 * lie
    ear = tuple(a * (1 - lie) + b * lie for a, b in zip((-0.20, -0.45), (-0.10, -0.20)))
    body["ear_L"] = body["ear_R"] = ear
    body["roll"] = DEAD_ROLL * over
    body["drop"] = DEAD_DROP * down - 0.012 * thud - 0.02 * math.sin(math.pi * over) * (1 - down * 0.5)
    for leg in rig.LEGS:
        share = smooth(0.0, 0.45, t)
        feet[leg] = tuple(a * (1 - share) + b * share for a, b in zip(feet[leg], DEAD_FEET[leg]))
    body["splay"] = {leg: v * smooth(0.40, 0.90, t) for leg, v in DEAD_SPLAY.items()}
    up = 1.0 - smooth(0.05, 0.60, t)  # the tail drops
    hang = [rig.rot_x(-0.25), rig.rot_x(-0.15), rig.rot_x(-0.1)]
    del body["tail_world"]
    turn = rig.rot_y(DEAD_ROLL * over)
    pelvis = rig.rot_x(body["pitch"] + body["pelvis"])
    laid = []
    for i, a in enumerate(TAIL_UP):
        limp = turn @ pelvis @ hang[i]
        stiff = turn @ rig.rot_x(-a)
        mixed = up * stiff + (1 - up) * limp
        u, _, vt = __import__("numpy").linalg.svd(mixed)
        laid.append(u @ vt)
    body["tail_lift"] = 0.0
    if t > 0.0:
        # the whole-body roll is applied afterwards, so the tail is given before it
        back = turn.T
        body["tail_world"] = [back @ m for m in laid]
        fallen = smooth(0.35, 0.80, t)
        body["tail_world"] = [m @ rig.rot_y(DEAD_TAIL * fallen * (i + 1)) for i, m in enumerate(body["tail_world"])]
    else:
        body["tail_world"] = tail_up(0.03 * wave(0.0, 1, 0.3))
    lids(body, smooth(0.55, 0.95, t))
    return body, feet


def dead(t):
    return fall(1.0)


FLIGHT = ("flee",)  # clips with a moment when no foot is down
MOST_UP = {}
ONCE = {"hit": "flee", "fall": "dead"}  # play once, ending in the other clip's first pose


# clip: (seconds, ground speed, pose)
def clips():
    out = {"idle": (8.0, 0.0, idle), "graze": (9.0, 0.0, graze), "alert": (2.0, 0.0, alert)}
    for name, g in GAITS.items():
        out[name] = (g["seconds"], g["speed"], lambda t, n=name: gait(n, t))
    out.update({"hit": (0.5, 0.0, hit), "fall": (1.2, 0.0, fall), "dead": (1.0, 0.0, dead)})
    return out


def stance(name):
    """For each foot, when it comes down and for what share of the clip it stands."""
    if name in GAITS:
        return {leg: [at, GAITS[name]["duty"]] for leg, at in GAITS[name]["at"].items()}
    if name in ("hit", "fall", "dead"):
        return {}
    return {leg: [0.0, 1.0] for leg in rig.LEGS}
