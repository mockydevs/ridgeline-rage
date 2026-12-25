"""Skins of further men and women, mixed from the skins that were made after designs and from the pack's. All of them lie
the same way in the picture, so an eye is an eye in each. Rows run from the top here; u goes from the crown to
the chin, t across the face with its middle at 0.51."""
import numpy as np

GREY = np.array([0.3, 0.5, 0.2], np.float32)

# base: whose head it is before `after` changes it further (targets of MakeHuman). skin: what is done to the
# picture of the base's skin. tone: the colour the skin gets.
MIXES = {
    "woman4": {"base": "woman2", "skin": "designed_umber", "tone": (0.43, 0.275, 0.195),
               "after": {"cheek/l-cheek-bones-incr": 0.6, "cheek/r-cheek-bones-incr": 0.6, "chin/chin-width-decr": 0.4, "nose/nose-width3-decr": 0.35,
                         "head/head-oval": 0.4, "nose/nose-point-up": 0.25}},
    "woman7": {"base": "woman", "skin": "designed_honey", "tone": (0.60, 0.395, 0.285),
               "after": {"head/head-round": 0.4, "nose/nose-width2-incr": 0.35, "nose/nose-scale-vert-decr": 0.3, "mouth/mouth-lowerlip-volume-incr": 0.35,
                         "mouth/mouth-scale-horiz-incr": 0.25, "chin/chin-height-decr": 0.3}},
    "man4": {"base": "man", "skin": "designed_deep", "tone": (0.46, 0.295, 0.20), "relief": "designed_male",
             "after": {"nose/nose-width2-incr": 0.55, "nose/nose-width3-incr": 0.5, "nose/nose-scale-vert-decr": 0.25, "mouth/mouth-upperlip-volume-incr": 0.55,
                       "mouth/mouth-lowerlip-volume-incr": 0.55, "cheek/l-cheek-bones-incr": 0.5, "cheek/r-cheek-bones-incr": 0.5, "chin/chin-width-decr": 0.35,
                       "head/head-oval": 0.4}},
    "man5": {"base": "man3", "skin": "designed_elder", "tone": (0.62, 0.42, 0.31), "grey": True, "old": "old_caucasian_male",
             "after": {"nose/nose-hump-incr": 0.5, "nose/nose-scale-vert-incr": 0.35, "eyes/l-eye-bag-incr": 0.6, "eyes/r-eye-bag-incr": 0.6,
                       "cheek/l-cheek-volume-decr": 0.6, "cheek/r-cheek-volume-decr": 0.6, "eyebrows/eyebrows-trans-down": 0.3, "ears/l-ear-scale-incr": 0.4,
                       "ears/r-ear-scale-incr": 0.4, "head/head-rectangular": 0.4}},
    "man6": {"base": "man2", "skin": "designed_shaven", "tone": (0.68, 0.475, 0.355), "shaved": "young_asian_male",
             "after": {"chin/chin-width-decr": 0.45, "chin/chin-triangle": 0.3, "nose/nose-width2-decr": 0.35, "nose/nose-point-up": 0.3,
                       "cheek/l-cheek-bones-incr": 0.45, "cheek/r-cheek-bones-incr": 0.45, "head/head-oval": 0.35}},
    "man7": {"base": "man3", "skin": "designed_bald", "tone": (0.47, 0.295, 0.205), "scalp": "young_asian_male",
             "after": {"head/head-square": 0.45, "nose/nose-width1-incr": 0.4, "nose/nose-width2-incr": 0.5, "nose/nose-curve-concave": 0.3, "chin/chin-width-incr": 0.35,
                       "mouth/mouth-lowerlip-volume-incr": 0.35, "eyebrows/eyebrows-angle-down": 0.35, "forehead/forehead-scale-vert-incr": 0.25}},
}


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def soft(values, reach):
    """Mean over a square, 2 * reach + 1 wide."""
    for axis in (0, 1):
        pad = [(0, 0)] * values.ndim
        pad[axis] = (reach + 1, reach)
        total = np.cumsum(np.pad(values, pad, mode="edge"), axis=axis, dtype=np.float64)
        wide = 2 * reach + 1
        values = (np.take(total, range(wide, total.shape[axis]), axis=axis) - np.take(total, range(0, total.shape[axis] - wide), axis=axis)) / wide
    return values.astype(np.float32)


def mix(how, base, pack):
    """base, and what pack(name) gives, are size x size x 3 with values from 0 to 1."""
    size = base.shape[0]
    t, u = np.mgrid[0:size, 0:size] / (size - 1.0)
    side = np.abs(t - 0.51)
    head = step(u, 0.615, 0.63) * step(t, 0.165, 0.175) * step(-t, -0.875, -0.865)
    cheek = (u > 0.845) & (u < 0.862) & (side > 0.035) & (side < 0.075)
    own = np.median(base[cheek], axis=0)
    out = base.copy()

    def like_ours(name):
        other = pack(name)
        return other * (own / np.median(other[cheek], axis=0))

    if "shaved" in how:
        # Below the nose and along the jaws, but not the ears.
        jaw = 0.880 - 0.045 * step(side, 0.05, 0.11)
        bare = step(u, jaw - 0.010, jaw + 0.012) * step(-side, -0.180, -0.162)
        ear = step(-np.hypot((u - 0.856) / 0.030, (side - 0.137) / 0.030), -1.15, -0.95)
        bare = (bare * (1 - ear))[..., None]
        other = like_ours(how["shaved"])
        # The shadow of a beard that was shaved this morning.
        beard = soft(1 - step(base @ GREY, 0.25, 0.45), size // 200)[..., None]
        out = out * (1 - bare) + other * (1 - beard * np.array([0.10, 0.07, 0.04])) * bare
    if "scalp" in how:
        # Everything behind the forehead, down to the ears, where the beard begins.
        line = 0.795 + 0.055 * step(side, 0.064, 0.084) + 0.085 * step(side, 0.155, 0.175)
        bare = (head * step(-u, -line - 0.006, -line + 0.014))[..., None]
        other = like_ours(how["scalp"])
        out = out * (1 - bare) + other * bare
    if "old" in how:
        other = pack(how["old"]) @ GREY
        lines = other / np.maximum(soft(other, size // 100), 0.05)
        face = head * step(u, 0.775, 0.80)
        out = out * (1 + (np.clip(lines, 0.72, 1.2) - 1) * 1.5 * face)[..., None]
    light = out @ GREY
    hair = head * (1 - step(light / (own @ GREY), 0.42, 0.88))
    gain = np.array(how["tone"], np.float32) / own
    # Dark skin keeps more of its shine than of its middle tones.
    skin = np.clip(out * gain, 0, 1)
    skin = skin + (np.maximum(out - own, 0) * 0.35 * (1 - gain.mean()))
    dark = step(light, 0.07, 0.30)[..., None]
    result = skin * dark + out * np.minimum(gain * 1.3, 1) * (1 - dark)
    if how.get("grey"):
        eyes = step(-np.hypot((u - 0.846) / 0.016, (side - 0.043) / 0.032), -1.2, -0.9)
        lips = step(-np.hypot((u - 0.905) / 0.011, side / 0.034), -1.2, -0.9)
        nose = step(-np.hypot((u - 0.878) / 0.014, side / 0.03), -1.2, -0.9)
        grey = hair * (1 - eyes) * (1 - lips) * (1 - nose)
        strands = np.clip(light / np.maximum(soft(light, size // 128), 0.03), 0.3, 2.0)
        white = np.clip(0.40 + 0.34 * (strands - 1.0) + 0.06 * step(u, 0.85, 0.95), 0.09, 0.85)[..., None] * np.array([1.0, 0.94, 0.87])
        result = result * (1 - 0.88 * grey[..., None]) + white * 0.88 * grey[..., None]
    return np.clip(result, 0, 1).astype(np.float32)
