"""Far level and canopy map, rendered from the near meshes by a small orthographic
rasteriser that samples the painted textures.

A plant's far level is one card that the shader turns to face the camera, showing the
plant as seen from a little above. Every kind has its own tile in tex_far.png.
"""
import math
import random

import numpy as np

from common import v
from textures import bleed, halve

TILE = 256
RENDER = TILE * 4
AO_STRENGTH = 0.75  # the plant shader multiplies albedo by the same amount
COLUMNS = 8
ROWS = 11
ELEVATION = math.radians(18.0)


# The tiles of the further crowns, which stand after the first 48 plants; later plants come after them.
FIRST_SHAPE = 48
SHAPES = 16


def place(slot):
    """The tile of the plant that stands there in the list; that of a further crown is negative, from -1 down."""
    if slot < 0:
        return FIRST_SHAPE - 1 - slot
    return slot if slot < FIRST_SHAPE else slot + SHAPES


def prepare(textures):
    ready = {}
    for name, image in textures.items():
        if image.shape[2] == 3:
            image = np.dstack((image, np.ones(image.shape[:2])))
        if name == "solid":
            # Alpha there holds occlusion, not coverage: bake it in as the bark shader does.
            image = image.copy()
            image[:, :, :3] *= (0.3 + 0.7 * image[:, :, 3])[:, :, None]
            image[:, :, 3] = 1.0
        colour = halve(image[:, :, :3] * image[:, :, 3:4])
        alpha = halve(image[:, :, 3])
        ready[name] = (colour / np.maximum(alpha[:, :, None], 1e-6), alpha)
    return ready


def draw(tex, alpha, surface, screen, pz, colour, depth, mask):
    """screen: (n, 2) pixel positions; pz: larger is nearer the viewer."""
    height, width = depth.shape
    th, tw = alpha.shape
    uv = np.array(surface.uv)
    ao = np.array([c[3] for c in surface.colour])
    for face in surface.faces:
        for k in range(1, len(face) - 1):
            tri = [face[0], face[k], face[k + 1]]
            a, b, c = screen[tri]
            area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
            if abs(area) < 1e-6:
                continue
            x0 = max(0, int(math.floor(min(a[0], b[0], c[0]))))
            x1 = min(width, int(math.ceil(max(a[0], b[0], c[0]))))
            y0 = max(0, int(math.floor(min(a[1], b[1], c[1]))))
            y1 = min(height, int(math.ceil(max(a[1], b[1], c[1]))))
            if x1 <= x0 or y1 <= y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            w1 = ((gx - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (gy - a[1])) / area
            w2 = ((b[0] - a[0]) * (gy - a[1]) - (gx - a[0]) * (b[1] - a[1])) / area
            w0 = 1 - w1 - w2
            inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
            if not inside.any():
                continue
            z = w0 * pz[tri[0]] + w1 * pz[tri[1]] + w2 * pz[tri[2]]
            tu = w0 * uv[tri[0], 0] + w1 * uv[tri[1], 0] + w2 * uv[tri[2], 0]
            tv = w0 * uv[tri[0], 1] + w1 * uv[tri[1], 1] + w2 * uv[tri[2], 1]
            ix = (np.mod(tu, 1.0) * tw).astype(int) % tw
            iy = (np.mod(tv, 1.0) * th).astype(int) % th
            window = (slice(y0, y1), slice(x0, x1))
            write = inside & (z > depth[window]) & (alpha[iy, ix] > 0.5)
            if not write.any():
                continue
            light = w0 * ao[tri[0]] + w1 * ao[tri[1]] + w2 * ao[tri[2]]
            light = 1.0 - AO_STRENGTH * (1.0 - light)
            depth[window][write] = z[write]
            colour[window][write] = tex[iy[write], ix[write]] * light[write][:, None]
            mask[window][write] = True


class Sheet:
    def __init__(self, textures, image=None):
        self.image = np.zeros((ROWS * TILE, COLUMNS * TILE, 4)) if image is None else image.copy()
        self.textures = prepare(textures)

    def far(self, builder_type, near, category, slot, shape=0):
        """Returns the far mesh and what the shader needs to know about it. Shapes 1 and 2 are
        other crowns made from the same plant, for the merged cards to pick from."""
        cos, sin = math.cos(ELEVATION), math.sin(ELEVATION)
        low, high = near.bounds()
        half = float(max(abs(low[0]), abs(high[0])))
        flat = {name: np.array(s.position) for name, s in near.surfaces.items() if s.position}
        if shape:
            turn = 2.1 * shape
            c, s = math.cos(turn), math.sin(turn)
            tall = float(high[1])
            for name, p in flat.items():
                x, y, z = p[:, 0] * c + p[:, 2] * s, p[:, 1].copy(), -p[:, 0] * s + p[:, 2] * c
                side = np.clip(x / max(half, 0.1), -1, 1)
                up = np.clip(y / max(tall, 0.1), 0, 1)
                if shape == 1:  # leaning, one shoulder much higher than the other
                    y = y * (1.0 + 0.45 * side)
                    x = x + 0.2 * half * up
                else:  # two heads with a saddle between them
                    y = y * (0.62 + 0.6 * np.abs(np.sin(side * 2.6)))
                    x = x * (1.0 + 0.2 * (1.0 - up))
                flat[name] = np.stack((x, y, z), axis=1)
            half = float(max(np.abs(p[:, 0]).max() for p in flat.values()))
        ups = np.concatenate([p[:, 1] * cos - p[:, 2] * sin for p in flat.values()])
        bottom, top = max(float(ups.min()), -0.3), float(ups.max())
        colour = np.zeros((RENDER, RENDER, 3))
        depth = np.full((RENDER, RENDER), -1e18)
        leaves = np.zeros((RENDER, RENDER), bool)
        wood = np.zeros((RENDER, RENDER), bool)
        for name, points in flat.items():
            tex, alpha = self.textures[name]
            px = (points[:, 0] + half) / (2 * half)
            py = (top - (points[:, 1] * cos - points[:, 2] * sin)) / (top - bottom)
            screen = np.stack((px * RENDER, py * RENDER), axis=1)
            draw(tex, alpha, near.surfaces[name], screen, points[:, 1] * sin + points[:, 2] * cos,
                 colour, depth, wood if name == "solid" else leaves)
        # Trunks and limbs are thinner than a far texel: widen them or they fade out of the mipmaps. Not the many
        # thin stems of a shrub: they would run together into a solid urn.
        for _ in range(0 if category == "shrub" else 5):
            for axis, shift in ((1, 1), (1, -1)):
                grown = np.roll(wood, shift, axis) & ~wood & ~leaves
                colour[grown] = np.roll(colour, shift, axis)[grown]
                wood = wood | grown
        cover = (leaves | wood).astype(float)
        if category in ("bush", "shrub", "tree"):
            # A distant crown is read by its shaded skirt more than by its leaves.
            rise = np.linspace(1.0, 0.0, RENDER)[:, None]
            skirt = 0.8 if category == "shrub" else 0.56
            colour = colour * (skirt + (1.02 - skirt) * np.clip((rise - 0.08) * 2.6, 0, 1))[:, :, None]
        colour = colour * cover[:, :, None]
        for _ in range(2):
            colour, cover = halve(colour), halve(cover)
        colour = colour / np.maximum(cover[:, :, None], 1e-6)
        slot = place(slot)
        x, y = (slot % COLUMNS) * TILE, (slot // COLUMNS) * TILE
        self.image[y:y + TILE, x:x + TILE, :3] = bleed(colour, (cover > 0.01) * cover)
        # Thin foliage covers only part of a far texel; lift it so it survives the alpha cut.
        lifted = np.clip(cover * 1.45, 0, 1)
        lifted[0, :] = lifted[-1, :] = lifted[:, 0] = lifted[:, -1] = 0.0
        self.image[y:y + TILE, x:x + TILE, 3] = lifted
        far = builder_type(near.bend)
        inset = 0.5 / TILE
        column, row = slot % COLUMNS, slot // COLUMNS
        corners = [v(-half, top, 0), v(half, top, 0), v(-half, bottom, 0), v(half, bottom, 0)]
        # Both ways in eighths, whatever the rows: the shader reads from it which tile it is.
        uvs = [((column + tu) / COLUMNS, (row + tv) / COLUMNS) for tu, tv in
               ((inset, inset), (1 - inset, inset), (inset, 1 - inset), (1 - inset, 1 - inset))]
        white = (0.0, 0.0, 0.0, 1.0)
        sheet = far.surface("far")
        for i, (corner, uv) in enumerate(zip(corners, uvs)):
            sheet.vertex(corner, v(0, 0, 1), uv, (1.0 if i % 2 else -1.0, 1.0 if i < 2 else -1.0), white)
        sheet.faces.append((0, 1, 3, 2))
        info = {"slot": slot, "half": round(half, 3), "low": round(bottom, 3), "high": round(top, 3),
                "radius": round(float(max(abs(low[2]), abs(high[2]), half)), 3)}
        return far, info


# ------------------------------------------------------------------ canopy

CANOPY_METRES = 40.0
CANOPY_HEIGHT = 7.0
CANOPY_PIXELS = 1024


def canopy(textures, plants, seed=77):
    """Bush country seen from straight above, wrapping at its edges. Crowns gather in knots of
    mixed sizes with dark hollows between, so that no rows show when it repeats.

    plants: {name: (builder, weight)}. Returns (colour + height, normal + roughness, mean colour).
    """
    ready = prepare(textures)
    size = CANOPY_PIXELS
    rng = random.Random(seed)
    colour = np.zeros((size, size, 3))
    colour[:] = (0.09, 0.12, 0.055)
    depth = np.zeros((size, size))
    mask = np.zeros((size, size), bool)
    names = list(plants)
    weights = [plants[n][1] for n in names]
    tints = ((1.0, 1.0, 1.0), (1.14, 1.08, 0.82), (0.75, 0.85, 0.8), (1.08, 1.0, 0.78), (0.9, 0.95, 0.9))
    spots = []
    # An even scatter first, so there is no large bare patch, then knots on top of it.
    for i in range(12):
        for j in range(12):
            if rng.random() < 0.8:
                spots.append(((i + rng.uniform(-0.3, 1.3)) / 12, (j + rng.uniform(-0.3, 1.3)) / 12,
                              rng.uniform(0.6, 1.1), rng.randrange(len(tints))))
    for _ in range(34):
        x, z, tint = rng.random(), rng.random(), rng.randrange(len(tints))
        for _ in range(rng.randint(2, 7)):
            spots.append((x + rng.gauss(0, 0.035), z + rng.gauss(0, 0.035), rng.uniform(0.8, 1.5), tint))
    for x0, z0, scale, shade in spots:
        builder = plants[rng.choices(names, weights)[0]][0]
        turn = rng.uniform(0, 2 * math.pi)
        c, s = math.cos(turn), math.sin(turn)
        light = rng.uniform(0.82, 1.15)
        tint = np.array(tints[shade]) * light
        for name, surface in builder.surfaces.items():
            tex, alpha = ready[name]
            p = np.array(surface.position) * scale
            x = p[:, 0] * c + p[:, 2] * s + (x0 % 1.0) * CANOPY_METRES
            z = -p[:, 0] * s + p[:, 2] * c + (z0 % 1.0) * CANOPY_METRES
            for ox in (-CANOPY_METRES, 0.0, CANOPY_METRES):
                for oz in (-CANOPY_METRES, 0.0, CANOPY_METRES):
                    screen = np.stack((x + ox, z + oz), axis=1) * (size / CANOPY_METRES)
                    if (screen.max(axis=0) < 0).any() or (screen.min(axis=0) > size).any():
                        continue
                    draw(tex * tint, alpha, surface, screen, p[:, 1], colour, depth, mask)
    height = np.clip(depth / CANOPY_HEIGHT, 0, 1)
    soft = height.copy()
    for shift in (1, 2, 4, 8):
        soft = (soft + np.roll(soft, shift, 0) + np.roll(soft, -shift, 0)
                + np.roll(soft, shift, 1) + np.roll(soft, -shift, 1)) / 5
    # Low ground between crowns lies in their shade.
    colour = colour * (0.62 + 0.5 * np.clip(soft * 2.4, 0, 1))[:, :, None]
    scale = CANOPY_HEIGHT * size / CANOPY_METRES * 0.7
    dx = (np.roll(soft, -1, 1) - np.roll(soft, 1, 1)) * scale
    dy = (np.roll(soft, -1, 0) - np.roll(soft, 1, 0)) * scale
    normal = np.stack((-dx, dy, np.ones_like(soft)), axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    rough = np.full((size, size, 1), 0.9)
    mean = [round(float(m), 4) for m in colour.reshape(-1, 3).mean(axis=0)]
    return (np.dstack((colour, height)), np.dstack((normal * 0.5 + 0.5, rough)), mean)
