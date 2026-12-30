"""Men's hips and upper thighs as narrow as a man's: python assets/people/source/slim_hips.py [name ...]

The figures of build_people.py have hips wider than their chests (39 cm to 37). This draws in everything
between the waist and the ankle, most of it at the hips, skin and cloth alike, in the finished .glb; corners, pictures and bones stay
as they are, so uniforms and everything else painted on them still fit. Run it after build_people.py; a
figure that has been through it says so and is left alone.
"""
import json
import os
import struct
import sys

import numpy as np

PEOPLE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEN = {"man": 0.115, "man2": 0.105, "man3": 0.08, "man4": 0.115, "man5": 0.10, "man6": 0.11, "man7": 0.11}
# Height, as a part of the whole, and how much of the drawing in there is at it.
AT = [0.0, 0.06, 0.20, 0.285, 0.36, 0.44, 0.50, 0.55, 0.60, 0.65, 2.0]
MUCH = [0.0, 0.0, 0.55, 0.62, 0.80, 1.0, 1.0, 0.75, 0.30, 0.0, 0.0]


def slim(points, tall, much):
    """points: y up. Returns by how much each one's x is to be taken."""
    fine = np.linspace(0, 1, 201)
    curve = np.convolve(np.pad(np.interp(fine, AT, MUCH), 8, mode="edge"), np.hanning(19)[1:-1] / np.hanning(19).sum(), "valid")
    return 1.0 - much * np.interp(points[:, 1] / tall, fine, curve)


def main(name):
    path = os.path.join(PEOPLE, name + ".glb")
    raw = bytearray(open(path, "rb").read())
    size = struct.unpack("<I", raw[12:16])[0]
    head = json.loads(raw[20:20 + size])
    if head["asset"].get("extras", {}).get("slim"):
        print(name, "is slim already")
        return
    body = bytearray(raw[20 + size + 8:])

    def column(index):
        accessor = head["accessors"][index]
        view = head["bufferViews"][accessor["bufferView"]]
        assert accessor["componentType"] == 5126 and accessor["type"] in ("VEC3", "VEC4") and "sparse" not in accessor
        wide = 3 if accessor["type"] == "VEC3" else 4
        assert view.get("byteStride", wide * 4) == wide * 4
        return accessor, np.frombuffer(body, "<f4", accessor["count"] * wide, view.get("byteOffset", 0) + accessor.get("byteOffset", 0)).reshape(-1, wide)

    primitives = [(mesh["name"], p["attributes"]) for mesh in head["meshes"] for p in mesh["primitives"]]
    tall = max(column(a["POSITION"])[1][:, 1].max() for _n, a in primitives)
    done = set()
    for called, attributes in primitives:
        if attributes["POSITION"] in done:
            continue
        done.add(attributes["POSITION"])
        accessor, points = column(attributes["POSITION"])
        by = slim(points, tall, MEN[name]).astype(np.float32)
        points[:, 0] *= by
        accessor["min"], accessor["max"] = points.min(axis=0).tolist(), points.max(axis=0).tolist()
        _a, normals = column(attributes["NORMAL"])
        normals[:, 0] /= by
        normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
    head["asset"].setdefault("extras", {})["slim"] = MEN[name]
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    whole = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(body)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(body), b"BIN\0") + body
    with open(path, "wb") as out:
        out.write(whole)
    print(name, "slimmed by %.0f %% at the hips" % (MEN[name] * 100))


for one in sys.argv[1:] or MEN:
    main(one)
