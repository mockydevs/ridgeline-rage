"""Far level: two crossed cards (and a top card) rendered from the near mesh.

A small orthographic rasteriser samples the painted textures, so the cards
have the near plant's own silhouette and colour.
"""
import numpy as np

from common import UP, norm, v
from textures import bleed, halve

TILE = 256
RENDER = TILE * 4
AO_STRENGTH = 0.75  # the plant shader multiplies albedo by the same amount
COLUMNS = 8
ROWS = 15


class Sheet:
    def __init__(self, textures, image=None):
        self.image = np.zeros((ROWS * TILE, COLUMNS * TILE, 4)) if image is None else image.copy()
        self.used = 0  # the tile the next render fills
        self.textures = {}
        for name, image in textures.items():
            if image.shape[2] == 3:
                image = np.dstack((image, np.ones(image.shape[:2])))
            if name == "solid":
                image = image.copy()
                # Alpha there holds occlusion, not coverage: bake it in as the bark shader does.
                image[:, :, :3] *= (0.3 + 0.7 * image[:, :, 3])[:, :, None]
                image[:, :, 3] = 1.0
            colour = halve(image[:, :, :3] * image[:, :, 3:4])
            alpha = halve(image[:, :, 3])
            colour = colour / np.maximum(alpha[:, :, None], 1e-6)
            self.textures[name] = (colour, alpha)

    def render(self, builder, view, extent, bottom, top):
        """view: front, side or top. Returns a tile index."""
        colour = np.zeros((RENDER, RENDER, 3))
        hit = np.zeros((RENDER, RENDER), bool)
        depth = np.full((RENDER, RENDER), -1e18)
        for name, surface in builder.surfaces.items():
            tex, alpha = self.textures[name]
            th, tw = alpha.shape
            position = np.array(surface.position)
            uv = np.array(surface.uv)
            ao = np.array([c[3] for c in surface.colour])
            if view == "front":
                px, py, pz = position[:, 0], (top - position[:, 1]) / (top - bottom), position[:, 2]
                px = (px + extent) / (2 * extent)
            elif view == "side":
                px, py, pz = -position[:, 2], (top - position[:, 1]) / (top - bottom), position[:, 0]
                px = (px + extent) / (2 * extent)
            else:
                px = (position[:, 0] + extent) / (2 * extent)
                py = (position[:, 2] + extent) / (2 * extent)
                pz = position[:, 1]
            screen = np.stack((px * RENDER, py * RENDER), axis=1)
            for face in surface.faces:
                for k in range(1, len(face) - 1):
                    tri = [face[0], face[k], face[k + 1]]
                    a, b, c = screen[tri]
                    area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
                    if abs(area) < 1e-6:
                        continue
                    lo = np.clip(np.floor(np.minimum(np.minimum(a, b), c)), 0, RENDER - 1).astype(int)
                    hi = np.clip(np.ceil(np.maximum(np.maximum(a, b), c)), 1, RENDER).astype(int)
                    gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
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
                    window = (slice(lo[1], hi[1]), slice(lo[0], hi[0]))
                    write = inside & (z > depth[window]) & (alpha[iy, ix] > 0.5)
                    if not write.any():
                        continue
                    light = w0 * ao[tri[0]] + w1 * ao[tri[1]] + w2 * ao[tri[2]]
                    light = 1.0 - AO_STRENGTH * (1.0 - light)
                    depth[window][write] = z[write]
                    colour[window][write] = tex[iy[write], ix[write]] * light[write][:, None]
                    hit[window][write] = True
        cover = hit.astype(float)
        colour = colour * cover[:, :, None]
        for _ in range(2):
            colour, cover = halve(colour), halve(cover)
        colour = colour / np.maximum(cover[:, :, None], 1e-6)
        index = self.used
        self.used += 1
        x, y = (index % COLUMNS) * TILE, (index // COLUMNS) * TILE
        self.image[y:y + TILE, x:x + TILE, :3] = bleed(colour, (cover > 0.01) * cover)
        # Thin foliage covers only part of a far texel; lift it so it survives the alpha cut.
        self.image[y:y + TILE, x:x + TILE, 3] = np.clip(cover * 1.45, 0, 1)
        return index

    def card(self, builder, index, corners, normals, material="far"):
        """corners in tile order: top left, top right, bottom left, bottom right."""
        x, y = index % COLUMNS, index // COLUMNS
        inset = 0.5 / TILE
        uvs = []
        for tu, tv in ((inset, inset), (1 - inset, inset), (inset, 1 - inset), (1 - inset, 1 - inset)):
            uvs.append(((x + tu) / COLUMNS, (y + tv) / ROWS))
        white = (0.0, 0.0, 0.0, 1.0)
        builder.grid([corners[:2], corners[2:]], [normals[:2], normals[2:]], [uvs[:2], uvs[2:]],
                     [[white] * 2, [white] * 2], material=material)

    def far(self, builder_type, near, category, slot):
        """slot: the kind's place in the catalogue, so a partial build reuses the same tiles."""
        self.used = slot * 3
        material = "grassfar" if category == "grass" else "far"
        low, high = near.bounds()
        extent = float(max(abs(low[0]), abs(high[0]), abs(low[2]), abs(high[2])))
        bottom, top = 0.0, float(high[1])
        far = builder_type(near.bend)

        def side_normal(s):
            return norm(v(s[0] * 0.6, 0.8, s[1] * 0.6))

        index = self.render(near, "front", extent, bottom, top)
        self.card(far, index, [v(-extent, top, 0), v(extent, top, 0), v(-extent, bottom, 0), v(extent, bottom, 0)],
                  [side_normal((-1, 0)), side_normal((1, 0))] * 2, material)
        index = self.render(near, "side", extent, bottom, top)
        self.card(far, index, [v(0, top, extent), v(0, top, -extent), v(0, bottom, extent), v(0, bottom, -extent)],
                  [side_normal((0, 1)), side_normal((0, -1))] * 2, material)
        if category != "grass":
            # The flat card sits where the crown is widest, seen when looking down into the valley.
            level = top * {"tree": 0.82, "shrub": 0.55, "crop": 0.9, "wood": 0.15}[category]
            index = self.render(near, "top", extent, bottom, top)
            self.card(far, index, [v(-extent, level, -extent), v(extent, level, -extent),
                                   v(-extent, level, extent), v(extent, level, extent)], [UP] * 4)
        return far
