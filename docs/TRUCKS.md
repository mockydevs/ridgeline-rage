# Long-haul trucks

Select a tractor in Garage, choose freight and cab finish, then buy it to keep the configuration. An unowned test drive uses the stock setup. Prices and operating characteristics are fictional. Peak engine power is mechanical hp measured at the crank before driveline losses.

| Tractor | Purpose | Gearbox | Torque | Trailer |
| --- | --- | --- | --- | --- |
| Nyati 460 | Regional freight | 12 speeds | 2,250 Nm | Curtain-side |
| Kifaru 540 | Long-distance refrigerated loads | 12 speeds | 2,600 Nm | Refrigerated |
| Simba 660 | High-roof heavy haul | 14 speeds | 3,300 Nm | Curtain-side |

Stop on level ground. Use T to drop the trailer. Reverse toward the pin until the alignment prompt clears, stop and press T to reconnect. B switches to the berth when parked. Trailer position lasts for this drive. Each tractor has one assigned trailer.

## Design references

- [Volvo FH Aero development](https://www.volvotrucks.com/en-en/news-stories/stories/2024/jan/behind-the-development-of-the-volvo-fh-aero-volvo-trucks.html) illustrates how cab corners and an extended front affect airflow. Use this principle for long-haul fairings. Kifaru retains its own grille and cab dimensions.
- [MAN TGX 18.480 GM test](https://www.man.eu/content/dam/man/countries/doc/go-man/TR_11_2022_MAN_Supertest.pdf) provides a reference for mid-power tractors with a broad low-speed torque plateau and a twelve-speed gearbox. Nyati has independently tuned ratios and output.
- [Scania V8 engine range](https://www.scania.com/content/dam/group/press-and-media/exhibitions---events/bauma-2025/v8-truck-brochure.pdf) gives a 3,300 Nm benchmark in the 660 class. Simba uses a custom torque curve, transmission, crest and roof. The game does not simulate individual firing cylinders.
- [SCS MAN TGX configurator](https://blog.scssoft.com/2023/05/introducing-man-tg3-tgx.html) separates cabs, chassis, engines and transmissions. Future priority is compatibility checks between wheelbase, axle count and trailer clearance, then selectable powertrains. Current trucks have fixed drivetrains.
- [SCS tuning pack](https://blog.scssoft.com/2020/03/hs-schoch-tuning-pack.html) shows mounting points for light bars, side protection and steps. Keep roof clearance and mirror visibility checks per cab. Our accessory meshes are generated locally and combined when fitted.

## Sound

Every truck has an engine of its own in `assets/audio/trucks/`, rendered by `python assets/audio/source/trucks.py` (needs numpy): City a four, Beba a six, Rift a five, Nyati a calm thirteen-litre six, Kifaru a loud six, Simba a V8. `audio/truck_audio.gd` mixes the loops by revs and load and adds turbo, brake air, engine brake and horns. No recordings are used.

## Integration

Use Blender in background mode with assets/vehicles/source/build.py for tractor_nyati and tractor_kifaru. Run truck_cabin.py and simba.py separately from the same folder. Simba reuses Nyati wheels, glass, chassis and lights, with an additional 528 triangles visible up close. Update the shared trim in both CarView and TruckShop via CarView.fit_series. Keep the LightSelector mesh in the cab for the high beam control.

Run test_semi, rigid_trucks, test_vehicles.gd, test_traffic_drive.gd, drive_menu and ride_menu. Check the garage from Nyati directly to Simba because both use the same underlying scene. Check parked trailer clearance in busy traffic. Measure frame times with no other projects or test runs active.
