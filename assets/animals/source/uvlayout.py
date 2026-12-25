"""A short name for where a model's near level lies in its pictures, read straight from the .glb.
The pictures are painted for one layout; a model laid out another way wears them garbled."""
import hashlib
import json
import struct

import numpy as np


def uv_hash(path):
    with open(path, "rb") as handle:
        raw = handle.read()
    length = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + length])
    blob = raw[20 + length + 8:]
    node = next(n for n in doc["nodes"] if "mesh" in n and n["name"].split(".")[0].endswith("_near"))
    found = []
    for piece in doc["meshes"][node["mesh"]]["primitives"]:
        accessor = doc["accessors"][piece["attributes"]["TEXCOORD_0"]]
        view = doc["bufferViews"][accessor["bufferView"]]
        data = blob[view.get("byteOffset", 0) + accessor.get("byteOffset", 0):]
        found.append(np.frombuffer(data, "<f4", accessor["count"] * 2).reshape(-1, 2))
    # to half a texel of the 2048, and in any order
    places = np.unique(np.round(np.concatenate(found) * 4096).astype(np.int32), axis=0)
    return hashlib.md5(places.astype("<i4").tobytes()).hexdigest()
