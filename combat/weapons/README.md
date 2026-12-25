# Weapons Catalog & Ballistics (`combat/weapons/`)

Standalone, data-driven weapon module built to support the Kenya open-world story (`FIGHTING.md`, `CROWDS.md`, `TEMBEA_KENYA.md`) without touching `combat/melee.gd`, `world/people/panga.gd`, or `world/people/wound.gd`.

All names are invented (no real weapon brands or military designations). Core baselines match `FIGHTING.md`:
- `fists`: 12 dmg, 2/s, 1.0 m
- `bakora` / `panga`: 34 dmg, ~1.2/s, 1.6 m (`panga` has `is_bladed = true`, `wound_depth = 0.82`)
- `service_pistol`: 25 dmg, 12+1 rd, 3/s, 40 m eff
- `service_rifle`: 30 dmg, 30+1 rd, 7/s (420 rpm), 150 m eff
- `pump_shotgun`: 9 x 8 dmg, 6+1 shells, 1/s, 20 m eff

## Files
- `weapon_def.gd`: static typed weapon spec (`WeaponDef`).
- `weapon_catalog.gd`: 16 story-grounded weapons across slots 1–4 (`WeaponCatalog`).
- `weapon_state.gd`: live per-weapon state — tactical (+1) & empty reload, shell-by-shell interruptible shotgun loading, burst fire, recoil, spread bloom, stance/run accuracy (`WeaponState`).
- `ballistics.gd`: exponential drag speed/flight time, gravity drop, distance falloff, hit-zone multipliers (`HEAD x2`, `TORSO x1`, `ARM x0.75`, `LEG x0.6`), armor mitigation, material penetration, and arc raycast tracing (`Ballistics`).
- `weapon_loadout.gd`: slots 1–4, shared ammo reserves with carry caps, bought-vs-found persistence (`remove_found_weapons()` for capture/KO), and validated save/load (`to_dict()` / `from_dict()`).
- `weapon_audio.gd`: zero-asset procedural 3D weapon sound synthesizer (`AudioStreamWAV` cached statically, attenuated to `def.audible_radius_m`, plus dry-fire, reload, bolt, pump, and material impact sounds).
- `weapon_effects.gd`: pooled muzzle flash, tracer streaks, flare glow, subtle material impact puffs (no gore per `FIGHTING.md`), and spring-damped `CameraKick`.
- `weapon_pickup.gd`: dropped weapons (`40 s` despawn), story supply crates (`farm_cache`, `market_stall`, `workshop_tool`, `boat_house`, `pier_locker`, `police_roadblock`, `smuggler_drop`, `watchtower`, `armoury`), and buyable shop displays (`is_bought = true`).
- `weapon_controller.gd`: single drop-in `Node3D` combining `WeaponLoadout`, `WeaponState`, `Ballistics`, `WeaponAudio`, and `WeaponEffects` (signals: `fired`, `hit`, `dry_fired`, `reloaded`, `weapon_changed`, `mode_changed`, `hud_changed`).
- `weapon_hud.gd`: compact bottom-right dark-glass readout + spread-reactive center reticle driven purely by `hud_snapshot()`.

## Roster (16 weapons)
| Slot | ID | Name | Role | Ammo | Damage | Eff. Range | Audible |
|---|---|---|---|---|---|---|---|
| 1 | `fists` | Bare Fists | Unarmed brawling | — | 12 | 1.0 m | 8 m |
| 1 | `rungu` | Rungu Club | Fast blunt knock-down | — | 28 | 1.15 m | 12 m |
| 1 | `bakora` | Hardwood Staff | Long-reach blunt stick | — | 34 | 1.60 m | 14 m |
| 1 | `panga` | Panga Machete | Edged blade (`is_bladed`) | — | 34 | 1.60 m | 13 m |
| 1 | `pipe_wrench` | Heavy Spanner | Garage stagger tool | — | 38 | 0.95 m | 18 m |
| 2 | `pepper_spray` | Pepper Spray | Non-lethal OC burst | `pepper` | 4 | 3.5 m | 6 m |
| 2 | `shock_baton` | Stun Baton | Non-lethal electric baton | `charge` | 16 | 1.15 m | 10 m |
| 2 | `compact_9mm` | Makutano 9 Compact | Concealed backup 9mm | `9mm` | 21 | 25 m | 155 m |
| 2 | `service_pistol` | Askari 9 Service | Duty semi-auto sidearm | `9mm` | 25 | 40 m | 195 m |
| 2 | `suppressed_pistol` | Kivuli 9 Quiet | Subsonic stealth pistol | `9mm` | 23 | 35 m | 42 m |
| 3 | `double_barrel` | Shamba 12 Double | Break-action farm shotgun | `12ga` | 10 x 8 | 18 m | 240 m |
| 3 | `pump_shotgun` | Bandari 12 Pump | Breaching pump shotgun | `12ga` | 9 x 8 | 20 m | 255 m |
| 3 | `compact_smg` | Mbweha 9 SMG | Select-fire close carbine | `9mm` | 19 | 45 m | 200 m |
| 4 | `service_rifle` | Ndovu 556 Carbine | Military patrol rifle | `5.56mm` | 30 | 150 m | 220 m |
| 4 | `marksman_rifle` | Kilele 762 Bolt | Long-range bolt rifle | `7.62mm` | 72 | 350 m | 340 m |
| 4 | `flare_pistol` | Pwani Flare | Maritime signal/distraction | `flare` | 18 | 75 m | 320 m |

## Integrating with `Melee`, `Vitals`, `Wound`, and `Alarm`
- Feed `WeaponDef.wind_s`, `strike_s`, `land_share`, `recover_s`, `reach_m`, and `damage` directly into melee swing timing.
- When `shot["is_bladed"]` is true, pass `def.wound_depth` to `Wound.cut()`.
- When `shot["ok"]` is true, feed `shot["audible_radius_m"]` into guard hearing checks and `shot["wanted_weight"]` into `Alarm.raise()`.
- Use `Ballistics.trace_shot()` for projectile hits, passing each collider's surface material if available, then apply `Ballistics.damage_at()` to `target.vitals.hit()`.
- Call `loadout.remove_found_weapons()` when the player is caught/downed on the island base.
