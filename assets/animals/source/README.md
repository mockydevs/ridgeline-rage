# Adding an animal

Every animal is built by code alone: no downloads, scans or photo textures. A kind is a set of files
here named after it, and the shared tools never name an animal.

## Files of a kind `<kind>`

`<kind>.py`, the shape. Axes: +X its right, +Y forward, +Z up, metres, feet on z = 0.

| Name | What it gives |
|---|---|
| `NAME`, `LABEL` | the file's name; the plain name for the json |
| `SOURCES` | the files of this kind, so that a stale build is noticed |
| `MEASURES`, `measure(v, no_tail)`, `sizes(v)` | a real one's sizes (held within 4%), how to measure them, what the json reports |
| `VOXEL`, `BOUNDS`, `RELAX`, `masses()` | the body as blended ellipsoids and cones (`kit.Ell`, `kit.Cone`), each naming its bone |
| `LIMBS`, `FOOT`, `SOLE_RADIUS`, `PIVOT` | the two pairs of legs (joint names, which way the knee bends, side sway), the foot's toe and heel, where the trunk pitches |
| `skeleton()` | `{bone: (parent, head, tail)}`, parents first; legs from `rig.leg_bones` |
| `PARTS`, `parts(mid, top)`, `weigh(part, at)` | the pieces made on purpose (ears, eyes, feet, mane, tail, tusks...), `body` first in `PARTS`, and which bones move them (`None`: as the skin under them) |
| `MID_DROPS` (optional) | parts such as lashes or whiskers that the middle level leaves out |
| `dense_places(v)`, `unwrap_boost(v)`, `SIDE` | where triangles and texels must be many; the side view the far levels wear: (back end, foot, height) |
| `far_pieces(level)` | closed lofts for the `far` and `vfar` levels (tools in `far.py`) |
| `BUDGETS`, `TARGETS`, `BONES`, `SEEDS` | triangles per level, what near and mid aim for, least and most bones, one coat per seed |
| `VIEWS` | where the studio's cameras look (Godot axes) and the size compared with a zebra |

A foot's shape (hoof, round sole, paw) is the masses or the made part on the last bone of the leg, plus
`FOOT`. The sole must have a flat of at least six vertices at z = 0.

`<kind>_coat.py`: `paint(p, normal, part, seed)` gives colour, roughness and hair height per texel;
`hair_height(p, normal, part)` gives the relief for the normal map.

`<kind>_motion.py`: `clips()` gives `{name: (seconds, ground speed, pose)}`, `pose(t)` gives
`(body, feet)` for `rig.assemble_pose`; `stance(name)` says when each foot stands. `FLIGHT` names the
gaits that must leave the ground, `MOST_UP` limits the feet that may be up at once. Bones the rig does
not know (a trunk, eyelids) follow their parent, turned by `body["turns"][bone]`.

A second sex or age is another `<kind>.py` that imports the first and changes what differs; it may set
`COAT` and `MOTION` to reuse those files.

## Build, check, look

    blender --background --factory-startup --python assets/animals/source/build.py -- <kind>
    blender --background --factory-startup --python assets/animals/source/checks.py -- <kind>
    godot --path . --script res://assets/animals/source/studio.gd -- <out folder> <kind> side head group

A kind's model, images and json may weigh 12 MB together (checked). Two optional values help: `JPEG_QUALITY`
(93 if absent) and `KEY_STEP`, `{clip: n}`, which keeps every n-th of the 120 keys a second in a slow clip.
Fast gaits need them all, or the feet slide or dip; the checks show it.

Build options: `keep` leaves the images, `shape <file.glb>` stops at a grey model. Kept images fit only the
unwrap they were painted on, which the checks hold against the hash in the json (`painted`): after any
change of shape, or of Blender's thread count, paint again. Judge the outline in
grey first, then the coat, then the movement. `tests/unit/test_animal_zebra.gd` runs on every kind that
has a json; add the kind's exact budgets and speeds to its table.

## For a kind that needs more

- A kind file with `STAGED = True` can be built in stages when one run is too long: `coat=1` (the first
  coat with the normal and roughness images), `coat=2`, `coat=3`, then `keep`. Its shape is kept between
  runs in the temporary folder, and its coats are painted a piece at a time on a few threads. `checks.py -- <kind> <clip> ...` checks only the clips named.
- A kind file may set `ROUGH_SHRINK`, `PACK` (the island packer's shape method) and `MID_WHOLE` (pieces thinned to one in
  so many, not decimated). `morph` adds the blend shape `short`, and `SHORT` says how much of it each
  coat wears (the lions' manes).
- A motion file may set `KEY_EVERY` (bake a key only every so many frames, by clip). A pose's body may
  also give `lift` and `girdle` (the shoulder blades), `splay`, `tail_world`, `roll`, `drop` and
  `prop` (lying down).
- A kind with `cards(level)`, `card_strips(seed, tall, across)` and `card_normals(points)` wears hair
  cards (the male lion's mane). The top quarter of its coat image holds the hair, cut out by the alpha
  (so the coats are WebP and the json says `cutout`), and the cards' normals are bent in the finished
  file so that they are lit as one soft mass. Each card is a very thin closed solid.
- The last stage can be run in two where a run may not be long: `keep rig` (all made and saved in the
  temporary folder), then `export` (writes the .glb and json).
