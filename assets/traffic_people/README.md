# People in the traffic

The drivers and passengers of the cars, matatus, lorries, buses and tuktuks. They are the figures of
`assets/people`, posed and thinned by the code of the boda riders (`assets/boda/source`) and drawn
with the riders' pictures (`assets/boda/boda_people.webp`); nothing is copied here.

- `source/build.py`: `traffic_people.glb` and `people.json`, one posed figure per name and level of
  detail (at most 2500, 500 and 60 triangles). `wheel_*` and `bars_*` drive, `front_*` sit belted
  beside the driver, `lap_*` and `hold_*` are the other passengers.
- `source/seats.py`: `seats.json`, the seats of every vehicle, read from `assets/vehicles/source`.

`world/traffic/traffic_people.gd` seats them and joins everyone in one vehicle into one mesh, so that
a vehicle costs one draw call more. Near figures are drawn to 14 m, middle ones to 45 m (past that
the windows are solid), and only the open tuktuk goes on to 130 m with the far ones. During a ride
the joining is done on a worker, one filling at a time, and a vehicle goes without people until
theirs is ready; without a screen (the tests) it is done at once.

Buses and coaches have seats of their own shape, drawn whether taken or not (`bus_seat` in
`assets/vehicles/source/parts.py`), a deck under them and a plain ceiling, far wall and rear wall.

The skins are those of `assets/people`, most of them taken deeper when the atlas is painted
(`SKINS` in `assets/boda/source/folk.py`); no face is new.

## When to build again

When `assets/people` changes, in this order, each with `blender --background --factory-startup
--python`: `assets/boda/source/build.py` (which paints the pictures), then `source/build.py` here.
When a vehicle's seats change: `source/seats.py`.

The vehicle models no longer have sitters of their own, except `saloon_new` and `pickup_new`.

## Moving them: CUSTOM0

As on the boda riders (`assets/boda/README.md`): `CUSTOM0.r` is how far a point of a driver is above
his hips, `CUSTOM0.g` the same for a passenger; 0 at the hips and below, 1 at the head; the hands and
legs are 0. `assets/boda/boda_people.gdshader` moves a point by that much of the instance uniform
`sway` (metres to the right, back and up at head height), which `VehicleView` sets from the body's
springs (`BodySprings`): at most 6 cm aside and 7 cm forward.

## Seeing them

`VehicleView` leaves a third of the model's tint in the traffic's windows (buses and coaches: 0.65 of the glass,
whatever the model says),
blended premultiplied so that the reflections stay. The riders' shader has a `fill` light for those under
a roof: 0.3 by day, 0.07 at dusk, none at night.
