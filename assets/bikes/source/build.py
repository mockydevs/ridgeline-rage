"""Builds the sculpted parts into ../parts.

    blender --background --factory-startup --python assets/bikes/source/build.py -- [part ...]
"""
import glob
import importlib
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import bodywork  # noqa: E402
import classic  # noqa: E402
import engine  # noqa: E402
import engine_kit  # noqa: E402
import front  # noqa: E402
import kit  # noqa: E402
import lines  # noqa: E402
import touring  # noqa: E402

PARTS = {}
for module in (bodywork, front, engine, classic, touring, lines):
    PARTS.update(module.PARTS)
# Engines, exhausts and frame castings: any file of that name that offers parts.
for path in sorted(glob.glob(os.path.join(HERE, "engine_*.py")) + glob.glob(os.path.join(HERE, "exhaust*.py")) + glob.glob(os.path.join(HERE, "frame*.py"))):
    module = importlib.import_module(os.path.splitext(os.path.basename(path))[0])
    PARTS.update(getattr(module, "PARTS", {}))

wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = os.path.join(HERE, "..", "parts")
os.makedirs(out, exist_ok=True)
for name, args in PARTS.items():
    if wanted and name not in wanted:
        continue
    start = time.time()
    args = dict(args)
    final = args.pop("final", None)
    kit.build_part(name, out_dir=out, **args)
    if final:
        engine_kit.limit_bake(os.path.join(out, name + "_bake.png"), final)
    print("BUILT %s in %.1f s" % (name, time.time() - start))
