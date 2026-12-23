# Off-road motorcycle research

Background for the numbers in `data/bikes/`. Gathered December 2026. Real models are named here only as sources; the game uses its own names.

**How reliable this is.** Figures come mostly from web search summaries of manufacturer and review pages; only a few pages were opened directly. They vary by model year and market, so treat them as typical ranges, not exact data. Anything marked `~` was not found in a source and is our own estimate.

## Ranges by class

Mass is with fluids and fuel unless marked "no fuel" or "dry". Wheels are front/rear rim diameter in inches. Power and torque are peak values with rpm.

| Class (bikes checked) | Mass kg | Wheelbase mm | Seat mm | Travel F/R mm | Wheels | Rake deg | Power | Torque | Gears | Top km/h |
|---|---|---|---|---|---|---|---|---|---|---|
| 150 utility (Bajaj Boxer BM150, TVS HLX 150) | 119-125 | 1285-1295 | 810-835 | ~100-130 / ~100-110 | ~17-18/17-18 | ~26-27 | 9 kW @7500 | 12.3-12.5 Nm @5000 | 4-5 | ~90-110 |
| 125 youth (Honda CRF125F, Yamaha TT-R125LE) | 88-90 | 1255-1270 | 785-805 | 170-180 / 168 | 19/16 (Honda) | 27.5-28.5 | ~7 kW | 10 Nm @6500 (Yamaha) | ~4-5 | ~80-90 |
| 230-250 trail (Honda CRF250F, Yamaha TT-R230) | 114-120 | 1385-1420 | 870-885 | 216-240 / 221-231 | ~21/18 | 26-27 | 15 kW at rear wheel @7500 | 21 Nm at rear wheel @6000 | ~5-6 | ~105-120 |
| 300 two-stroke enduro (KTM 300 EXC, Beta RR 300) | 104 (no fuel or dry) | 1482-1489 | 930-963 | 290-300 / 287-310 | ~21/18 | ~26-27 | 30-37 kW at rear wheel @~8500 | 37-45 Nm at rear wheel | 6 | ~140 |
| 450 motocross (Honda CRF450R, KTM 450 SX-F) | 103 (no fuel) to 113 | ~1480 | 955-965 | 305-315 / 300-315 | ~21/19 | 27.1-27.3 | 40-42 kW at rear wheel | 45-47 Nm at rear wheel | ~5 | ~130-140 |
| 300 trials (Beta Evo 300, Montesa 301RR, GasGas TXT 300) | 70-77 | 1305-1320 | 660-680 | 157-183 / 170-180 | ~21/18 | 24.5 (Montesa) | 12 kW at rear wheel @9200 (GasGas) | 19 Nm at rear wheel @4200 (GasGas) | ~5-6 | ~80-110 |
| 450 rally (KTM 450 Rally Replica, Kove 450 Rally) | 137 (no fuel) to 159 | 1475-1520 | 910-960 | 304-305 / 280-300 | ~21/18 | ~27 | 31-38 kW @8500-9500 (Kove) | 35-40 Nm @6500-7000 (Kove) | 6 | ~160 |
| 650 dual sport (Suzuki DR650, Kawasaki KLR650) | 166-210 | 1490-1540 | 815-885 | 200-260 / 200-260 | ~21/17 | 30 (Kawasaki) | 29-32 kW @6000-6400 | 51.5-54 Nm @4500-4600 | ~5 | ~155-165 |
| ~900 twin adventure (Triumph Tiger 900 Rally Pro, KTM 890 Adventure R) | 215-228 | 1528-1551 | 860-880 | 240 / 230-240 | ~21/18 | 24.4-26.3 | 70-81 kW @8750-9750 | 93-100 Nm @~6750 | 6 | ~200-220 |
| 900-1200 twin scrambler (Triumph Scrambler 900, 1200 XE) | 223-230 | 1445-1530 | ~790-870 | 120-250 / 120-250 | ~19-21/17 | 25.6-25.8 | 48-67 kW @7000-7250 | 80-110 Nm @3250-4250 | ~5-6 | ~180-200 |
| Electric enduro (Stark Varg EX, KTM Freeride E) | 112-123 | 1480-1488 | 910-950 | 250-300 / 260-303 | ~21/18 | ~27 | 19 kW (KTM) to 45-60 kW (Stark) | 38-42 Nm at motor (KTM); ~940-1040 Nm at rear wheel (Stark) | 1 | ~110-140 |

## How the classes behave

- **Utility.** Short wheelbase, little suspension travel, soft power and weak brakes. A long seat and rack put load on the rear, so it squats with a passenger and the front goes light on climbs.
- **Youth.** Low, light and short. Easy to hold up and turn, but the short travel bottoms on big hits.
- **Trail.** Light and mild. Little power means full throttle is usable nearly everywhere.
- **Two-stroke enduro.** Very light. Soft at low revs, then a strong surge in the middle; little engine braking.
- **Motocross.** Stiff, long-travel suspension for jumps, sharp power, close ratios, no road equipment.
- **Trials.** Lightest of all, tiny wheelbase, steep rake, no real seat, very low first gear and soft tyres. Built for balance and grip at walking pace.
- **Rally.** Tall and stable. Large fuel load and a fairing add mass and drag but let it hold speed for hours.
- **Dual sport.** Heavy, simple big single. Strong low down, strong engine braking, happier cruising than jumping.
- **Adventure.** Long wheelbase and much power. Fast on open ground; its mass makes it slow to turn and long to stop in sand or mud.
- **Scrambler.** Heavy twin with low-revving torque and less travel. Road-leaning tyres slide on loose ground.
- **Electric.** Full torque from standstill, one ratio, no clutch or engine noise. Power falls away at high speed.

## What is estimated in the game data

No source publishes these; they are engineering estimates to be tuned by riding:

- Centre of mass height and its front/rear position
- Spring rates, compression and rebound damping, bump stops (chosen for sag of about 25-38% of travel with a 75 kg rider)
- Wheel inertia, tyre grip multipliers, rider movement range
- Drag area and brake torque
- Engine braking, shift time, idle and redline
- The shape of every torque curve between published peaks, and crank figures derived from rear-wheel dyno results
- Gear ratios (chosen to give a believable top speed, not copied from any gearbox)

The simulation applies crank torque straight to the rear wheel with no transmission loss.

## Bike names

| Game name | Word | Meaning |
|---|---|---|
| Tumaini 150 | tumaini (Swahili) | hope |
| Ndama 125 | ndama (Swahili) | calf |
| Kongoni 240 | kongoni (Swahili) | hartebeest |
| Nyuki 300 | nyuki (Swahili) | bee |
| Savanna 450 | savanna (English) | open grassland |
| Duma 450 | duma (Swahili) | cheetah |
| Mbuzi 300 | mbuzi (Swahili) | goat |
| Chalbi 450 Rally | Chalbi | desert in northern Kenya |
| Nyati 650 | nyati (Swahili) | buffalo |
| Marsabit 900 | Marsabit | town and county in northern Kenya |
| Tsavo 1000 Heritage | Tsavo | region and national parks in south-eastern Kenya |
| Umeme EX | umeme (Swahili) | electricity |

The names have not been checked for trademark conflicts.

## Sources

Utility
- https://www.bajajauto.com/en-ar/motorcycles/boxer-bm150
- https://www.bajajauto.com/en-mx/motorcycles/boxer-bm150
- https://www.tvsmotor.com/en/ke/our-products/tvs-hlx-150x-5-gear

Youth and trail
- https://yamahamotorsports.com/models/tt-r125le/specs
- https://powersports.honda.com/motorcycle/trail/crf125f/crf125f-big-wheel
- https://hondanews.com/en-US/releases/2022-honda-crf125f-specifications
- https://powersports.honda.com/motorcycle/trail/crf250f/crf250f
- https://yamahamotorsports.com/models/26-tt-r230/specs
- https://www.dirtrider.com/story/tests/2022-honda-crf250f-dyno-test

Enduro and motocross
- https://www.ktm.com/en-int/models/enduro/2-stroke/2026-ktm-300-exc/technical-specifications.html
- https://www.betamotor.com/en/bikes/rr-race-2t-300/
- https://dirtrider.com/story/tests/2020-husqvarna-te-300i-dyno-test
- https://www.dirtrider.com/tests/gasgas-ex-300-dyno-test-2024
- https://powersports.honda.com/motorcycle/motocross/crf450r/crf450r
- https://www.ktm.com/en-au/models/motocross/4-stroke/2027-ktm-450-sx-f/technical-specifications.html
- https://www.dirtrider.com/dirt-bikes/ktm-450-sx-f-technical-information

Trials
- https://www.betamotor.com/en/bikes/evo-4t-300/
- https://powersports.honda.com/motorcycle/montesatrials/montesa-cota-301rr/montesa-cota-301rr
- https://www.dirtrider.com/story/tests/2020-gasgas-txt-racing-300-horsepower-and-torque/

Rally
- https://www.ktm.com/en-za/models/travel/2025-ktm-450-rallyreplica/technical-specifications.html
- https://www.1000ps.com/en-gb/model/12556/kove-450-rally
- https://www.cyclenews.com/2025/05/article/2025-kove-450-rally-review/

Dual sport
- https://suzukicycles.com/dualsport/2025/dr650s
- https://www.globalsuzuki.com/motorcycle/smgs/products/2024dr650se
- https://www.kawasaki.com/en-us/products/ProductSpecSheetPDF/2025-klr650
- https://www.kawasaki.com.au/en-au/products/ProductSpecSheetPDF/2025-klr650

Adventure and scrambler
- https://www.triumphmotorcycles.co.uk/motorcycles/adventure/tiger-900/tiger-900-rally-pro-2024
- https://www.ktm.com/en-gb/models/adventure/2026-ktm-890-adventurer/technical-specifications.html
- https://www.triumphmotorcycles.co.uk/motorcycles/classic/bonneville-scrambler-900/specification
- https://www.triumphmotorcycles.co.uk/motorcycles/previous-model-year/scrambler-1200-xe-2024

Electric
- https://starkfuture.com/en-us-CR/products/stark-varg-ex
- https://www.cyclenews.com/2024/12/article/new-2025-stark-varg-ex-specs-and-price/
- https://www.ktm.com/en-jo/models/electric/freeride/2027-ktm-freeridee.html

Names
- https://kaikki.org/dictionary/Swahili/meaning/u/um/umeme.html
- https://storyteller.travel/?p=1869
- https://en.wikipedia.org/wiki/Chalbi_Desert
