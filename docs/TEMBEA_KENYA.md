# Tembea Kenya: a journey through the country

**Idea:** the game is a journey through Kenya. You ride and drive, take the train to the coast, pass elephants in the park, eat fish by the lake in Kisumu, and meet people on the way. Racing down a mountain is one of the things you can do, not the whole game.

This chapter leads the plan from 24 December 2026. The rest of [GAME_PLAN.md](GAME_PLAN.md) still holds: the bikes, races and fights become activities inside the journey.

## How a whole country fits

Nairobi to Mombasa is nearly 500 km. At real size that would be hours of driving and years of building, so the world has two kinds of land:

| Kind | Size | How it feels |
|---|---|---|
| **Place** | Real size, about 4 x 4 km, from real map and height data, as Mai Mahiu is now | You stop, get out, walk, explore, race, work |
| **Journey** | Shortened: the real order of towns, hills, rivers and views, but 10 to 20 minutes instead of hours | You drive or look out of the window, and stop where you like |

Truck simulators shorten countries in the same way. The country map in the menu shows every place, the roads and the railway between them. A journey you have made once can be skipped.

## Ways to travel

| How | What you do | Built from |
|---|---|---|
| **Motorbike** | Ride anywhere, on and off the road | Ready |
| **Car** | Drive with a view from outside or from behind the wheel; saloon, 4x4, pickup | The road vehicles we have; new: driving physics, an inside view |
| **Train** | Walk through the coach, sit by a window, get off at a station | New |
| **Matatu, bus, boda boda** | Travel as a passenger, or do the driving as a job | Traffic and its vehicles |
| **On foot** | Towns, viewpoints, markets, beaches | Milestone 2B |
| **Ferry and boat** | Cross to the south coast, go out on Lake Victoria | Later |

Vehicles can change on the way: ride to the station, take the train, hire a car at the coast.

## Reasons to go

- **Travel book:** a stamp for each place, a page for each animal, dish and view. Photos you take fill the pages.
- **Work that pays for the trip:** deliveries, passengers, driving a tourist to the park. Money buys tickets, fuel, meals and vehicles.
- **People and stories:** a grandmother who needs a parcel in Mombasa, a fisherman's early start, a wedding convoy.
- **Food, music and language:** local dishes, radio with original music, and short Swahili phrases you learn by using them.
- **Races and fights:** events that a place hosts, for those who want them.

## The train to Mombasa

The line runs from Nairobi over the plains, through Tsavo and down to the coast, as the real one does.

1. Buy a ticket and board at the station. Seats, luggage racks, other passengers, a food trolley.
2. The plains, then red earth, baobabs and hills. In Tsavo the line runs on a high bank with passages beneath it for animals. Look for elephants red with dust, giraffes, zebras and buffaloes; binoculars and camera help.
3. Get off at a station in the park for a drive among the animals, and take a later train.
4. Palms, heat, the sea, and Mombasa.

The whole ride takes about 15 minutes, by day, at sunset or at night. The train follows its rails, so it needs little physics and the land can be loaded in good time: a journey like this is easier to make beautiful than a road one.

## Parks and animals

- Elephants, giraffes, zebras, buffaloes, antelopes, warthogs, ostriches, baboons, hippos; lions and leopards rarely, and worth waiting for.
- They live by simple needs: graze, drink, rest in the shade, keep to the herd, watch you, move away.
- **Park rules are the game's rules:** stay on the tracks, drive slowly, stay in the car except where it is allowed, never chase or feed. An elephant that spreads its ears wants you to back off. Breaking the rules ends the visit and costs reputation.
- No hunting. Danger zones (section 7C of the plan) stay a separate choice.
- Land, seasons and behaviour are checked with people who know the parks.

## Places, in the order they are built

| # | Place | Why it is next |
|---|---|---|
| 1 | **Mai Mahiu and the Rift Valley view** | Already built: viewpoint, highway, escarpment |
| 2 | **Tsavo** | Animals, red earth, the railway; few buildings |
| 3 | **Kericho** | Tea hills; its land is being made now |
| 4 | **Mombasa** | Old Town, harbour, beach; the end of the train ride |
| 5 | **Kisumu** | The lake, fish by the shore, sunset, busy streets |
| 6 | **Nairobi** | The start of the line; first only the station, the city when crowds run well |

Turkana, the Mara, Lamu, Mount Kenya and others follow, by us or as map packs.

## Steps

Each step can be played before the next begins, and holds 60 frames per second on the reference laptop.

| # | Step | You get | Done when |
|---|---|---|---|
| T1 | **Drive a car** | A car and a 4x4 on Mai Mahiu, seen from outside and from behind the wheel | Brakes, bends, hills and mud behave as they should in automated tests; ten minutes in traffic without trouble; it is pleasant to just drive |
| T2 | **Get out and visit** | Stop at the viewpoint, get out, walk, take a photo, earn a stamp | Changing between bike, car and walking works everywhere, with nobody stuck |
| T3 | **Animals** | A first herd of zebras and giraffes, then elephants | They look right at 10 m, never walk through things, and 60 can be seen at once |
| T4 | **The train** | Tsavo and a 15-minute ride through it to a first Mombasa station | The whole ride without a stall; a stop in the park and a later train work |
| T5 | **Mombasa, then Kisumu** | A first walkable quarter of each, with market, food and people | Milestone 3E's checks pass in both |
| T6 | **The country map** | All places joined: tickets, fuel, money, travel book | A new player gets from Mai Mahiu to Mombasa without help |

**What waits:** hard tricks, weapons, eight-rider races, online play beyond the local prototype. What is almost finished (lights, boda bodas, rivals who fight, easy tricks, first missions) is finished first, because the journey uses it.

## Honest limits

- Kenya will be a set of well-made places joined by shortened journeys, not every kilometre.
- **Towns and animals are the biggest work:** hundreds of buildings, animated animals, crowds. Quality comes from doing one herd and one street well before making more.
- Trains, stations, shops, parks' logos and buildings are our own designs. Names of towns, lakes, hills and parks are real.
- "Tembea Kenya" has been used for a real tourism campaign, so it is the name of this idea. Whether it can be in the game's title must be checked first.
