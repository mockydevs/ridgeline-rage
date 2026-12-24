# Ridgeline Rage (working title): full game plan

An open-world adventure in Kenya, for Windows, macOS and Linux.
Plan date: 23 December 2026, direction changed on 24 December 2026.

**The game is an open-world adventure**, not a racing game. The world comes first: real places and cities, open from the start, and travel between them by bike, car, train or on foot. Racing and fighting are among the things you can do in it. [TEMBEA_KENYA.md](TEMBEA_KENYA.md) describes that world and leads; where the two differ, it counts. Sections written for the earlier racing game stay the plan for the bikes, races, people and missions inside the world.

## 1. The game in one page

You arrive in Kenya with a bike and little money, and the country is open. Ride or drive where you like, stop where something catches your eye, and get out and walk. Carry parcels and passengers, follow a story, visit a park, learn a city's streets, or enter a race. What you do earns money and a name: people, rivals and police remember it.

| You can | Section |
|---|---|
| Explore real places and cities, and travel between them | [TEMBEA_KENYA.md](TEMBEA_KENYA.md) |
| Work, take on missions and follow stories | 7B, TEMBEA_KENYA.md |
| Live among people with their own days, thieves and police | 7D |
| Survive in the wild | 7C |
| Race and fight | below, 6 and 7 |
| Do it with other players | 7A |

### Racing and fighting

Down mountain trails you race against rivals who punch, kick and shove. The trail is as dangerous as they are: loose gravel, mud, rock steps, cliffs, jumps and weather.

**Classic elements we build on:** fighting while racing, grabbing weapons, rival grudges, police pressure, prize money, and running back to your bike after a crash.

**What makes ours better:**

| Area | Classic arcade approach | Ours |
|---|---|---|
| Ground | Flat road, same grip everywhere | Real 3D mountain terrain; grip changes by surface and weather |
| Bike | Sprite or simple arcade movement | Simulated suspension, tyres, engine, gears and weight transfer |
| Rider | Fixed animations | Rider shifts weight, absorbs bumps, and falls as a physical body |
| Route | One road | Branching trails: safe and long, or risky and short |
| Hits | Health bar | Hits push the bike; a kick on a cliff edge matters more than one on a flat |
| Rivals | Scripted | Drive the same physics as you, and remember who hit them |

**Design pillars.** Every feature must serve at least one:
1. You choose where to go: turn off any road, stop anywhere, and nothing scolds you.
2. A Kenyan recognises it: true streets, hills, plants, light and life.
3. The world goes on without you, and remembers what you did.
4. Every vehicle feels heavy, alive and learnable.
5. The land is an opponent, and every fight changes a race.
6. Crashes are spectacular, and you are back on the road in seconds.

**Legal line:** original name, characters, bikes, tracks and music. No Road Rash names or content, and no real motorcycle brands or logos without a licence. The final title needs a trademark check.

## 2. Scope

### Version 1.0
The list below was written for the racing game and still holds for bikes, trails, races and combat. The world, cities, travel and their order are in [TEMBEA_KENYA.md](TEMBEA_KENYA.md). Which of them 1.0 must have is still to be decided.

- 3 regions built from real Kenyan land: the Mai Mahiu escarpment, the Kericho tea highlands, and Mount Kenya, each about 4 x 4 km, plus Karura Forest as a small, calm area
- 12 trails (4 per region), about 4-8 km each, with reverse, weather and time-of-day variants
- 12 bikes with distinct handling, 47 or more parts, and full customization
- Races of 8 riders (you and 7 rivals), from a cast of 12 named rivals
- Career, quick race, time trial and free ride
- **Live online play:** shared free-roam servers and online races with real players (section 7A)
- Combat: punch, kick, shove, block, 4 weapons, weapon stealing
- **Dynamic missions:** deliveries, passengers, challenges, getaways and shared events, alone or with other players (section 7B)
- **Player chat and race challenges** in free roam
- **A living world:** people with daily routines, bike thieves, and police who react to what you do (section 7D)
- **Wild danger zones** with breakdowns, predators and survival (section 7C)
- **Mid-air tricks** that earn money and points, with a real risk of crashing (section 6A)
- Mountain patrol who chase and can arrest you
- **Map packs:** new maps can be added after release, by us or by players (section 8A)
- Gamepad and keyboard, remappable; graphics presets; saves

### Not in 1.0
- Very large online worlds (hundreds of players in one place), voice chat, ranked seasons
- Consoles and phones, every kilometre of Kenya at real size, long story cutscenes, in-game track editor (the map kit in section 8A runs in the Godot editor)

### Honest quality target
Large-studio games are made by hundreds of people over years. We can match them on **handling, physics and responsiveness**, because those come from engineering and tuning. Characters will also show their faces when the helmet is off, which is the hardest thing to make convincing. We will not match them on the amount of hand-made art, motion capture or facial animation. The plan therefore puts effort into physics and movement, and uses choices that look realistic at low cost: photo-scanned materials, good lighting, and riders in full helmets and goggles, which avoids unconvincing faces.

## 3. Engine decision

### Reference hardware
A mid-range gaming laptop with 8 CPU cores and **4 GB of video memory**. The video memory is the main limit.

### Comparison
| | Godot 4.8 | Unity | Unreal Engine 5 |
|---|---|---|---|
| Fit with this GPU | Good | Good to fair | Poor: Epic recommends 8 GB or more |
| Best possible visuals | Good | Very good | Best |
| Physics | Jolt, built in | PhysX | Chaos |
| Export to all 3 systems | Yes; Mac builds can be made from Windows | Yes; needs extra modules | Mac builds need Xcode, so a Mac |
| How much can be reviewed and tested as text | Most: scenes and code are plain text | Much | Least: many assets are binary and editor-only |
| Cost | Free, MIT licence, no royalty | Free under $200K revenue/funding | Royalty reported as 5% above $1M; confirm with Epic |

### Decision: Godot 4.8 (stable, released 10 December 2026)
It runs well on the reference hardware, exports to all three systems, costs nothing, and keeps scenes and code as plain text that is easy to review and test. What we give up is Unreal's top-end visuals.

Changing engine after Milestone 2 means starting most of the work again.

### Supporting tools
| Need | Tool | Note |
|---|---|---|
| Terrain | Terrain3D 1.1.0 (MIT) | Release notes list Godot 4.5-4.8+ and all three systems |
| Modelling | Blender | Needs a proper install |
| Code | GDScript with static types | Move a hot spot to C++ only if profiling proves the need |
| Versions | Git + Git LFS | Large files go through LFS |
| Builds | GitHub Actions | Builds and launches on all 3 systems |

## 4. Bike physics

This is the heart of the game and gets built first, on plain grey terrain. Godot's stock vehicle is meant for cars, so we write our own motorcycle model on top of a Jolt rigid body.

### 4.1 Structure
- One rigid body for the bike, with the rider's mass as a movable weight on top
- Two simulated wheels, each with its own suspension, spin speed and tyre
- Physics at 120 steps per second, with smoothing between steps for display
- Each wheel samples the ground with several rays across its arc. A single ray would miss rock edges.

### 4.2 Starting values (a 450-class enduro)
| Quantity | Start value |
|---|---|
| Bike / rider mass | 110 kg / 75 kg |
| Wheelbase | 1.48 m |
| Combined centre of mass height | about 0.90 m |
| Wheel radius front / rear | 0.34 / 0.33 m |
| Suspension travel front / rear | 0.30 / 0.31 m |
| Spring rate at each wheel | about 9,000 N/m, giving about 0.10 m of sag |
| Damping compression / rebound | about 600 / 875 N·s/m |
| Engine | about 48 Nm at 7,000 rpm; about 40 kW at 9,000 rpm |
| Gears | 5; overall ratio about 21.5 in first to 8.2 in fifth |
| Top speed | about 145 km/h |

These are engineering estimates to start tuning from, not measurements of a real model.

### 4.3 Forces, each step
1. **Suspension:** spring + separate compression and rebound damping + a progressive bump stop. A 3 m drop carries far more energy than the springs alone can store, so the bump stop, damping and rider's legs must share it.
2. **Tyres:** grip from slip ratio and slip angle, using a simplified Magic Formula curve. Braking and cornering share one grip budget, so braking hard mid-corner slides the bike.
3. **Drivetrain:** throttle → torque curve → clutch → gear → rear wheel. Wheelspin, engine braking and rev limiter follow naturally.
4. **Brakes:** separate front and rear. Too much front lifts the rear wheel or washes out the front.
5. **Weight transfer:** results from the geometry. With these values the front lifts at about 0.8 g, so first gear can wheelie.
6. **Air drag and rolling resistance**, with resistance set by surface.
7. **In the air:** rider lean and wheel spin change pitch: throttle raises the nose, rear brake drops it.

### 4.4 Balance and steering
A real motorcycle falls over without constant correction, which is unplayable on a gamepad. Instead:
- The stick sets a **target lean**. The physically correct lean is `atan(v² / (r·g))`.
- A controller applies limited torque towards that lean. The limit is what allows real crashes: beyond it, the bike goes down.
- At low speed the stick turns the bars directly; at higher speed it blends into lean with a brief countersteer.
- Three assist levels: **Arcade, Standard, Simulation**. They change help, not the underlying physics.

### 4.5 Surfaces
| Surface | Peak grip (start) | Behaviour |
|---|---|---|
| Hardpack | 0.85 | Predictable |
| Dry rock | 0.80 | Grippy but harsh |
| Dry red murram | 0.70 | Fast and smooth, with loose marbles off the main line |
| Loose dirt | 0.65 | Slides build gradually |
| Gravel | 0.60 | Long braking, rear steps out |
| Grass | 0.55 | Much worse when wet |
| Wet rock | 0.50 | Sudden loss |
| Wet red murram | 0.42 | Turns slick quickly in rain; ruts hold water |
| Mud | 0.40 | High drag, wheelspin |
| Snow | 0.30 | Very gentle inputs |

The surface comes from the terrain texture under each wheel. The exact Terrain3D lookup is unconfirmed and is checked in Milestone 0; the fallback is our own surface map.

### 4.6 Physics acceptance tests (automated)
- At rest: sag within 10% of target, no jitter, no drift for 60 seconds
- 0-100 km/h, braking distance and top speed stay inside set ranges for each bike
- In flight, the path matches ballistic motion within 2% with drag off
- Steady cornering lean within 3° of the formula
- Wheelie begins near the calculated threshold
- A 3 m drop never pushes a wheel through the ground
- Same inputs give the same result within tolerance on repeat runs

## 5. Rider and characters

**Look:** human proportions with full off-road gear: helmet, goggles, armour, gloves, boots. About 25-35k triangles for the player and 10-15k for rivals, with lower-detail versions at distance.

**Movement is layered, not one canned animation:**
1. Base pose: seated, standing, tucked or hanging off
2. Physics-driven motion: hips and knees absorb suspension movement, torso reacts to acceleration
3. Inverse kinematics: hands stay on the bars, feet on the pegs, a foot goes down in slow corners
4. Head looks into the corner or at a nearby rival
5. Action layer: punch, kick, block, swing, hit reactions

**Crashes:**
- Triggers: too much lean, a bad landing angle, a sudden speed change, or a strong hit while unstable
- We measure speed change ourselves, because Jolt's contact impulses are only estimates when several bodies touch
- The rider becomes a physical ragdoll that inherits the bike's speed, with joint limits and slight muscle tension so it braces rather than flops
- The rider then gets up and runs to the bike, or the player holds a button to respawn quickly with a time cost
- The bike tumbles as its own body and shows damage

**On foot:** the rider can get off the bike, walk, run, climb low obstacles, talk, load cargo, repair and explore. Missions and danger zones depend on this.

**The helmet:** when not riding, the player chooses what to do with it.
| Choice | What you see |
|---|---|
| Keep it on | Visor or goggles up while talking |
| Carry it | Held by the chin bar or strap, or tucked under the arm. That hand is busy: running is slower, and two-handed jobs need it put down |
| Hang it on the bike | On the handlebar, mirror or a side hook; it sways and rattles there |
| Set it down | On the seat, tank or ground, where it can roll off, be forgotten, or be picked up by someone |

- Taking it off is a real movement: undo the strap, lift, shake the head. It shows the character's face and hair.
- The rider puts it on again before riding. A quick button does it all at once for players in a hurry.
- Riding without a helmet is possible at low speed only. The patrol can fine it, and any crash ends the ride. Safe riding is shown as the normal thing.
- Helmets are part of the garage: shape, colours, graphics, stickers, scratches and dust from real crashes.
- Players choose a face, skin tone, hair and body type. In towns and online meet-ups, people recognise each other by face and helmet.

**Tone:** hard impacts, dust and bruises, no gore. Aim for a teen rating.

## 6. Combat

| Move | Effect | Counter |
|---|---|---|
| Punch | Fast, small push | Block |
| Kick | Slow, strong sideways push | Brake or swerve |
| Shove | Uses speed and weight | Lean into it |
| Block | Reduces a hit, costs stamina | Kick |
| Weapon | More reach and force | Steal it with a well-timed block |

- Weapons: branch, chain, tyre iron, trail sign
- Hits apply real impulses to the target, so speed, surface and slope decide what happens
- **Stamina** is shared between fighting and holding the bike steady on rough ground
- Attacks use left and right shoulder buttons for their side, with light aim help
- Rivals hold grudges across races: they may target you, ignore you or help you

## 6A. Mid-air tricks

**Idea:** every jump is a choice. Land clean and keep your speed, or hold a trick for the reward and risk a crash.

**How it works**
- In the air, hold the trick button and push a direction. Hold longer for a bigger score. Let go to get back on the bike.
- The rider must have hands and feet back in place before landing. Too late means a hard landing, a wobble or a crash.
- The rider's body really moves, which shifts the weight and changes how the bike turns in the air. Flips and whips come from the physics, with help that depends on the assist level.

| Level | Tricks | Air time needed |
|---|---|---|
| Easy | One-hander, one-footer, no-footer | 0.6 s |
| Medium | No-hander, can-can, heel clicker, whip | 0.9 s |
| Hard | Superman, seat grab, bar turn, combinations | 1.3 s |
| Expert | Backflip, front flip | 1.8 s, from a steep ramp |

Air times are starting points. The biggest test park jump gives about 1.1 s, so the park needs one larger jump and one flip ramp.

**Rewards**
- Score = difficulty x hold time x landing quality. Combining different tricks multiplies it.
- Points become money in the career and in free ride, and a small stamina refill in races.
- Repeating one trick, or one jump, pays less each time, so farming does not work.
- A crash loses the score. Bikes differ: light bikes trick easily, while heavy ones earn a bonus.

**Modes:** a trick score attack in free ride, trick goals in career races, and online trick contests. Online, the server checks air time and landing from the movement it received; the player's game never decides its own score.

**Fairness and access:** tricks are never needed to finish the career. A Tricks assist lets go in time automatically, for a lower score.

**Done when:** each trick looks right on a small and a large bike, no trick leaves the rider detached or stuck, 200 automated landings behave correctly, and players can tell why they crashed.

## 7. Rivals and patrol

- Rivals use **the same bike physics and controls as the player**, through the same input interface. No hidden rails.
- Each trail stores a racing line with target speeds, plus alternative lines for overtaking and shortcuts
- Behaviour layers: follow the line → avoid obstacles → race → fight → recover from a crash
- Personality values: skill, aggression, risk, loyalty, preferred weapon
- Difficulty changes skill and mistakes first. Catch-up help is small, capped, and can be turned off.
- Distant rivals use a cheaper simulation, switching only when off screen
- **Patrol** joins when a race gets violent. Being stopped beside an officer means arrest: a fine and loss of the race.

## 7A. Live online play

**Goal:** the shared-world feeling of community truck multiplayer, built into the game: no separate mod to install, with racing and combat designed for it.

| Mode | Players (first target) | What happens |
|---|---|---|
| Free roam | 64 per server | Ride together, meet, start a race on the spot, join a convoy |
| Online race | 8-16 | Real players, with AI filling empty places |
| Private group | 2-16 | Invite code, own rules |

**How it works**
- A dedicated server runs without graphics. It owns race results, hits, positions in the race, and who is connected.
- **Each player's computer simulates their own bike**, so handling never waits for the network. Godot physics does not promise identical results on every system, so all-machines-in-step methods are ruled out.
- The server checks every update against what the bike can physically do: speed, acceleration, jumps in position.
- Other riders are shown slightly in the past (about 100 ms) and smoothed between updates, with short prediction when updates are late.
- **Fighting:** the attacker's game sends the hit; the server rewinds to what the attacker saw, checks reach and timing, then decides. The victim's own game applies the push.
- **Contact between bikes** is softened online, because two computers never agree exactly on a collision.
- Updates go out 30 times a second to nearby riders only. At about 48 bytes each, 31 nearby riders cost roughly 45 KB/s per player before packet overhead.

**Fair play and safety**
- Because the code is open, we assume players can modify their game. The server never trusts a client with money, results or hits, and secrets never go in the repository.
- Ramming control: no-contact zones at spawn, temporary ghosting for repeat offenders, vote-kick
- Mute, block, report, moderator tools, a log of moderator actions, and written rules
- Accounts hold as little personal data as possible. Privacy law (Kenya's Data Protection Act, GDPR) and younger players need a review before a public beta.
- Community-run servers are supported, but keep separate progress from official ones

**Targets:** playable at 150 ms delay with 2% packet loss; a disconnect lets you rejoin the same race; servers near African and European players first.

**Cost:** servers are a monthly cost that grows with players. Measured in the first online test before anything is promised.

## 7B. Dynamic missions

**Idea:** free roam always offers something to do. Missions are built from the real situation: time of day, weather, where you are, your bike, your reputation and who is nearby. The same job is never quite the same twice.

### Player challenges
1. Ride up to another player, or open the map, and send a challenge from a quick menu or in chat.
2. Agree on the terms: finish point or route, bikes allowed, laps, contact on or off, and an optional stake.
3. Both accept, a countdown starts on the spot, and others nearby can join or watch.

Stakes use coins earned in the game only, with a limit. Coins can never be bought or cashed out, so it never becomes gambling.

**Chat:** quick phrases first (English, Swahili and Sheng, translated automatically), then text chat nearby, in a group or in private. It includes a word filter, mute, block, report and rate limits, and text chat can be switched off. Younger players get quick phrases only. No voice chat in 1.0.

### Mission types
| Mission | What you do | What makes it exciting |
|---|---|---|
| **Farm to supermarket** | Carry fresh sukuma wiki, tomatoes, milk or tea from a farm to town | Freshness timer; bumps and crashes damage or drop the cargo; heavy crates change how the bike rides |
| **Boda boda ride** | Take a passenger where they need to go | They lean, react and rate you: smooth, fast or terrifying |
| **Urgent medicine** | Reach a mountain clinic in time | Rain, mud and washed-out bridges change the route |
| **Breakdown rescue** | Bring parts to a stranded matatu or rider | Find them from directions, not a perfect map marker |
| **Courier race** | Several players race with the same parcel type | Choose the short risky trail or the long safe one |
| **Convoy** | Protect or guide a group over the escarpment | Needs teamwork and pace control |
| **Recover a stolen bike** | Track it, chase it, ride it home | Pursuit and combat on real terrain |
| **Night getaway** | Take goods from a crooked dealer's locked warehouse or closed mall, then escape | Planning, roles, alarms, patrol chase, split routes and a shared payout |
| **Trick and stunt jobs** | Film a jump for an advert or a festival | Uses the trick score |
| **Live events** | Tea harvest rush, flood relief, rally day | Everyone on the server works towards one goal |

### How they stay dynamic
- A mission is a template plus live conditions: place, cargo, deadline, weather, rivals, patrol and twists (a road closes, a tyre bursts, a rival wants the parcel, the buyer changes).
- A mission director picks what fits and avoids repeats. Choices have results: a farmer you help offers better jobs; a town where you cause trouble sends more patrol.
- Failure is part of the story: arrive late and get paid less; drop half the load and explain it.
- **Cargo is physical:** its weight and position go into the bike physics, and racks, panniers and the passenger seat from the garage decide what you can carry.

### Playing together
1-4 players for most missions, 2-8 for getaways and convoys, and the whole server for live events. The server creates missions, checks progress and pays out. Anyone who disconnects can return, and AI can fill missing roles.

### Tone
Exciting, not cruel. In getaways nobody innocent is threatened or hurt: places are closed, there are no hostages or terror themes, and no guns. Kenya has lived through real attacks on public places, so an attack on a busy mall is not something this game will show. Shops, farms and companies have made-up names.

### What the world needs
Each region becomes a small free-roam area (about 4 x 4 km) with a market town, farms, a clinic, a fuel station, murram roads linking the trails, light traffic and people who step out of the way.

**Done when:** 5 templates give 30 varied missions without one that cannot be finished, 200 automated runs find no stuck mission, cargo clearly changes how the bike rides, and four players finish a getaway online at 150 ms delay.

## 7C. Wild danger zones

**Idea:** the deeper you ride into the wild, the bigger the reward and the more alone you are. Then the engine coughs.

**Where:** marked areas in each region, away from towns: thick forest on Mount Kenya, gorges and scrub below the Mai Mahiu escarpment, and the tea highland forest edge at night. The map and warning signs make the risk clear. You choose to enter.

**How trouble starts:** real causes, never pure bad luck. Damage you did not repair, a puncture from riding hard on rocks, overheating in mud, or an empty tank. A warning always comes first, so a careful rider can turn back.

| Danger | Signs before it | What you can do |
|---|---|---|
| **Lion** | Birds go quiet, a low growl, eyes in the dark | Do not run in the open. Back away, stand tall, make noise, use a flare or fire, climb, start the engine |
| **Hyenas** | Whooping, more than one shadow circling | Keep the fire going, stay with your back covered, drive them off before the group grows |
| **Buffalo or elephant** | Fresh tracks, breaking branches | Keep your distance, go round, never get between a mother and her calf |
| **Snake bite** | Hiss, movement in the grass or under a rock | Stay calm, move as little as possible, and reach a clinic or get antivenom brought to you before the timer ends |
| **Flash flood, cliff edge, thick fog** | Rain upstream, roar of water | Read the land and pick a way out |

**Survival tools:** repair kit, torch, flares, horn, first aid kit, phone or radio with patchy signal, water. Luggage from the garage decides how much you can carry, so weight against safety is a real choice.

**Fixing the bike under pressure:** a short hands-on repair (patch the tube, clear the fuel line, reconnect a wire) while you watch and listen. Noise and light have effects, good and bad.

**Rescue:** send a distress call. Other players can accept it as a live mission: bring fuel, parts or antivenom, scare off the animals, or carry you out on the back seat. Both are paid. Alone, an AI ranger can come, but it takes longer.

**Animals behave like animals:** they have territory, hunger, fear and family. They stalk, bluff and give up. Fire, noise, light and a running engine frighten them. They are dangerous, and they are not monsters. Badly hurt ones usually flee.

**Fighting and killing a predator:** you can, as a last resort when it attacks.
- Tools: a panga, a rungu (club), a spear found at a herder's camp, a burning branch, or the bike itself. No guns.
- It is hard and risky: timing, stamina and distance matter, a wounded animal is more dangerous, and hyenas come as a group. Running, hiding or scaring it off is usually the smarter choice.
- It counts as self-defence only while the animal is attacking. There are no coins, trophies or missions for killing animals, and chasing one that is leaving brings the wildlife rangers and costs reputation.
- Lions, hyenas and snakes can be killed. Elephants and rhinos can only be avoided or driven off.
- No gore: hits are clear but not bloody.

**If it goes wrong:** the screen cuts away before anything graphic. You wake at a clinic or ranger post, having lost time, cargo and some coins, never your bike. No gore.

**Fair for everyone:** a setting turns animal attacks off, including a snakes-only switch for people with phobias. Danger zones are never needed to finish the career. Snake bite advice in the game follows real first aid and is checked by someone qualified.

**Done when:** players always get at least two warnings, every situation has at least three ways out, 200 automated runs never trap a player without an exit, and a two-player rescue works online.

## 7D. A living world

**Idea:** people live here whether you ride past or not. They work, talk, help, complain, and remember you.

| People | What they do |
|---|---|
| **Farmers and tea pickers** | Dig, plant, water, pick and carry; sell to the market; give delivery jobs |
| **Herders** | Move goats and cattle, which cross the road and must be waited for or ridden round |
| **Walkers and shoppers** | Greet, chat, carry loads, shelter from rain, step off the road when they hear you |
| **Mama mboga and stall owners** | Sell food that restores stamina; share news and rumours |
| **Boda boda riders** | Wait at the stage, race you for passengers, join a convoy, lend a tool |
| **Fundis (mechanics)** | Repair at the roadside, or teach you a repair |
| **Matatu crews** | Loud, fast, stop anywhere |
| **Highland runners** | Train in groups at dawn, and pace your slow bike up a hill |
| **Clinic staff, rangers, tourists** | Give missions, help and directions |
| **Police** | Traffic checks, chases, help with stolen bikes |
| **Thieves** | Watch for unlocked bikes |

**Daily life:** mornings on the farm, midday at the market, evening at home. Rain empties the fields and fills the shop fronts. Market days and matches change whole towns.

**They remember:** wave, help, tip or pay fairly, and people warn you, hide you or give better jobs. Ride through a crop or knock over a stall, and prices rise and someone calls the police.

### Bike thieves
1. **Risk you can read:** an unlocked bike in a quiet place draws attention. Lock it, park near people, or pay someone at the stage to watch it.
2. **The theft:** you hear the engine start, or a neighbour shouts. The thief rides your bike with the same physics as you, so mud, a heavy load or a nearly empty tank slows them too.
3. **The chase:** run after them, borrow a boda boda, jump on a friend's back seat, or cut across the hillside.
4. **The fight:** grab the bars, pull, kick, block and shove, on foot or bike to bike. A struggle can end with both of you on the ground and the bike sliding away.
5. **Getting it back:** catch them, follow tyre tracks and witnesses, or find the hideout before parts are sold. Police help if you report it.

**You never lose a bike for good.** At worst it turns up damaged at the police yard for a fee. Online, only computer-controlled thieves steal bikes. Players can only take each other's bikes in a mode where everyone agreed to it.

### Police
- Attention rises in steps: a warning, a fine, a chase, roadblocks, then the bike is held at the station.
- They notice what they can see or are told about: speeding through town, no helmet, fighting, stolen bikes.
- Lose them by breaking line of sight, using the terrain or waiting. Paying a fine early is cheaper than running.
- They also work for you: they answer reports, block a fleeing thief and close dangerous roads.

### Rules of respect
- Every group has good, bad, funny and ordinary people. Thieves are never linked to a tribe, religion, neighbourhood or poverty.
- People dodge vehicles. If someone is hit, they are knocked aside and shaken without gore, and it has real consequences. Children are only in safe places away from traffic and cannot be hurt.
- Voices, names, clothes and Swahili or Sheng lines are checked by local people.

### How it runs well
- Up to about 40 people in view on the reference laptop: 10-12 think fully, the rest follow simple routines, and distant ones are only counted.
- All use the rider's skeleton and motion-captured movements, with different bodies, clothes and faces.
- Each person is a schedule plus needs plus memory. Online, the server decides what they do.

**Done when:** a town runs for a full game day without anyone stuck or walking through walls, a theft can be prevented, chased and settled in at least three ways, 200 automated thefts always return the bike, and 60 fps holds with 40 people in view.

### Idea list for later
Ideas worth keeping that are not planned yet: photo safaris paid by a wildlife magazine, a legendary ghost rider on foggy nights, a rhino guard mission with the rangers, a volcano-crater race, a storm-chasing courier job, a village football match won by whoever brings the ball in time, a radio host who comments on what you did, a rival who copies your bike, a wedding convoy, a lost child's goat, a street-food tour, and a fundi apprenticeship. New ideas go here first, then get chosen by how fun and how costly they are.

## 7E. Names

Riders have Kenyan names: mostly first and last names used by Kenya's communities, with a Swahili
biker nickname. Players name themselves and the three rivals. Communities are only a way to browse
names and never touch skill, looks, teams, missions or police; none is shown beside a character.
The same `CharacterName` will serve police, traffic riders and people on foot. Rules and how to add
names: [NAMES.md](NAMES.md).

## 8. World

**Setting: the real Kenya.** A Kenyan who knows the place should recognise it: the shape of the hills, the bend in the road, the view, the plants and the light. Land and roads come from real map data; only the racing trails are designed, on ground that is really there.

**What makes a place feel real**

| Part | Source | How close |
|---|---|---|
| Hills, valleys, lakes | Satellite height data | Real shape; small bumps and ledges are added, because the data has one point about every 30 m |
| Roads, tracks, railway, rivers | OpenStreetMap | Real position and course |
| Towns | OpenStreetMap building outlines, where mapped | Real layout; the buildings are our own designs in the local style |
| Names | OpenStreetMap | Real names of towns, roads, rivers, lakes and hills, on signs and the map. No real names of businesses, homes, schools or churches |
| Plants, soil, rock | Photos of the place | The kinds and colours that really grow there |
| Life | Local people | Boda bodas, matatus, stalls, clothes, Swahili and local greetings, sounds of the area |

Every map is compared side by side with real photos, and someone who knows the place checks it before release. Where OpenStreetMap is thin, we can improve it there first, which helps everyone who uses the map.

| Region | Character | Riding challenge |
|---|---|---|
| **Mai Mahiu escarpment and Rift Valley** | Steep wall, long views over the valley floor, acacia and dry scrub, dust | Hairpins, big drops, loose rock, high speed on the flats |
| **Tea highlands (Kericho and Limuru)** | Bright green tea terraces, red-dirt lanes, eucalyptus rows, mist and afternoon rain | Narrow lanes, blind crests, murram that turns to mud |
| **Mount Kenya** | Bamboo and forest rising to moorland, giant groundsel, rock and a little snow near the top | Cold, thin fog, wet roots, rock steps |

People, villages and wildlife are shown with respect: no racing through homes, no harming bystanders, and no hunting. Killing a predator is possible only in self-defence (section 7C). Place names, signs and Swahili text should be checked by someone local before release. No real company or estate names.

**Real land:** regions are built from OpenStreetMap roads, rivers and land use, and from satellite height data, then shaped for riding. The game credits both. Map-derived data is shared under the ODbL, separate from the code. Homes, shops, schools and churches get made-up designs and no real names.

### Places to add
Version 1.0 has three large regions plus Karura. The others follow as map packs (section 8A), chosen by how different they feel to ride and how well the land is mapped.

| Place | Why it is special | How you ride there |
|---|---|---|
| **Karura Forest, Nairobi** (small area, 1.0) | Tall trees, bamboo, waterfalls and caves used by Mau Mau freedom fighters, inside a city | Calm and quiet: electric bike, bicycle and walking missions, no racing |
| **Hell's Gate and Mount Longonot** | Red cliffs, gorge, steam vents, a crater rim | Fast tracks, narrow gorge, crater climb |
| **Ngong Hills** | Seven green ridges, wind turbines, city on one side and Rift Valley on the other | Ridge riding in strong wind |
| **Chalbi Desert and Marsabit** | Salt flats, mirages, a green mountain above the desert | Flat-out rally riding, navigation, heat |
| **Iten and the Elgeyo escarpment** | Home of champions, thin air, huge drops | Red dirt roads, runners, hairpins |
| **Lake Naivasha** | Hippos, papyrus, flower farms | Shore trails, night danger zone |
| **Mara plains** | Endless grass and migration | Ranger missions only, slow near animals |
| **Diani and the south coast** | White sand, palms, coral, old Swahili towns | Soft sand and beach tracks |
| **Beyond Kenya, later** | Kilimanjaro foothills, Rwenzori, Simien Mountains, Drakensberg | One adventure ride across borders |

**Places that deserve care:** Karura is a protected forest that people fought to save, and motorbikes do not race there in real life. The game follows that: quiet vehicles, marked trails, and missions about guarding the forest, planting trees and learning the history of the caves. Parks and sacred places are treated the same way, and local people review them.

**Building a region:**
1. Generate a height map with ridges, valleys and erosion
2. Carve trails along splines, with banking, jumps and drop-offs
3. Paint surfaces automatically from slope, height and wetness, then correct by hand
4. Scatter trees, rocks and grass by rules, keeping trails clear
5. Add landmarks, shortcuts, hazards and spectators
6. Test-drive with AI, then by hand

**Trail rules:** something to decide every 5-8 seconds; hazards visible at least 2 seconds ahead at race speed; at least 2 shortcuts per trail; every jump tested at low, target and high speed.

**Conditions:** clear, rain, highland mist, dust, light snow near the summit; dawn, midday, sunset, night. Rain lowers grip and makes mud.

## 8A. Map packs

**Goal:** real places in Kenya, one after another. The base game ships with its own maps, and new ones can be added at any time, by us or by players, the way truck simulators grow through add-ons and community maps. Someone who loves Turkana, Kisumu or Nairobi should be able to build it, share it, and see others ride it.

| Kind | Made by | How players get it |
|---|---|---|
| Base maps | The project | Inside the game |
| Official packs | The project | Downloaded as an add-on; free or paid is undecided |
| Community packs | Anyone | Shared as a file, placed in a `maps` folder or added from the menu; always free |

**One format for all three.** Mai Mahiu is built as the first pack, so the format is proven by a real map before anyone else uses it. A pack is one `.zip`:

| In the pack | What it holds |
|---|---|
| `map.json` | Id, name, author, version, pack format version, size, location, licences and credits |
| Ground | Heights, surface and cover maps |
| Lines | Trails, shortcuts, roads and railway, with start, finish and jumps |
| Planting | Which of the game's plant sets grow where, and how densely |
| Places | Landmarks, mission points, danger zones, spawn points |
| Look | Light, sky, haze and weather range |
| Own art (optional) | Extra textures and models |

**Rules**
- **Packs hold data, never code.** The game reads only known file types and checks every value and size. Godot's own scene, resource and `.pck` files can carry scripts, so they are refused. A map from a stranger must never be able to harm a computer.
- Bikes, physics, surfaces and plants come from the game. A pack chooses surfaces but cannot change grip, so every map is fair and works with every bike.
- A broken or outdated pack is skipped with a clear message; it never stops the game or touches the save.
- A career remembers progress per map. If a pack is removed, that progress waits until it returns.
- Online, everyone needs the same pack and version. The server compares a fingerprint of the pack and tells players which one is missing.
- Credits and licences in the pack are shown in the game. OpenStreetMap data stays under the ODbL.
- Section 8's rules on real places apply: no real homes, schools or company names, and care with protected and sacred places.

**Map kit for builders**
1. Choose a real place in OpenStreetMap; the kit turns height data and OpenStreetMap roads into ground (the tool that already made Mai Mahiu)
2. Draw trails, choose plant sets, and place jumps and landmarks in the Godot editor
3. Press **Check**: size, gaps in the ground, trail rules, frame time, missing credits. A computer rival then rides every trail and reports where it fell
4. Press **Pack** to get one file to share

A guide and a small example map come with the kit. An in-game editor is not planned.

**First ideas**

| Pack | Why it is special |
|---|---|
| **Turkana** | The jade-green desert lake, black lava fields, fierce wind and heat; long, lonely riding where fuel matters |
| **Kisumu** | Lake Victoria shore, fishing beaches, papyrus, sunset over the water; busy boda boda work |
| **Nairobi** | City streets, matatus, markets and murram edges; delivery missions and getaways rather than trail races |

A city needs far more buildings and traffic than a trail, so Nairobi comes after the first town (milestone 3E) has proved that crowds run well.

## 9. Graphics

**Target on the reference hardware:** 1920x1080, 60 fps, Medium. Upscaling (FSR) covers higher-resolution screens.

| Budget | Limit |
|---|---|
| Frame time | 16.6 ms total: about 11 GPU, about 4 physics/AI/game code, rest spare |
| Video memory | 3.2 GB of the 4 GB |
| Visible triangles | about 2-3 million |
| Install size | under 8 GB |

**Methods:** Forward+ renderer, photo-scanned materials, terrain detail levels, tree and grass instancing, texture streaming (new in Godot 4.8), ambient occlusion, distance fog, filmic colour. Heavier lighting and volumetric fog only on High and Ultra.

**Feel:** surface-coloured dust and mud, roost from the rear tyre, tyre marks, mud building up on bike and rider, speed-based camera distance and field of view, restrained shake. Shake and blur can be turned off.

**Cameras:** chase (default), close chase, helmet, and a crash camera.

## 10. Sound

- Engine: recorded loops blended by revs and load, plus intake, exhaust pops and chain noise
- Tyres and suspension: different per surface, driven by real slip and compression values
- Wind by speed, impacts by force, rider breathing and effort
- Environment: highland birds, valley wind, rain on tea leaves, escarpment echo
- Music rises with position and combat; separate volume controls

## 11. Career and interface

- Loop: choose race → race and fight → earn money → repair, upgrade or buy → unlock the next tier
- Income: finishing position, clean jumps, rivals knocked down. Costs: repairs, fines, entry fees.
- Upgrades change real physics values: engine, suspension, tyres, brakes, protection
- A player who loses often can always afford an entry-level race
- Screens: main menu, career map, garage, race setup, in-race display, results, settings
- In-race display is minimal: speed, gear, position, stamina, damage, nearby rival, trail progress

**Accessibility:** remapping, one-handed layout, colour-safe indicators, scalable text, subtitles, reduced motion, assist levels.

**Default controls**
| Action | Gamepad | Keyboard |
|---|---|---|
| Throttle / brake | RT / LT | W / S |
| Lean and steer | Left stick | A / D |
| Rider weight forward / back | Left stick up / down | Up / Down arrows |
| Rear brake | A | Space |
| Attack left / right | LB / RB | Q / E |
| Kick (hold the attack button) / block | LB / RB held, B | Q / E held, F |
| Trick (hold in the air, with a direction) | Y | G |
| Gear up / down (manual only) | D-pad | Shift / Ctrl |
| Get on / off the bike | D-pad right (hold) | X |
| Helmet: on, carry, hang | D-pad left | H |
| Look | Right stick | Mouse |
| Reset / pause | View / Menu | Backspace / Esc |

## 12. Code structure

```
project/
  addons/        third-party plugins, versions fixed
  core/          game state, events, saves, settings, input
  bike/          physics, wheel, suspension, tyre, drivetrain, balance
  rider/         pose, IK, ragdoll, crash, recovery
  combat/        attacks, weapons, stamina, hit handling
  net/           bike state messages, remote riders, server, checks
  ai/            racing line, driver, tactics, patrol
  world/         terrain, trails, surfaces, weather, scatter
  race/          start, checkpoints, positions, results
  career/        money, garage, rivals, progression
  ui/  audio/  vfx/
  data/          bikes, surfaces, rivals, trails, as editable data files
  assets/        art and sound, with ASSET_LICENSES.md
  tests/         physics, rules, performance, full-race runs
  tools/         terrain and build scripts
```

**Rules**
- Player, AI and replay all send the same input data to the bike. This makes automated testing possible.
- Tuning numbers live in data files, never buried in code
- Systems talk through events, so combat can be switched off without breaking the race
- Saves have a version number, are written safely, and keep a backup
- Every bike can export and apply a `BikeState`, so it can be sent over a network
- Offline settings and saves stay on the player's computer; no tracking. Online progress lives on the server.

## 13. Assets

| Need | Source | Fallback |
|---|---|---|
| Ground, rock, sky | Poly Haven, ambientCG (public domain) | Generated materials |
| Trees, rocks | Free licensed packs, Blender | Generated |
| Bikes | One purchased model we may ship, or built in Blender | Simple model until the vertical slice |
| Riders | MakeHuman-type base plus our own gear | Purchased character |
| Combat animation | Licensed library plus our own edits | Hand-keyed |
| Sound | Licensed libraries, public domain recordings | Generated engine sound |

The **bike and rider models are the largest art gap**. Simple hard-surface models can be scripted in Blender, but a professional model will look better. This is decided at Milestone 3, once handling has proven itself.

Every asset is logged with its source, licence and proof before it enters the project.

## 14. Testing

| Layer | What it checks |
|---|---|
| Physics tests | Section 4.6, after every physics change |
| Rules tests | Positions, money, saves, penalties |
| AI races | Full races without a player: all finish, none stuck, times in range |
| Performance | Fixed camera run on each trail; fails if budgets are exceeded |
| Visual | Screenshots of fixed views compared between versions |
| Systems | Build and launch on Windows, macOS and Linux |
| **People** | You ride and score it. Tests can show the bike is correct, not that it is fun. |

**Release bar:** no known crash or save loss, 60 fps average on the reference hardware at Medium, all trails finishable on every bike, 2 hours of continuous play without memory growth.

## 15. Milestones

Each ends with something you can run. We do not start the next until its test passes.

| # | Milestone | You get | Done when |
|---|---|---|---|
| 0 | Setup | Empty project running | Tools installed; Terrain3D works on 4.8; surface lookup and rider IK confirmed; Windows export runs |
| 1 | **Bike feel** | Grey test park with hills, jumps and surfaces | Physics tests pass, and **you score handling 7/10 or better** |
| 2 | Rider and crashes | Rider moves, falls and gets back on | 50 varied crashes with no broken bodies or stuck states |
| 3 | **Vertical slice** | One finished-looking 4 km Mai Mahiu escarpment trail, 3 rivals, basic combat, sound | 60 fps on the reference hardware; you want to play it again |
| 3A | **Life on the road** | Cars, matatus, lorries, buses and tuk-tuks on the real highway and roads of Mai Mahiu; then boda bodas and people walking along them | Traffic drives 30 minutes without a jam or a pile-up, brakes for riders, and 60 fps holds |
| 3B | **Online prototype** | 4 real players on one trail over the internet | Smooth at 150 ms delay and 2% loss; server rejects impossible movement; hosting cost measured |
| 3C | **Mid-air tricks** | Easy and medium tricks in the test park, with scoring | Section 6A checks pass, and landing a trick feels rewarding |
| 2B | **On foot** | Get off, walk, run and talk; helmet on, carried or hung on the bike | Every helmet choice works on all 12 bikes, on slopes and online, with no floating or lost helmet |
| 3D | **First missions** | Farm delivery and boda boda ride in the Mai Mahiu area, plus player challenges with quick phrases | Cargo and passenger change the riding; two players can agree on a race and run it |
| 3E | **Living world, first town** | One Mai Mahiu market town with farmers, walkers, stalls, boda bodas, a thief and basic police | Section 7D checks pass with 25 people |
| 4 | Racing and combat | 8 riders, weapons, stamina, grudges, patrol | 100 automated races finish cleanly |
| 5 | Career | Money, garage, upgrades, saves, menus | Career playable start to finish with placeholder trails |
| 5B | Mission system | All mission types, mission director, live events, text chat with moderation | Section 7B checks pass |
| 5C | Wild danger zones | One forest zone with breakdowns, hyenas, snake bite and player rescue | Section 7C checks pass |
| 6 | Content | 3 regions, 12 trails, 12 bikes, 12 rivals | Everything in and finishable |
| 6B | Hard tricks | Superman, flips, trick contests | Works on all 12 bikes, offline and online |
| 6C | **Map packs** | The pack format, the map kit with its guide, and a second map built only with the kit | Someone outside the project builds and shares a small map using only the guide; damaged and hostile packs are refused safely |
| 7 | Polish | Weather, effects, sound, music, accessibility | Release bar met on Windows |
| 7B | Online beta | Free roam, online races, moderation | 64 connected test clients for 2 hours; privacy review done; moderators have working tools |
| 8 | Three systems | Tested Windows, macOS and Linux builds | Launch, controller, save and full race pass on each |
| 9 | Release | Store page, demo, final build | Outside playtest done; no blocking bugs |

**Milestones 1 and 3 are decision points.** If the bike is not fun in grey boxes, better art will not rescue it, so we keep tuning. After Milestone 3 we compare result with effort and decide whether to keep, cut or grow the 1.0 scope.

**Order of work in Milestone 1:** test park and camera → suspension at rest → drivetrain and straight-line speed → tyres → balance and steering → jumps → surfaces → tuning panel with live graphs → automated tests → your first ride.

**Moved forward:** traffic and the first people (3A) come before the online prototype, because the map felt empty in the first playtests. The full living town stays at 3E.

**Timing:** later milestones are estimated after the vertical slice, because art choices and playtesting decide them.

## 16. Release

| System | Package | Needs |
|---|---|---|
| Windows | 64-bit build | Optional signing certificate to reduce warnings |
| Linux | 64-bit build, also tested for Steam Deck | Nothing extra |
| macOS | Build for Apple chips and Intel | Apple Developer account for signing and notarization; otherwise macOS blocks the download. A real Mac for testing. |

Godot can export, sign and notarize for Mac from Windows. A Windows-made `.app` loses its executable flag, so we ship the `.zip` export.

**Costs you may choose later:** Apple Developer membership and Steam's per-game fee (each about $100; check current prices), bike/rider models, music, trademark check. **Milestones 0-2 need no spending.**

## 17. Main risks

| Risk | Likelihood | Response |
|---|---|---|
| Realistic bike is hard to ride | High | Assist levels, live tuning, early ride tests |
| Scope grows too large | High | Fixed 1.0 list; review after Milestone 3 |
| Art looks amateur beside the physics | High | Consistent scanned materials, strong lighting, buy the bike and rider if needed |
| 4 GB video memory runs out | Medium | Budgets checked from Milestone 3; texture streaming |
| Bikes jitter or clip through rocks | Medium | Several rays per wheel, 120 steps, continuous collision, drop tests |
| AI cannot ride the real physics | Medium | Prove one rival on one trail before adding more |
| No Mac for testing | Medium | Automated Mac launch, then a borrowed Mac before release |
| Tricks look stiff or cause unfair crashes | Medium | Start with easy tricks, use motion-captured movement where possible, clear landing warning |
| Lag makes close fights feel unfair | High | Server-checked hits with rewind, softened contact, early test at 3B |
| Cheating or griefing drives players away | High | Server checks from the first version, ghosting, moderation before public beta |
| Fighting animals raises the age rating or upsets players | Medium | Self-defence only, no gore or reward, a setting that turns animal attacks off, early rating check |
| Crowds slow the game down | High | Simple routines at distance, fixed limits, tested from the first town |
| People are shown as stereotypes | Medium | Rules of respect, local reviewers, varied characters |
| Ideas grow faster than the game | High | New ideas go to the idea list; each milestone ships something playable before more is added |
| Missions add too much work and testing | High | Start with two types, build from templates, add more only when they are fun |
| Chat is used to harass people | High | Quick phrases first; filter, mute, block, report and limits before text chat opens |
| Too few players online at launch | Medium | AI fills races; the full game works offline |
| A downloaded map harms a player's computer | Medium | Packs are data only, strictly checked; no scenes, resources or scripts are loaded from them |
| Community maps contain stolen or hurtful content | Medium | Licences and credits required, report button, the project lists only maps it has reviewed |
| Terrain3D problem on 4.8 | Low | Checked in Milestone 0; fall back to 4.7 or a mesh terrain |

## 18. Decisions

Current defaults.

| Decision | Default | Needed by |
|---|---|---|
| Engine | Godot 4.8 | **Now** |
| Handling | Standard: realistic with assists | Milestone 1 |
| Violence | Hard hits, no gore | Milestone 3 |
| Buy bike/rider models? | Not until the slice | Milestone 3 |
| Can players kill wild animals? | Decided: yes, predators, in self-defence only, without gore or reward | Done |
| Final name | Ridgeline Rage as placeholder; a name that fits the journey is needed | Milestone 5 |
| Racing game or travel game? | Travel through Kenya, with racing inside it (24 December 2026) | Decided |
| Mac for testing | Borrow or rent | Milestone 8 |
| Community map packs | Free, data only | Milestone 6C |
| Official map packs: free or paid | Undecided | Milestone 6C |
| Sell or free | Undecided | Milestone 9 |

## Sources
- [Godot downloads](https://godotengine.org/download/windows/), [Godot 4.8](https://godotengine.org/releases/4.8/), [Jolt in Godot](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html), [macOS export](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)
- [Terrain3D releases](https://github.com/TokisanGames/Terrain3D/releases)
- [Unreal hardware](https://dev.epicgames.com/documentation/unreal-engine/hardware-and-software-specifications-for-unreal-engine), [Unreal on macOS](https://dev.epicgames.com/documentation/unreal-engine/macos-development-requirements-for-unreal-engine), [Unreal royalty, secondary source](https://www.issoh.co.jp/?p=7495)
- [Unity plans](https://unity.com/products)
