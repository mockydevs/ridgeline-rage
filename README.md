# Ridgeline Rage

An open-world adventure in Kenya. Ride, drive and explore real places, from the cliffs of the Rift Valley to the streets of Kisumu, Mombasa and Nairobi, and choose for yourself what to do there: travel, work, meet people, watch animals, race or fight. Built with Godot 4.8. Free and open source.

**Status: early prototype.** The open world is the goal, not yet the game you can download. Today there are two real places, the Mai Mahiu escarpment and the gorge of Hell's Gate, where you can ride, drive and race three computer rivals. Cities, more places and the journeys between them are being added step by step: [the open world](docs/TEMBEA_KENYA.md) says where the game is going, and the [game plan](docs/GAME_PLAN.md) holds the details.

## What works today
- **The Mai Mahiu escarpment**: a 4.7 km trail that drops 421 m, on land built from real height and map data, through the green bush, tall grass and boulders that grow there
- **Hell's Gate gorge**: 5.1 km from the dry plain down between red cliffs, on the real shape of the land; race it, ride it freely or drive it
- **A race against three computer rivals**, each with their own character, who ride by the same physics as you: easy, normal or hard
- **Basic combat**: punch, kick, shove and block at speed
- **Traffic on the real roads**: more than twenty kinds of lorry, bus, matatu, car and pickup, most of them modern, that keep left, crawl uphill and react to you
- **Boda stages** where riders wait under their shelters with passengers and loads, and tarmac with worn lane markings, faded edges and guard rails
- **Twelve bikes**, from a 125 to a 1000 cc twin and an electric one, each with its own weight, engine, sound and handling
- **A garage** to change parts, paint, graphics and race number, and to see what each part does
- **Riding physics**: grip that depends on the ground, suspension, clutch and gears, wheelies, slides and jumps
- **A rider** who moves with the bike, falls off, gets up and rides on
- **A test park** with hills, berms, jumps and different surfaces to practise on
- **Driving**: a saloon and a pickup to take along the roads, in the traffic, by day, at dusk or at night

## In progress
- Rivals who choose when to fight
- More real places in Kenya: Kisumu first of the cities, then the lake and its islands, and Mount Longonot
- Seeing the road from behind the wheel, and engine sounds of their own for cars and lorries
- Map packs that anyone can make

## Play it
Every change to the game builds a fresh Windows installer. You need a free GitHub account to download it for now.

1. Open the [latest installer builds](https://github.com/mockydevs/ridgeline-rage/actions/workflows/installers.yml?query=branch%3Amain+is%3Asuccess) and click the newest one.
2. Under **Artifacts**, download **RidgelineRage-Windows-Setup** and unzip it.
3. Run `RidgelineRage-Setup`. It needs no administrator password. To update, run a newer one: your bikes and settings are kept.

Windows may say it protected your PC, because the installer is not signed yet. Choose **More info**, then **Run anyway**.

**You need** 64-bit Windows 10 or 11 and a graphics card that supports Vulkan or Direct3D 12. We build and test on an RTX 3050 laptop. There is a **RidgelineRage-Linux** download in the same place, which has had less testing. A macOS version will come later.

## Controls
| | Keyboard | Gamepad |
|---|---|---|
| Throttle | W | Right trigger |
| Brakes | S | Left trigger |
| Rear brake only | Space | A |
| Steer | A / D | Left stick |
| Lean forward / back | Up / Down | Left stick |
| Gear up / down | Shift / Ctrl | D-pad up / down |
| Get up, or start again | Backspace | Back |
| Change bike (free ride) | N / P | D-pad left / right |
| Punch left / right (hold to kick) | Q / E | LB / RB |
| Block | F | B |
| Headlamp: tap to flash, hold for high / low beam | L | Right stick press |
| Indicate left / right | Z / C | X / Y |
| Hazard lights | X | Left stick press |
| Riding help (assist level) | T | |
| Jump to a place on the map (free ride) | 1 to 9, 0 | |
| Pause, garage and main menu | Esc | Start |

In a car ("Travel by" on the start screen):

| | Keyboard | Gamepad |
|---|---|---|
| Accelerate / brake, again when stopped to reverse | W / S | Right / left trigger |
| Steer | A / D | Left stick |
| Handbrake | Space | A |
| Headlamps: tap to flash, hold for high / low beam | L | Right stick press |
| Indicate left / right, hazards | Z / C, X | X / Y, left stick press |
| Horn | H | B |
| Change view | V | RB |
| Back on the road | Backspace | Back |

## Work on it
1. Install [Git LFS](https://git-lfs.com/) before cloning: the models, sounds and textures are stored there.
2. Install [Godot 4.8](https://godotengine.org/download/) (standard version).
3. Open `project.godot` and press F5.

Run the tests:
```
GODOT=/path/to/godot bash tests/run_tests.sh
```

`main` is protected: work on a branch and open a pull request. The `tests` check must pass. Read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Licences
The code is under the [MIT licence](LICENSE). Models, sounds, textures and motion clips have their own licences, listed in [ASSET_LICENSES.md](ASSET_LICENSES.md).
