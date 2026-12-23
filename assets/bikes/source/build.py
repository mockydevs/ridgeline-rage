"""Builds the sculpted parts into ../parts.

    blender --background --factory-startup --python assets/bikes/source/build.py -- [part ...]
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import bodywork  # noqa: E402
import classic  # noqa: E402
import engine  # noqa: E402
import front  # noqa: E402
import kit  # noqa: E402
import lines  # noqa: E402
import touring  # noqa: E402

PARTS = {}
for module in (bodywork, front, engine, classic, touring, lines):
    PARTS.update(module.PARTS)

wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = os.path.join(HERE, "..", "parts")
os.makedirs(out, exist_ok=True)
for name, args in PARTS.items():
    if wanted and name not in wanted:
        continue
    start = time.time()
    kit.build_part(name, out_dir=out, **args)
    print("BUILT %s in %.1f s" % (name, time.time() - start))
