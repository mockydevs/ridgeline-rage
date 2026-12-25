# Ridgeline Rage

An open-world adventure in Kenya. Ride, drive and explore real places, from the cliffs of the Rift Valley to the streets of Kisumu, Mombasa and Nairobi, and choose for yourself what to do there: travel, work, meet people, watch animals, race or fight. Built with Godot 4.8. Free and open source.

**Status: early prototype.** The open world is the goal, not yet the game you can download. Today there are three real places, the Mai Mahiu escarpment, the gorge of Hell's Gate and Nairobi National Park, where you can ride and drive; in the first two you can race three computer rivals. Cities, more places and the journeys between them are being added step by step: [the open world](docs/TEMBEA_KENYA.md) says where the game is going, and the [game plan](docs/GAME_PLAN.md) holds the details.

## What works today
- **The Mai Mahiu escarpment**: a 4.7 km trail that drops 421 m, on land built from real height and map data, through the green bush, tall grass and boulders that grow there
- **Hell's Gate gorge**: 5.1 km from the dry plain down between red cliffs, on the real shape of the land; race it, ride it freely or drive it
- **Nairobi National Park**: 4 x 4 km of plains with the city's towers on the horizon; drive the game tracks past prides of lions and herds of zebra, and stay in the car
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
Free, and no account is needed. Every improvement to the game becomes a new version here by itself, after it has been installed and played by our test machines.

| Your computer | Download the newest version |
|---|---|
| **Windows** 10 or 11, 64-bit | [**RidgelineRage-Windows-Setup.exe**](https://github.com/mockydevs/ridgeline-rage/releases/latest/download/RidgelineRage-Windows-Setup.exe) |
| **Mac** with an Apple chip (M1 or newer) | [**RidgelineRage-Mac.dmg**](https://github.com/mockydevs/ridgeline-rage/releases/latest/download/RidgelineRage-Mac.dmg) |
| **Linux**: Ubuntu, Debian, Mint | [**RidgelineRage-Linux.deb**](https://github.com/mockydevs/ridgeline-rage/releases/latest/download/RidgelineRage-Linux.deb) |
| **Linux**: any other | [**RidgelineRage-Linux.tar.gz**](https://github.com/mockydevs/ridgeline-rage/releases/latest/download/RidgelineRage-Linux.tar.gz) |

Each is about 400 MB. [All versions](https://github.com/mockydevs/ridgeline-rage/releases), with what changed.

**The first start.** The installers are not signed yet, so your computer warns you:
- **Windows:** run the file. At "Windows protected your PC" choose **More info**, then **Run anyway**. It needs no administrator password.
- **Mac:** open the file and drag the game onto **Applications**. Start it once and close the warning, then open **System Settings**, **Privacy & Security**, and choose **Open Anyway**.
- **Ubuntu, Debian, Mint:** `sudo apt install ./RidgelineRage-Linux.deb` in the folder of the download. The game is then in your menu.
- **Other Linux:** unpack the file and run `RidgelineRage.x86_64`.

**To update,** install the newer version over the old one. Your bikes, progress and settings are kept.

**You need** a graphics card that supports Vulkan, Direct3D 12 or Metal. We build and test on a Windows laptop with an RTX 3050. The Mac and Linux versions are started and ridden by test machines without a screen, but have been played much less by people: [tell us](https://github.com/mockydevs/ridgeline-rage/issues) how it runs on yours.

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
