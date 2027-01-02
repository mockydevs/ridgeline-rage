# Asset licences

Every third-party asset is listed here before it enters the project.

| Path | Source | Author | Licence | Notes |
|---|---|---|---|---|
| assets/textures/bike/plastic_grain_*.jpg | https://ambientcg.com/a/Plastic012A | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/plastic_grain_worn_*.jpg | https://ambientcg.com/a/Plastic012B | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/plastic_smooth_*.jpg | https://ambientcg.com/a/Plastic010 | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/plastic_scuffed_*.jpg | https://ambientcg.com/a/Plastic018B | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/metal_brushed_*.jpg | https://ambientcg.com/a/Metal009 | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/metal_aluminium_*.jpg | https://ambientcg.com/a/Metal050A | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/metal_iron_*.jpg | https://ambientcg.com/a/Metal041A | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/metal_dark_worn_*.jpg | https://ambientcg.com/a/Metal046B | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/metal_aged_*.jpg | https://ambientcg.com/a/Metal063 | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/metal_gold_worn_*.jpg | https://ambientcg.com/a/Metal048C | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/rubber_*.jpg | https://ambientcg.com/a/Rubber004 | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/seat_vinyl_*.jpg | https://ambientcg.com/a/Leather026 | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/textures/bike/seat_stitched_*.jpg | https://ambientcg.com/a/Leather034C | ambientCG | CC0 1.0 | Resized to 1024 px; colour, normal (OpenGL) and roughness |
| assets/audio/*.wav | `audio/build_sounds.gd`, `audio/club_music.gd` | Made for this project | Project licence | Synthesised in code; no recordings or samples used |
| assets/audio/car_*.wav | `audio/car_synth.gd`, `audio/build_sounds.gd` | Made for this project | Project licence | Synthesised in code; no recordings or samples used |
| assets/audio/trucks/*.wav | `assets/audio/source/trucks.py` | Made for this project | Project licence | Synthesised in code; no recordings or samples used |
| assets/people/props/panga.glb | `assets/people/props/source/panga.gd` | Made for this project | Project licence | Built and painted in code; no third-party material |

## Motion capture (assets/rider/motions)

The clips in `assets/rider/motions/*.res` are converted from the Carnegie Mellon University Graphics Lab
Motion Capture Database (http://mocap.cs.cmu.edu), BVH conversion by Bruce Hahne (cgspeed.com), taken from
the repository `una-dinosauria/cmu-mocap` at commit `09a07f54f3bbb58797325f009282d0b2048a2871`.

**These files are NOT covered by this project's MIT licence.** The motion data is free for use in research
and commercial projects, but may not be resold directly, even in converted form. CMU places no other
restrictions on it, and the BVH conversion adds none.

Acknowledgement requested by CMU: "The data used in this project was obtained from mocap.cs.cmu.edu.
The database was created with funding from NSF EIA-0196217."

The raw files are not part of this repository. `rider/motion/convert_bvh.gd` rebuilds the clips from them.
Changes made: retargeted to a canonical skeleton, filtered, resampled to 60 fps, trimmed or looped, upper
body of get-ups eased into a standing pose, heads lowered in walk, run and sit, feet pinned while planted,
some clips sped up.

| Path (assets/rider/motions/) | CMU clip (subject_trial) |
|---|---|
| getup_front_a.res | 77_16 (ends eased with 111_28) |
| getup_front_b.res | 77_17 (ends eased with 111_28) |
| getup_back_a.res | 111_07 (ends eased with 111_28) |
| getup_back_b.res | 111_08 (ends eased with 111_28) |
| getup_side_a.res | 77_18 (ends eased with 111_28) |
| roll_to_front.res | 111_08 |
| crawl.res | 111_03 |
| walk_slow.res | 07_04 |
| swim_crawl.res | 126_12 |
| swim_breast.res | 126_05 |
| stand_idle.res | 111_28 |
| walk.res | 02_01 |
| walk_easy.res | 82_08 |
| run_loop_a.res | 09_01 |
| run_loop_b.res | 16_35 |
| run_stop_a.res | 104_56 |
| run_stop_b.res | 104_57 |
| stumble_a.res, stumble_b.res | 104_13 |
| stumble_c.res | 91_59 |
| fall_forward.res | 90_16 |
| fall_rug_pull.res | 90_18 |
| limp_loop.res | 77_20 |
| bend_pick_up_a.res | 111_17 |
| bend_pick_up_b.res | 26_09 |
| moto_sit.res | 85_09 |
| punch_a.res, kick_a.res | 111_19 |
| wait_road.res, wait_watch.res | 40_10 |
| wait_late.res, wait_scratch.res | 40_11 |
| wait_stretch.res | 56_02 |
| talk_a.res, talk_b.res, talk_c.res | 19_08 |
| talk_d.res | 18_08 |
| fight_stand.res, fight_jab.res, fight_jab_b.res, fight_cross.res, fight_cross_b.res, fight_hook.res, fight_body.res, fight_body_left.res, fight_duck.res, fight_lean.res | 13_17 |
| fight_hook_left.res | 14_01 |
| fight_chop.res | 80_71 |

| addons/terrain_3d/* | https://github.com/TokisanGames/Terrain3D | Cory Petkovsek, Roope Palmroos and contributors | MIT | Terrain add-on, version 1.1.0; its licence is in addons/terrain_3d/LICENSE.txt |
| world/country/kenya.json (outline of Kenya, neighbours, lakes, main roads) | https://www.naturalearthdata.com/about/terms-of-use/ | Made with Natural Earth | Public domain | Simplified; the roads between the places of the game are drawn along its roads |
| world/mai_mahiu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, detail added, roads and trail cut in |
| world/mai_mahiu/map_data/* (roads, railway, building positions) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/mai_mahiu/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/hells_gate/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, cliffs sharpened, detail added, roads and trail cut in |
| world/places/hells_gate/map_data/* (roads, streams, building positions) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/hells_gate/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/nairobi_park/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, tracks and dams cut in |
| world/places/nairobi_park/map_data/* (roads, streams, dams) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/nairobi_park/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/mai_mahiu_town/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/mai_mahiu_town/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/mai_mahiu_town/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/longonot/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/longonot/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/longonot/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/naivasha/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/naivasha/map_data/* (roads, streams, lake shore, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/naivasha/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kericho/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kericho/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kericho/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/nakuru/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/nakuru/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/nakuru/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/thika_karatina/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/thika_karatina/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/thika_karatina/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/thika_road/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/thika_road/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/thika_road/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/magadi/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/magadi/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/magadi/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/ngong_hills/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/ngong_hills/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/ngong_hills/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/mombasa/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/mombasa/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/mombasa/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/meru_nithi/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/meru_nithi/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/meru_nithi/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/ololokwe/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/ololokwe/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/ololokwe/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/menengai/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/menengai/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/menengai/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/suswa/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/suswa/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/suswa/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/taita/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, detail added, rivers and waterfalls drawn by our own script, roads and trail cut in |
| world/places/taita/map_data/* (roads, houses, woods) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/taita/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kakamega_forest/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, detail added, rivers and waterfalls drawn by our own script, roads and trail cut in |
| world/places/kakamega_forest/map_data/* (roads, houses, woods) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kakamega_forest/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/shimba/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, detail added, rivers, waterfalls, forests, roads and trail drawn by our own script; no map data is used |
| world/places/kilifi/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kilifi/map_data/* (roads, shore, creek, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kilifi/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kwale/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kwale/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kwale/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/narok/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/narok/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/narok/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kisii/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kisii/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kisii/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/marsabit/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/marsabit/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/marsabit/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/maralal/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/maralal/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/maralal/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/eliye/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/eliye/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/eliye/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/lodwar/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/lodwar/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/lodwar/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/watamu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/watamu/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/watamu/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kimana/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kimana/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kimana/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/loitokitok/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/loitokitok/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/loitokitok/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/lamu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/lamu/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/lamu/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kitale/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kitale/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kitale/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/malindi/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/malindi/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/malindi/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/busia/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/busia/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/busia/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/bungoma/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/bungoma/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/bungoma/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kakamega/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kakamega/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kakamega/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/migori/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/migori/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/migori/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/mount_homa/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/mount_homa/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/mount_homa/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/homa_bay_town/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/homa_bay_town/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/homa_bay_town/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/nyahururu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/nyahururu/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/nyahururu/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/nanyuki/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/nanyuki/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/nanyuki/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/isiolo/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/isiolo/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/isiolo/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/garissa/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/garissa/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/garissa/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/rumuruti/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/rumuruti/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/rumuruti/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/bomet/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/bomet/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/bomet/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/nandi_hills/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/nandi_hills/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/nandi_hills/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kajiado/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kajiado/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kajiado/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/machakos/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/machakos/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/machakos/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/wote/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/wote/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/wote/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/siaya/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/siaya/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/siaya/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/taveta/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/taveta/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/taveta/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/mara/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/mara/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/mara/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/region/kilimanjaro.bin | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Taken from the public Terrain Tiles on AWS (elevation-tiles-prod), resampled to 100 m by world/region/source/mountain.js |
| world/places/amboseli/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, marshes, pools, tracks and trail drawn by our own script; no map data is used. Kilimanjaro on the horizon: see world/region/kilimanjaro.bin |
| world/places/diani/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, shore drawn from the same heights, roads and trail cut in |
| world/places/diani/map_data/* (roads, houses, woods) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/diani/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/samburu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, tracks, river and trail drawn from the same heights; no map data is used |
| world/places/aberdares/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail and waterfalls added, tracks, rivers, woods and trail drawn from the same heights; no map data is used |
| world/places/mount_kenya/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail and the summits added, tracks, tarns and trail drawn from the same heights; no map data is used |
| world/places/chyulu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, tracks, woods and trail drawn from the same heights; no map data is used |
| world/places/ruma/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, tracks, woods and trail drawn from the same heights; no map data is used |
| world/places/bogoria/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, lake, track and trail drawn from the same heights; no map data is used |
| world/places/olorgesailie/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/olorgesailie/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/olorgesailie/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kinungi/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kinungi/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kinungi/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/karura/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/karura/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/karura/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kabarnet/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kabarnet/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kabarnet/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/iten/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/iten/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/iten/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/naivasha_town/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/naivasha_town/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/naivasha_town/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/eldoret/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/eldoret/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/eldoret/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/lake_baringo/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/lake_baringo/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/lake_baringo/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/nyeri_muranga/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/nyeri_muranga/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/nyeri_muranga/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kerugoya_embu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kerugoya_embu/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kerugoya_embu/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/salgaa/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/salgaa/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/salgaa/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/athi_river/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/athi_river/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/athi_river/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/voi_taru/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/voi_taru/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/voi_taru/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/kibwezi_tsavo/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/kibwezi_tsavo/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/kibwezi_tsavo/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/places/salama_emali/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Resampled, evened out, detail added, roads and trail cut in |
| world/places/salama_emali/map_data/* (roads, streams, houses) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/places/salama_emali/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/park/skyline.json (towers of the city, line of the railway) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Boxes and heights only, names and tags removed; see world/park/LICENSE.md. **Not covered by the MIT licence** |
| world/cities/kisumu/map_data/* (heights) | https://www.usgs.gov/centers/eros (SRTM 1 arc-second) | U.S. Geological Survey / NASA | Public domain | Credit: U.S. Geological Survey. Taken from the public Terrain Tiles on AWS (elevation-tiles-prod), resampled, smoothed |
| world/cities/kisumu/map_data/* (streets, railway, building outlines, areas) | https://www.openstreetmap.org/copyright | © OpenStreetMap contributors | ODbL 1.0 | Geometry only, names and tags removed; see world/cities/kisumu/map_data/LICENSE.md. **Not covered by the MIT licence** |
| world/mai_mahiu/textures/hardpack_*.webp | https://ambientcg.com/a/Ground103 | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/murram_*.webp | https://ambientcg.com/a/Ground085 | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/gravel_*.webp | https://ambientcg.com/a/Gravel032 | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/litter_*.webp | https://ambientcg.com/a/Ground106 | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/rock_wall_*.webp | https://ambientcg.com/a/Rock061 | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/tarmac_*.webp | https://ambientcg.com/a/Asphalt025C | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/dust_*.webp | https://ambientcg.com/a/Ground079S | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| world/mai_mahiu/textures/rock_ledge_*.webp | https://ambientcg.com/a/Rock049 | ambientCG | CC0 1.0 | Resized to 1024 px; colour shifted and shaded by its occlusion map, height in alpha; normal (OpenGL) with roughness in alpha |
| assets/rider/human_base.npz, human_woman.npz (and the bodies inside assets/rider/rider.glb, rider_woman.glb) | https://extensions.blender.org/add-ons/mpfb/ (MPFB 2.0.18) | MakeHuman community | CC0 1.0 | Base mesh, shape targets, rig and weights bundled with MPFB, mixed and re-posed by assets/rider/make_human.py; the add-on's GPL code is not shipped. Terms: https://github.com/makehumancommunity/mpfb2/blob/master/LICENSE.md |
| assets/rider/rider.glb, rider_woman.glb | Made for this project by assets/rider/build_rider.py | Ridgeline Rage contributors | MIT | Riding gear, helmet, boots and generated fabric textures; body as above |
| assets/plants/* | `assets/plants/source/build.py` | Made for this project | MIT | Plant and rock models and textures, painted and modelled by the scripts; no downloads or scans |
| assets/icon.svg, installer/icon.ico | Drawn for this project | Ridgeline Rage contributors | MIT | Game icon |
| assets/people/* | https://www.makehumancommunity.org (system assets), built by `assets/people/source/build_people.py` | MakeHuman community | CC0 1.0 | Everyday people: bodies, faces, skins, hair, clothes and shoes shaped, fitted and dyed by the script; the life jacket is made for this project |
| assets/people/designed_*, sneakers_* and the colours of some clothes and hair | OpenAI ImageGen, laid on the figures by `assets/people/source/likeness.py` and `build_people.py` | Generated for this project | MIT | Faces, skins, trainers and cloth of invented adults; no real people, no brands. The skins `designed_deep`, `designed_elder`, `designed_shaven`, `designed_bald`, `designed_umber` and `designed_honey` are mixed by `mixing.py` from these and MakeHuman's CC0 skins |
| assets/signs/shop_signs.png | `world/city/source/make_signs.gd` | Made for this project | MIT | Painted shop boards that name a trade and no business |
| assets/buildings/nairobi_signs.png, shop_windows.jpg | `world/city/source/paint_nairobi_signs.py`, `photograph_shops.gd` | Made for this project | MIT | Shop boards with invented names, and rooms built and photographed by the script; the shirts on the stands are those of assets/people |
| assets/boats/* | See `assets/boats/LICENSE.md` | See there | CC0 1.0 | Wood and paint surfaces of the boats, resized |
| assets/vehicles/* | `assets/vehicles/source/build.py` | Made for this project | MIT | Road vehicle models, their shared atlas, artwork and lettering, all made by the scripts; original shapes, invented number plates, no brands, downloads or scans |
| assets/boda/* | `assets/boda/source/build.py` | Made for this project; riders from assets/people | MIT, riders CC0 1.0 | Motorcycle taxi models, their loads and accessories, atlas and lettering made by the scripts; riders are the CC0 MakeHuman people of assets/people, posed and thinned, with their pictures packed into boda_people.webp and waistcoats and jackets made by the scripts. Original shapes, invented badges and number plates, no brands, downloads or scans |
| assets/traffic_people/* | `assets/traffic_people/source/build.py` | Made for this project; figures from assets/people | MIT, figures CC0 1.0 | Drivers and passengers of the traffic vehicles: the CC0 MakeHuman people of assets/people, posed, thinned and belted by the script; drawn with the boda riders' pictures |
| assets/vehicles/cabins/* | `assets/vehicles/source/cabins.py`, `hands.py` | Made for this project; the hands and `skin_*.jpg` are from the MakeHuman community (makehumancommunity.org) | MIT; hands and skin pictures CC0 1.0 | Car cabins made by script; the driver's hands and forearms cut from the game's people (assets/people) and posed by `hands.py`; no downloads |
| assets/people/hairdos/*, assets/people/box_braids*.jpg, assets/people/dense_curls*.jpg | made for this game by assets/people/source/make_hair.gd | Ridgeline Rage | as the game | Built on the heads, curls and shoes of assets/people (CC0 1.0) |
| assets/vehicles/surfaces/* | OpenAI ImageGen and Godot material baking | Generated for this project | MIT | Original automotive surface samples, derived tangent normals and roughness, illustrative navigation and instrument backdrops |
| assets/stages/* | `assets/stages/source/build.py` | Made for this project | MIT | Boda boda stage models, atlas, paving textures and printed boards, all made by the scripts; the raised name is set in Blender's built-in font; no brands, downloads or scans |
| assets/journeys/* | Pictures taken in the game itself | Made for this project | MIT | One view of each place, shown while the player travels there |
| world/mai_mahiu/clouds.png | Generated by bake_clouds.gd | Ridgeline Rage contributors | MIT | Original procedural sky panorama |
| assets/market/* (from Poly Haven `bananas`, 1k) | https://polyhaven.com/a/bananas | Alexander Shulha | CC0 1.0 | Mesh thinned, packed into the stalls' atlas and meshes |
| assets/market/* (from Poly Haven `food_avocado_01`, 1k) | https://polyhaven.com/a/food_avocado_01 | Oliver Harries | CC0 1.0 | Mesh thinned; colour repainted green, normal and roughness kept |
| assets/market/* (from Poly Haven `lemon`, 1k) | https://polyhaven.com/a/lemon | Kuutti Siitonen | CC0 1.0 | Mesh thinned, packed into the atlas |
| assets/market/* (from Poly Haven `food_lime_01`, 1k) | https://polyhaven.com/a/food_lime_01 | Oliver Harries | CC0 1.0 | Mesh thinned, packed into the atlas |
| assets/market/* (from Poly Haven `yellow_onion`, 1k) | https://polyhaven.com/a/yellow_onion | Kuutti Siitonen | CC0 1.0 | Mesh thinned, packed into the atlas; also retinted as a red onion |
| assets/market/* (from Poly Haven `sweet_potato`, 1k) | https://polyhaven.com/a/sweet_potato | Jan Martens | CC0 1.0 | Mesh thinned, packed into the atlas |
| assets/market/* (from Poly Haven `food_ginger_01`, 1k) | https://polyhaven.com/a/food_ginger_01 | Oliver Harries | CC0 1.0 | Mesh thinned, packed into the atlas |
| assets/market/* (from Poly Haven `weathered_brown_planks`, 1k) | https://polyhaven.com/a/weathered_brown_planks | Dimitrios Savva, Rico Cilliers | CC0 1.0 | Strips cut out, stained and darkened at the edges |
| assets/market/* (from Poly Haven `eucalyptus_bark`, 1k) | https://polyhaven.com/a/eucalyptus_bark | Charlotte Baglioni | CC0 1.0 | Resized, knots painted on |
| assets/market/* (from Poly Haven `rough_linen`, 1k) | https://polyhaven.com/a/rough_linen | colormass, Rico Cilliers | CC0 1.0 | Resized and retinted as shirt cloth and sacking; its weave also in the striped canvas |
| assets/market/* (from Poly Haven `rusty_corrugated_iron`, 1k) | https://polyhaven.com/a/rusty_corrugated_iron | Charlotte Baglioni | CC0 1.0 | Resized to 512 px |
| assets/market/* (from Poly Haven `denim_fabric`, 1k) | https://polyhaven.com/a/denim_fabric | Rob Tuytel | CC0 1.0 | Resized to 256 px |
| assets/market/* (everything else) | `assets/market/source/paint.gd`, `build.gd` | Made for this project | MIT | Market stall meshes and atlases, painted and modelled by the scripts: fruit, vegetables, fish, printed cloths, price boards; no brands or writing but hand-painted prices |
| assets/animals/* | `assets/animals/source/build.py` | Made for this project | MIT | Animal models, coats, rigs and movements, all made by the project's own code; no downloads, scans or photo textures |
