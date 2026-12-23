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
ROWS = 8
ELEVATION = math.radians(18.0)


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

    def far(self, builder_type, near, category, slot):
        """Returns the far mesh and what the shader needs to know about it."""
        cos, sin = math.cos(ELEVATION), math.sin(ELEVATION)
        low, high = near.bounds()
        half = float(max(abs(low[0]), abs(high[0])))
        flat = {name: np.array(s.position) for name, s in near.surfaces.items() if s.position}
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
        # Trunks and limbs are thinner than a far texel: widen them or they fade out of the mipmaps.
        for _ in range(5):
            for axis, shift in ((1, 1), (1, -1)):
                grown = np.roll(wood, shift, axis) & ~wood & ~leaves
                colour[grown] = np.roll(colour, shift, axis)[grown]
                wood = wood | grown
        cover = (leaves | wood).astype(float)
        if category in ("bush", "shrub"):
            # A distant crown is read by its shaded skirt more than by its leaves.
            rise = np.linspace(1.0, 0.0, RENDER)[:, None]
            colour = colour * (0.55 + 0.55 * np.clip(rise * 1.3, 0, 1))[:, :, None]
        colour = colour * cover[:, :, None]
        for _ in range(2):
            colour, cover = halve(colour), halve(cover)
        colour = colour / np.maximum(cover[:, :, None], 1e-6)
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
        uvs = [((column + tu) / COLUMNS, (row + tv) / ROWS) for tu, tv in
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

CANOPY_METRES = 16.0
CANOPY_HEIGHT = 6.0
CANOPY_PIXELS = 1024


def canopy(textures, plants):
    """Bush country seen from straight above, wrapping at its edges.

    plants: {name: (builder, weight)}. Returns (colour + height, normal + roughness, mean colour).
    """
    ready = prepare(textures)
    size = CANOPY_PIXELS
    rng = random.Random(77)
    colour = np.zeros((size, size, 3))
    colour[:] = (0.10, 0.13, 0.06)
    depth = np.zeros((size, size))
    mask = np.zeros((size, size), bool)
    names = list(plants)
    weights = [plants[n][1] for n in names]
    cells = 7
    step = CANOPY_METRES / cells
    for i in range(cells):
        for j in range(cells):
            builder = plants[rng.choices(names, weights)[0]][0]
            at = ((i + rng.random()) * step, (j + rng.random()) * step)
            turn, scale = rng.uniform(0, 2 * math.pi), rng.uniform(0.7, 1.15)
            tint = rng.choice(((1.0, 1.0, 1.0), (1.18, 1.1, 0.8), (0.75, 0.85, 0.8), (1.1, 1.0, 0.75)))
            c, s = math.cos(turn), math.sin(turn)
            for name, surface in builder.surfaces.items():
                tex, alpha = ready[name]
                p = np.array(surface.position) * scale
                x = p[:, 0] * c + p[:, 2] * s + at[0]
                z = -p[:, 0] * s + p[:, 2] * c + at[1]
                for ox in (-CANOPY_METRES, 0.0, CANOPY_METRES):
                    for oz in (-CANOPY_METRES, 0.0, CANOPY_METRES):
                        screen = np.stack((x + ox, z + oz), axis=1) * (size / CANOPY_METRES)
                        if (screen.max(axis=0) < 0).any() or (screen.min(axis=0) > size).any():
                            continue
                        draw(tex * np.array(tint), alpha, surface, screen, p[:, 1], colour, depth, mask)
    height = np.clip(depth / CANOPY_HEIGHT, 0, 1)
    soft = height.copy()
    for shift in (1, 2, 4, 8):
        soft = (soft + np.roll(soft, shift, 0) + np.roll(soft, -shift, 0)
                + np.roll(soft, shift, 1) + np.roll(soft, -shift, 1)) / 5
    scale = CANOPY_HEIGHT * size / CANOPY_METRES * 0.5
    dx = (np.roll(soft, -1, 1) - np.roll(soft, 1, 1)) * scale
    dy = (np.roll(soft, -1, 0) - np.roll(soft, 1, 0)) * scale
    normal = np.stack((-dx, dy, np.ones_like(soft)), axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    rough = np.full((size, size, 1), 0.9)
    mean = [round(float(m), 4) for m in colour.reshape(-1, 3).mean(axis=0)]
    return (np.dstack((colour, height)), np.dstack((normal * 0.5 + 0.5, rough)), mean)
