# Boda boda models

Built by `source/build.py` (Blender); `source/checks.py` says what they must get right. Run the build
again after changing anything in `source/` or in the files of `assets/people` it reads.

- `boda_parts.glb`: motorcycles, loads, accessories.
- `boda_riders.glb`: drivers and passengers, each posed once. They are the everyday people of
  `assets/people`, thinned, with waistcoats and jackets cut for them.
- `boda_colour.webp`, `boda_normal.png`, `boda_orm.webp`: the atlas of the motorcycles and loads.
- `boda_people.webp`, `boda_people_normal.png`: the atlas of the riders.

`world/traffic/boda_meshes.gd` joins the parts of a variant into one mesh per level of detail, with
up to three surfaces: `body` (atlas and palette, helmets too), `lens` and `people` (the riders).

## Moving the riders: CUSTOM0

Every vertex of those joined meshes carries how far it is above the seat, for a shader that moves the
riders over bumps, in bends and when braking. Read it in `vertex()` as `CUSTOM0` (RGBA8, unorm):

- `CUSTOM0.r`: the driver. 0 at the hips and below, about 0.4 at the chest, 1 at the head and helmet.
- `CUSTOM0.g`: the passenger, the same.

Both are 0 on the motorcycle and its load, on the legs and on the hands (which hold the grips, the
rail or the rider in front, or lie on the thigh); the arms fade from the shoulder to the hand, so a
body can be moved without pulling the hands off. Fallen riders sat on the verge are 0 everywhere.
The helmet is in the `body` surface and the rest of the rider in `people`, so a shader that moves
them belongs on both (`boda.gdshader` and `boda_people.gdshader`), with the same movement.

In the `.glb` files the same value travels where the lamp code goes (UV2.y: 10 to 110 for a driver,
120 to 220 for a passenger); `BodaMeshes` moves it into `CUSTOM0` when it loads them.
