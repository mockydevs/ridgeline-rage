"""How an elephant moves. It walks and walks faster but never gallops: some foot is always down.
The trunk is posed by the direction each of its segments should point in the side view, and reaches
for places by bending those directions as little as it can."""
import math

import numpy as np

import elephant_body
import rig

K = elephant_body.CURRENT
S = K["SCALE"]

GAITS = {
    # lateral sequence: left hind, left fore, right hind, right fore; at most two feet up
    "walk": {"speed": 1.4, "seconds": K["STRIDES"]["walk"], "duty": 0.66, "at": {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75},
             "lift": (0.13 * S, 0.11 * S), "fold": (0.95, 0.60), "hoof": 0.40, "pastern": 0.30, "drop": 0.035},
    # the same order, each foot down only half the time: fast, and still never off the ground
    "fast": {"speed": 5.0, "seconds": K["STRIDES"]["fast"], "duty": 0.50, "at": {"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75},
             "lift": (0.22 * S, 0.18 * S), "fold": (1.35, 0.85), "hoof": 0.55, "pastern": 0.45, "drop": 0.115},
}
FLIGHT = ()
MOST_UP = {"walk": 2, "fast": 2}

COUNT = len(K["trunk"]) - 1
REST = [math.atan2(b[2] - a[2], b[1] - a[1]) for a, b in zip(K["trunk"][:-1], K["trunk"][1:])]
LENGTHS = np.array([math.dist(a, b) for a, b in zip(K["trunk"][:-1], K["trunk"][1:])])


def _shape(*degrees):
    return np.radians(degrees)


HANG = np.array(REST)
TIP_UP = HANG + _shape(0, 0, 0, 0, 0, 0, 2, 8, 20, 35, 48)  # held just off the ground as it walks
REACH = _shape(-55, -68, -80, -87, -92, -94, -92, -82, -58, -28, -5)
MOUTH = _shape(-45, -62, -80, -102, -128, -156, -184, -208, -228, -244, -256)
ALERT = _shape(-32, -12, 10, 30, 46, 58, 68, 72, 62, 38, 12)
CHARGE = _shape(-55, -72, -92, -114, -136, -156, -176, -196, -216, -234, -250)
OVER = _shape(30, 55, 82, 106, 128, 148, 165, 180, 192, 204, 216)


def wave(t, cycles=1, at=0.0):
    return math.cos(2 * math.pi * (cycles * t - at))


def bump(t, start, length):
    u = (t - start) % 1.0
    return math.sin(math.pi * u / length) ** 2 if u < length else 0.0


def ramp(t, a, b):
    u = min(1.0, max(0.0, (t - a) / (b - a)))
    return u * u * (3 - 2 * u)


def _turned(a, v):
    return np.array(rig.turn(a, v))


def carried(body, rest):
    """Where a place on the head (y, z) goes when the neck and head are turned as in `body`."""
    neck = np.array(K["bodyp"](elephant_body.NECK_BASE)[1:])
    skull = np.array(K["bodyp"](elephant_body.SKULL)[1:])
    a = body.get("pitch", 0.0) + body.get("neck1", 0.0)
    b = a + body.get("head", 0.0)
    shift = np.array(body.get("shift", (0, 0, 0)))[1:]
    return neck + _turned(a, skull - neck) + _turned(b, np.array(rest) - skull) + shift


def reach(body, shape, target, give=0.015):
    """The shape bent as little as needed for the tip to come to `target` (y, z)."""
    base = carried(body, K["trunk"][0][1:])
    angles = shape.copy()
    for _ in range(40):
        c, s = np.cos(angles) * LENGTHS, np.sin(angles) * LENGTHS
        tip = base + np.array((c.sum(), s.sum()))
        jac = np.stack([-s, c])
        lhs = jac.T @ jac + np.eye(COUNT) * give * 4
        angles = angles + np.linalg.solve(lhs, jac.T @ (np.array(target) - tip) - give * (angles - shape))
    return angles


def trunk_turns(body, angles, sway=0.0, phase=0.0):
    """body["turns"] for the trunk: each segment's world direction, and a swing from side to side."""
    turns = {}
    before = body.get("pitch", 0.0) + body.get("neck1", 0.0) + body.get("head", 0.0)
    for i in range(COUNT):
        change = angles[i] - REST[i]
        side = sway * math.sin(2 * math.pi * phase - i * 0.38) * (0.4 + 0.6 * i / COUNT)
        turns["trunk%d" % (i + 1)] = rig.rot_x(change - before) @ rig.rot_y(side)
        before = change
    return turns


def finish(body, angles, sway=0.0, phase=0.0, blinks=(), t=0.0, seconds=1.0):
    turns = trunk_turns(body, angles, sway, phase)
    shut = max([bump(t, at, 0.3 / seconds) for at in blinks] or [0.0])
    turns["lid_L"], turns["lid_R"] = K["lid_turn"](-1, shut), K["lid_turn"](1, shut)
    body["turns"] = turns
    return body


def standing(spread=None):
    rest = {leg: (K["LIMBS"][leg[1]]["joints"]["sole"][1], 0, 0, 0, 0) for leg in rig.LEGS}
    return rest


def flap(amount):
    """Both ears held out from the head, 0 flat to 1 wide."""
    return {"ear_L": (amount, 0.0), "ear_R": (amount, 0.0)}


def idle(t):
    """Ears fanning, the trunk swinging and curling its tip, the weight going from side to side."""
    body = {"shift": (0.045 * S * wave(t), 0, -0.012 * S), "neck1": 0.025 * wave(t, 2, 0.1), "head": 0.025 * wave(t, 1, 0.3),
            "ear_L": (0.05 + 0.34 * max(0.0, wave(t, 3)) ** 2, 0.0), "ear_R": (0.05 + 0.34 * max(0.0, wave(t, 3, 0.12)) ** 2, 0.0),
            "tail": [0.20 * wave(t, 3), 0.28 * wave(t, 3, 0.18), 0.36 * wave(t, 3, 0.36)]}
    angles = TIP_UP + bump(t, 0.45, 0.4) * _shape(0, 0, 0, 0, 0, -5, -10, -5, 20, 50, 90)
    return finish(body, angles, 0.07, 2 * t, (0.2, 0.71), t, 8.0), standing()


def graze(t):
    """The trunk plucks a tuft, brings it to the mouth, and the jaw works it."""
    up = ramp(t, 0.38, 0.56) - ramp(t, 0.76, 0.93)
    pull = bump(t, 0.20, 0.09) + bump(t, 0.29, 0.09)
    body = {"shift": (0.02 * S * wave(t), 0, -0.03 * S), "neck1": -0.13 + 0.05 * up, "head": -0.04 + 0.05 * up - 0.03 * pull,
            "jaw": 0.16 * ramp(t, 0.5, 0.56) * (1 - ramp(t, 0.9, 0.95)) * (0.55 + 0.45 * wave(t, 14)),
            "ear_L": (0.12 + 0.35 * max(0.0, wave(t, 3, 0.3)) ** 2, 0.0), "ear_R": (0.12 + 0.35 * max(0.0, wave(t, 3, 0.45)) ** 2, 0.0),
            "tail": [0.18 * wave(t, 4), 0.25 * wave(t, 4, 0.2), 0.3 * wave(t, 4, 0.4)]}
    base = carried(body, K["trunk"][0][1:])
    ground = np.array((base[0] + (0.42 - 0.20 * pull) * S, (0.17 + 0.12 * pull) * S))
    mouth = carried(body, K["headp"]((0, 2.00, 1.68))[1:])
    target = ground + (mouth - ground) * up + np.array((0.42 * S * math.sin(math.pi * up), 0.0))
    shape = REACH + (MOUTH - REACH) * up
    return finish(body, reach(body, shape, target), 0.05 * (1 - up), 3 * t, (0.1, 0.66), t, 9.0), standing()


def dust(t):
    """A dust bath: scoop from the ground, then throw it over the head onto the back."""
    scoop = ramp(t, 0.02, 0.2) - ramp(t, 0.32, 0.55)
    throw = ramp(t, 0.32, 0.55) - ramp(t, 0.72, 0.95)
    body = {"shift": (0, 0, -0.02 * S), "neck1": -0.10 * scoop + 0.10 * throw, "head": -0.05 * scoop + 0.12 * throw,
            "tail": [0.15 * wave(t, 2), 0.2 * wave(t, 2, 0.2), 0.25 * wave(t, 2, 0.4)], **flap(0.15 + 0.35 * throw)}
    angles = TIP_UP * (1 - scoop - throw) + REACH * scoop + OVER * throw
    angles += scoop * _shape(0, 0, 0, 0, 0, 0, 0, 0, 4, 6, 8)  # the tip skims the dust, not under it
    angles += throw * bump(t, 0.52, 0.16) * _shape(0, 0, 0, 0, 0, 3, 8, 14, 20, 26, 34)
    return finish(body, angles, 0.04, 2 * t, (0.6,), t, 7.0), standing()


def alert(t):
    """Head up, ears spread, the trunk raised to take the wind."""
    body = {"shift": (0, 0, -0.008 * S * wave(t)), "neck1": 0.13 + 0.01 * wave(t), "head": -0.06,
            "look": 0.22 * math.sin(2 * math.pi * t), "tail_lift": 0.25,
            "tail": [0.0, 0.05 * wave(t), 0.1 * wave(t, 1, 0.2)], **flap(0.52 + 0.04 * wave(t, 2))}  # 65 degrees from the flank: more shows them edge on
    angles = ALERT + _shape(0, 0, 0, 0, 0, 0, 0, 3, 8, 14, 20) * wave(t, 2, 0.2)
    return finish(body, angles, 0.06, t, (0.55,), t, 5.0), standing()


def charge(t):
    """The threat before a charge: head high and shaking, ears wide, trunk rolled under."""
    shake = bump(t, 0.15, 0.3)
    body = {"shift": (0, 0.03 * S * wave(t), -0.02 * S), "pitch": 0.02 * wave(t, 1, 0.25), "neck1": 0.10, "head": -0.14,
            "look": 0.16 * shake * math.sin(2 * math.pi * t * 4), "tail_lift": 1.0,
            "tail": [0.1 * wave(t), 0.15 * wave(t, 1, 0.2), 0.2 * wave(t, 1, 0.4)], **flap(0.58 + 0.05 * wave(t, 3))}
    return finish(body, CHARGE, 0.03, t, (), t, 3.0), standing()


def gait(name, t):
    g = GAITS[name]
    feet = {}
    travel = g["speed"] * g["seconds"] * g["duty"]
    for leg, at in g["at"].items():
        front = leg[1] == "F"
        k = 0 if front else 1
        middle = K["LIMBS"][leg[1]]["joints"]["sole"][1]
        feet[leg] = rig.step_cycle(t - at, g["duty"], travel, middle, g["lift"][k], g["fold"][k], g["hoof"], g["pastern"], K["FOOT"])
    fast = name == "fast"
    body = {"shift": (0.035 * S * wave(t, 1, 0.3) * (0.5 if fast else 1.0), 0, (-g["drop"] + 0.012 * wave(t, 4, 0.1)) * S),
            "neck1": 0.02 + 0.035 * wave(t, 2, 0.34), "head": (0.05 if fast else -0.01) + 0.02 * wave(t, 2, 0.45),
            "pelvis": 0.02 * wave(t, 2, 0.15), "tail_lift": 0.35 if fast else 0.0,
            "tail": [0.12 * wave(t, 1, 0.1), 0.18 * wave(t, 1, 0.22), 0.25 * wave(t, 1, 0.34)],
            **flap((0.35 if fast else 0.12) + 0.10 * wave(t, 2, 0.2))}
    angles = TIP_UP + (CHARGE - HANG) * (0.38 if fast else 0.0) + _shape(0, 0, 0, 0, 0, 0, 0, 0, 5, 12, 20) * fast + _shape(0, 1, 2, 2, 3, 3, 4, 4, 4, 5, 5) * wave(t, 2, 0.3)
    return finish(body, angles, 0.09 if not fast else 0.06, t), feet


# clip: (seconds, ground speed, pose)
def clips():
    out = {"idle": (8.0, 0.0, idle), "graze": (9.0, 0.0, graze), "dust": (7.0, 0.0, dust), "alert": (5.0, 0.0, alert),
           "charge": (3.0, 0.0, charge)}
    for name, g in GAITS.items():
        out[name] = (g["seconds"], g["speed"], lambda t, n=name: gait(n, t))
    return out


def stance(name):
    if name in GAITS:
        return {leg: [at, GAITS[name]["duty"]] for leg, at in GAITS[name]["at"].items()}
    return {leg: [0.0, 1.0] for leg in rig.LEGS}
