# Car Mechanic & Driving Simulator - Development log

Engine: Godot 4.8 (standard build), GDScript, Jolt Physics, Forward+ renderer. Target: Windows PC.

A feature is listed as complete only when it is implemented and covered by a passing test or
a reviewed screenshot.

## Running

- Play: double-click `play.cmd`, or `godot --path C:\CarDesigner`
- Edit: `godot --path C:\CarDesigner --editor`
- Test: `powershell -ExecutionPolicy Bypass -File tests\run_tests.ps1` (105 suites, eight at a time; 7 to 27 minutes, depending on how fast the laptop runs).
  A single suite: `-Suites career`; in third person: `-Suites wheels+third`; with another car: `-Suites swap_bay@finch_900` (through `-Command "& ..."` for several)
- Review renders: `godot --path . res://tests/screenshots.tscn -- --out=<existing folder>`, plus `--character`, `--cost` (frame time of the character), `--houses`, `--controls`, `--service`, `--economy`, `--career`, `--town`, `--city` or `--shells` for those views

## Building the standalone .exe

The result is one file of about 440 MB that runs without Godot. The settings are in `export_presets.cfg` (preset "Windows Desktop").

1. Install the export templates once per PC. Their version must match Godot exactly (4.8 stable, standard build, not .NET): open the
   project in the editor, then Editor > Manage Export Templates > Download and Install (more than 1 GB). Without the editor: download
   `Godot_v4.8-stable_export_templates.tpz` from <https://github.com/godotengine/godot/releases/tag/4.8-stable>, and unpack the files
   of its `templates` folder into `%APPDATA%\Godot\export_templates\4.8.stable`.
2. Build, in PowerShell in the project folder (Godot does not create the output folder itself). `godot_console` comes with the winget
   install and, unlike `godot`, makes PowerShell wait for each step:

   ```powershell
   New-Item -ItemType Directory -Force build\windows
   godot_console --headless --path . --import
   godot_console --headless --path . --export-release "Windows Desktop"
   ```

   Or in the editor: Project > Export > Windows Desktop > Export Project.
3. The game is `build\windows\CarMechanicSimulator.exe`. Git ignores `build/`: do not commit the .exe or the templates.
4. When you give the game to others, put `assets/cars/LICENSE.md` and `assets/characters/ROCKETBOX_LICENSE.md` next to the .exe. Both are
   also packed inside it, but players cannot open them there.

- The preset packs every resource of the project except `tests/`; `docs/` and `tools/` are left out by their `.gdignore`. Files that are not
  Godot resources (such as .json or .txt) are packed only when they are listed in `include_filter`.
- Saved games stay in the same folder as before, so the .exe continues the game started with `play.cmd`.
- For a build that prints errors, use `--export-debug` in place of `--export-release` and start the `.console.exe` next to the game.

## Controls

| On foot | | In the car | |
|---|---|---|---|
| WASD / mouse | walk / look | W / S | gas / brake, S again when stopped = reverse |
| Shift | sprint | A / D | steer |
| Space | jump | Space | handbrake |
| E | interact | E | start / stop engine |
| V | first / third person | | |
| F | get in a nearby car | F | get out (when stopped) |
| Esc | pause menu | R | automatic: drive/reverse, manual: gear up |
| | | Q | manual: gear down |
| | | Shift | clutch, when "Automatic clutch" is off |
| | | C | cockpit / chase / hood camera |
| | | L, Z, X, H | headlights, left / right indicator, horn |
| | | V | wash the windshield |

On foot also: Tab inventory, I inspect, P career, C crouch, mouse wheel switch item, hold E to work,
left mouse button use what is held (eat, drink, hit, shoot, light), B relieve yourself (desert road only). Gamepad: LT and D-pad left.

Gamepad (Xbox names; PlayStation names are shown for those gamepads):

| On foot | | In the car | |
|---|---|---|---|
| Left / right stick | walk / look | Left / right stick | steer / look around |
| RT | sprint | RT / LT | gas / brake, reverse |
| A, B | jump, crouch | A | handbrake |
| X | interact, hold to work | X | start / stop engine |
| Y | get in | Y | get out |
| LB / RB | previous / next item | LB / RB | gear down / gear up, drive / reverse |
| Back, D-pad up / down | inventory, inspect / career | D-pad up, left / right, down | headlights, indicators, wash |
| RS | first / third person | RS, LS, B | camera, horn, clutch |

Start opens the menu. In menus: D-pad or left stick moves, A chooses, B goes back, LB / RB change tabs, the right stick
scrolls. All of this except Start and Esc can be changed under Controls in the pause menu.

## Architecture

| Path | Responsibility |
|---|---|
| `scripts/ui/main_menu.gd`, `garage_screen.gd` | The start scene `scenes/main_menu.tscn`; the cars in the save, to look at |
| `scripts/core/main.gd` | Creates world, car, player and UI; towing |
| `scripts/core/game_input.gd`, `settings.gd` | Autoloads: actions with their keys, gamepad buttons and names; saved preferences |
| `scripts/ui/controls_screen.gd`, `menu_focus.gd` | Changing keys and buttons; menus by gamepad |
| `scripts/core/mesh_builder.gd`, `sound_bank.gd` | Procedural meshes and synthesized sounds |
| `scripts/interaction/` | `Interactable` (anything usable with E), `HingedPanel` (doors, hood, trunk) |
| `scenes/characters/PlayerCharacter.tscn` | The player: a `CharacterBody3D` with the systems below as nodes |
| `scripts/player/player.gd` | Ties the systems together and runs them in a fixed order each frame |
| `scripts/player/player_controller.gd`, `player_camera_controller.gd` | Movement; first- and third-person camera |
| `scripts/player/interaction_controller.gd` | Crosshair ray, prompts, holding E |
| `scripts/player/vehicle_interaction_controller.gd` | What the body does at a car; getting in and out |
| `scripts/player/tool_controller.gd` | The held item, its movement at work and the hands on it |
| `scripts/character/character_rig.gd`, `humanoid.gd` | Loads any humanoid model; bone names and proportions |
| `scripts/character/character_animation_controller.gd` | AnimationTree state machine; passes on events from the clips |
| `scripts/character/motion_library.gd`, `body_pose.gd` | Clips, generated motions, placeholders |
| `scripts/character/action_catalog.gd` | Which state and hand movement belongs to which interaction (data) |
| `scripts/character/arm_ik.gd`, `first_person_arms.gd` | Hands placed on things; the arms seen in first person |
| `scripts/vehicle/vehicle_config.gd` | Resource type holding all data of a car model |
| `scripts/vehicle/vehicle.gd` | Rigid body; runs controls -> engine -> clutch -> gearbox -> wheels |
| `scripts/vehicle/engine_sim.gd`, `gearbox.gd`, `vehicle_wheel.gd` | Simulation parts without scene nodes |
| `scripts/vehicle/condition/vehicle_condition.gd` | All parts, fluids, temperature, charge, mileage of one car; problem list; save data |
| `scripts/vehicle/condition/component_catalog.gd` | The 46 part types: category, wear rate, crash exposure |
| `scripts/vehicle/condition/*_system.gd` | Fuel, lubrication, cooling, electrical, wear, collision damage |
| `scripts/vehicle/condition/performance_model.gd` | Turns condition into power, grip, braking, shifting, steering |
| `scripts/vehicle/condition/sim_balance.gd` | Time compression for wear, fuel and battery |
| `scripts/vehicle/vehicle_effects.gd` | Steam, exhaust smoke, dust and dirt from the wheels |
| `scripts/service/part_guide.gd` | Arrow on the car that leads to a chosen part, step by step |
| `scripts/core/save_game.gd`, `save_data.gd` | Save file with backup, format upgrades; the shape every loaded entry is checked against |
| `scripts/vehicle/vehicle_driver_input.gd` | Keyboard to pedals; an AI driver can replace it |
| `scripts/vehicle/vehicle_camera_rig.gd`, `vehicle_audio.gd` | Views and sounds |
| `scripts/vehicle/models/` | `CarModel` interface and one builder per car. `BodyModel` makes everything in code; `SculptedModel` puts a modelled body around the same engine bay, brakes and underside |
| `scripts/vehicle/models/car_kit.gd`, `car_materials.gd`, `assets/cars/` | The pieces of a modelled car with their places (steering wheel, mirrors, plates); materials shared by all cars |
| `scripts/horizons/horizons.gd` | The desert road: going there and back, land that grows ahead, wrecks, dangers, saving |
| `scripts/horizons/desert_map.gd`, `desert_chunk.gd`, `desert_surface.gd` | Where road, dunes and places are (all from one seed); 256 m of land, prepared in another thread; grip there |
| `scripts/horizons/road_shells.gd`, `road_place.gd`, `road_loot.gd` | Looks of the 15 kinds of places; what can be used there; what lies there |
| `scripts/horizons/road_needs.gd`, `road_actions.gd`, `road_zombie.gd`, `road_saucer.gd` | Hunger to health; using what is held; the dangers |
| `scripts/world/` | Town, garage, and `SurfaceMap` (road type per square metre; grip, drag, bumps of each) |
| `scripts/ui/` | HUD, gauges, pause menu, full screens |
| `scripts/economy/` | `Wallet`, `PriceList`, `JobCatalog` (data), `RepairJob` (one order), `JobManager` (board, customer's car) |
| `scripts/economy/car_market.gd`, `used_car.gd` | The player's cars; buying, selling and valuing cars |
| `scripts/career/` | `Career` (XP, level, statistics), `AchievementCatalog` (data) |
| `scripts/vehicle/car_catalog.gd`, `upgrade_catalog.gd` | All car models; all upgrades (data) |
| `scripts/world/building.gd`, `fuel_station.gd`, `parts_shop.gd`, `dealership.gd` | Businesses |
| `scripts/core/surfaces.gd`, `assets/textures/`, `assets/shaders/` | Materials with colour, bumps and gloss; car paint, glass, leaves, lawn |
| `scripts/core/props.gd`, `assets/models/` | Photographed models (tools, garage and street things): places one or many |
| `scripts/world/workshop_props.gd` | Materials, roof beams and room light shared by the garage and shops |
| `scripts/world/street_plan.gd` | The list of streets. Roads, sidewalks, lights, lanes, crossings and footpaths are all worked out from it |
| `scripts/world/city.gd`, `city_mesh.gd`, `assets/city/` | Buildings, towers, landmarks, screens, river, bridge and skyline, built at the start from lists of plots |
| `assets/shaders/building.gdshader` | All walls in one material; rooms behind the windows; lights at night |
| `scripts/world/street_life.gd` | Street trees, subway entrances, letter boxes, food carts, scaffolds, park pond |
| `scripts/world/road_relief.gd` | Heights of speed bumps and potholes, for wheels and for the pictures of the holes |
| `scripts/world/road_hazards.gd` | Places bumps, potholes, drains, grates and covers without overlaps, builds them, and lets steam out of some grates |
| `tools/build_city.py`, `build_city.gd` | Draw the wall pictures and pack them; nothing is downloaded |
| `scripts/world/house_models.gd`, `assets/houses/` | Houses of the suburb from model files: colours, collision, night windows |
| `scripts/world/climate.gd`, `sky.gdshader` | Clock, sun and moon, weather, wet roads, street lamp switching |
| `scripts/world/planar_mirror.gd`, `motion_blur.gd`, `color_grade.gd`, `imposters.gd`, `effects.gd`, `ambience.gd` | Mirror, blur, look, distant trees, particle pool, sounds of the surroundings |
| `tests/bake/`, `tests/benchmark.tscn` | Makes the baked pictures; measures the frame rate at fixed places |
| `scripts/world/street_furniture.gd`, `greenery.gd` | Signs, crossings, benches, hydrants; grass, bushes, conifers |
| `scripts/traffic/road_network.gd`, `traffic_signals.gd` | Lanes, turns and right of way; traffic lights |
| `scripts/traffic/traffic.gd`, `traffic_car.gd`, `car_shell.gd` | Cars driven by the computer, and their baked bodies |
| `scripts/traffic/pedestrians.gd`, `pedestrian.gd`, `person_model.gd` | People, the paths they use and their looks |
| `scripts/vehicle/live_mirrors.gd`, `models/dents.gd` | Working mirrors, crumpled panels |
| `data/vehicles/*.tres`, `scenes/vehicles/*.tscn` | One data file and one prefab per car |

Design notes

- Physics runs at 120 Hz with 8 drivetrain substeps. Every tire force is limited to what brings
  the contact patch to rest within the step, which keeps it stable at any speed.
- Vehicles are laid out with -Z forward and the origin on the ground.
- To add a car: `.tres` and prefab scene named after its id, the id in `CarCatalog.IDS`, and a `BodyModel`
  subclass with its measurements. For a modelled body: a `SculptedModel` subclass and `kit` in the data file. A car for traffic
  only needs the data file with a `kit` and its id in `CarCatalog.TRAFFIC` and `Traffic.KINDS`. Then add its limits to `suite_model` and run the swap suites with `@id`.
- Condition runs at 20 Hz. Systems change parts and fluids, `PerformanceModel` alone turns that into
  driving behaviour. New effects belong there, new ways to break things in a system.
- Health = 100 - wear - damage. Wear comes from use, damage from crashes, heat and missing oil.
- A car's own specification (tank, oil, battery sizes, omitted parts, durability, starting condition)
  is in its `.tres` file.

Assets: 20 photographed surfaces and 40 scanned or modelled props are free CC0 files from Poly Haven and ambientCG, listed with
sources in `docs/ASSET_LIST.md`. `tools/fetch_assets.py` (its first lines explain the steps) downloads them again,
`tools/build_photos.py` and `tools/build_models.py`/`.gd` turn them into `assets/textures` and `assets/models`. The game does not need the downloads.
The mechanic, townspeople, clerks and drivers come from Microsoft's Rocketbox library (MIT licence, `assets/characters/ROCKETBOX_LICENSE.md` must stay
with the game): `tools/fetch_people.py` downloads, `tools/build_people.py` and then `.gd` convert. `tools/build_character.py` now only makes test models.
The twelve cars come from Daniel Zhabotinsky (CC BY 4.0, the artist must stay named: `docs/CAR_CREDITS.md`, `assets/cars/LICENSE.md`, Esc > Credits);
`tools/build_cars.py` and then `.gd` cut and convert them. All other meshes and all sounds are generated in code, the remaining surfaces by `tools/build_textures.py`, the house by `tools/build_house.py` (Python with numpy). Adding models, clips and actions: `docs/ANIMATIONS.md`.

## Phase 1 - Playable foundation: complete

- [x] World: highway loop, avenue, two streets, gravel track, proving ground with cones and ramp, houses, trees
- [x] Surfaces with different grip and rolling resistance (asphalt, concrete, gravel, grass)
- [x] Garage with a working roller door that refuses to close on obstacles
- [x] First-person walking, sprinting, jumping, kerb climbing
- [x] Interaction prompts; doors, hood and trunk open and close
- [x] Entering and leaving the car with camera and door animation, choosing a free side
- [x] Driving: engine start/stop/stall, rev limiter, clutch, automatic and manual gearbox, brakes,
      handbrake, suspension, tire grip, drag, collision detection
- [x] Cockpit with working dials and steering wheel, chase and hood cameras
- [x] Headlights, brake, reverse and indicator lights, horn
- [x] Synthesized engine, starter, tire, rolling, crash, door and step sounds
- [x] Driving HUD, pause menu, saved settings, tow-home recovery
- [x] One vehicle: Marlin 1300 (880 kg, FWD, 5-speed)

Measured in tests: 0-60 km/h 6.6 s, 0-100 km/h 15.1 s, 100-0 in 49 m, 60-0 in 18 m (longer on grass).
Rendering at 1600x900 on Intel integrated graphics: 80 to 115 fps across the review views
(42 to 74 fps when re-measured in Phase 2, 69 to 122 fps for the same views in Phase 3: the Phase 2 drop
was not caused by the game).

## Phase 2 - Vehicle simulation: complete

- [x] 46 separate parts per car, each with its own wear, damage, faults and status
- [x] Fuel: use depends on engine work, rpm and part condition; leaks; quality; empty tank stops the engine
- [x] Engine oil: consumption, aging, leaks; low oil damages and finally destroys the engine
- [x] Coolant, brake, transmission and washer fluid, each with level, condition and consequences
- [x] Temperature: thermostat, fan, airflow, boiling, overheating damage, cooling down when switched off
- [x] Battery, alternator and starter: slow cranking, clicking, flat battery, lights that drain it
- [x] Malfunctions: misfires, punctures, slipping clutch, slow or jumping gears, fading brakes, wandering steering
- [x] Collision damage on the side that was hit
- [x] Fuel and temperature gauges, warning lamps and messages, steam, smoke, cracked and missing glass, dead lamps
- [x] Dirty windshield with a working washer
- [x] The starting car is used: 148,230 km and worn parts
- [x] Saving of car condition, position and player position (every minute, on leaving the car, on quitting)
- [x] Roadside assistance: tows home and patches the essentials to 45 %, so the game can always continue

Measured in tests: worn starting car 0-60 km/h in 10.6 s against 6.6 s in new condition.
The vehicle simulation costs 0.1 to 0.3 ms per physics tick.

## Phase 3 - Repairs, tools and inventory: complete

- [x] Inventory (Tab) with one item in hand, mouse wheel to switch; used parts keep their wear
- [x] 10 tools, 7 fluids and 5 repair supplies; storage on the garage shelves
- [x] All 46 parts can be taken off and replaced by hand: right access, right tool, hold E for each step
- [x] Jack on every corner; wheel off to reach brakes and suspension; crouch (C) to work underneath
- [x] Order matters: pads before disc, transmission before clutch, stop the engine, let the coolant cool
- [x] Loose or missing parts have consequences (no start, no drive, no brakes, no steering, oil loss)
- [x] Fluids are poured from containers; oil change with drain pan, funnel and the right grade
- [x] Repairs without replacement for 21 parts, each with a limit to what they can restore
- [x] Inspection screen (I): state, access, tools and steps for every part; exact figures with the scanner
- [x] Multimeter measures battery and alternator
- [x] Unfinished jobs, the jack, inventory and storage are saved

Controls on foot: Tab inventory, I inspect, C crouch, mouse wheel switch item, hold E to work.

How it fits together: `scripts/service/service_catalog.gd` is the data (access, steps, tools, repairs),
`vehicle_service.gd` runs it for one car, and the `CarModel` says where each part is (`register()`).
A new car needs only those `register()` calls. `VehicleComponent.service_step` is the whole state of a job.
`scripts/inventory/` holds items, `scripts/player/tool_controller.gd` shows the held one, `scripts/ui/game_screen.gd`
is the base of full screens.

## Phase 4 - Fuel stations, parts shop, jobs, money: complete

- [x] Money on the HUD, with books of the last 40 entries on the job board; new games start with $350
- [x] A tab for bills that cannot be paid; income settles it first, advances for parts are never taken
- [x] Two fuel stations with different prices: take the nozzle, hold E at the filler, pay per litre as it flows
- [x] Walk-in parts shop: every part new or used (65 %, half price), tools, fluids and supplies; buys what is carried
- [x] Basic tools (screwdriver, wrench, socket set, tire iron, jack) lie on the garage shelves; the rest is bought
- [x] The garage shelves are real storage: what is put there stays there
- [x] Job board above the workbench: 16 kinds of jobs, harder ones come with higher career levels (since Phase 5)
- [x] The customer's car really comes with those faults and can be inspected, driven, jacked up and towed
- [x] Payment follows the state of the car: advance for parts, labour, 20 % bonus for excellent parts,
      part of the advance back for used or repaired parts, a bill for new damage and missing parts
- [x] Giving a job up costs the advance and any harm done
- [x] Roadside assistance costs $60 plus the patching. The tab for it ends at $500, beyond that help is free
- [x] Money, offers and the customer's car with half-finished work are saved; saves from Phases 2 and 3 still load

How it fits together: prices are only in `price_list.gd`, jobs only in `job_catalog.gd`. A job is a set of
part healths and fluid levels; `RepairJob.configure()` turns it into a `VehicleConfig`, so customer cars use the
same prefab, simulation and repair code as the player's. `RepairJob.open_points()` decides whether it is done.
`Main._adopt()` connects any car to the player. The fuel nozzle is a borrowed `InventoryItem`, so filling up
uses the same code as pouring from a canister.

## Phase 5 - Career, dealership, cars, upgrades: complete

- [x] XP from jobs (one per dollar of labour, a quarter more for excellent work), driving (5 per km) and achievements
- [x] 10 levels. Each pays a reward and raises wages by 5 %; levels 2, 3 and 5 bring harder jobs
- [x] 22 achievements with progress, statistics and a list of own cars on the career screen (P)
- [x] Three more cars with all 46 working parts: Finch 900 (hatchback), Bison 4x4 (all-wheel drive estate),
      Harrier GT (rear-wheel drive coupe)
- [x] Dealership on Broadway: display cars, new cars in ten colours, three used cars with real wear and known
      faults, and selling own cars from the lot. The Bison needs level 3, the Harrier level 5 when new
- [x] Up to four own cars, all standing in the world; any of them can be towed home
- [x] Customers bring all four models
- [x] Upgrades at the garage workbench: engine, radiator, gearbox and clutch, tires, brakes, suspension, weight, each
      in three stages (levels 1, 3, 5), and a respray. They change the values the simulation runs on
- [x] Career, own cars, upgrades, paint and dealer offers are saved. Saves from Phases 2 to 4 still load,
      and jobs done before count towards the level

| Measured in tests | 0-100 km/h | 100-0 | Top speed |
|---|---|---|---|
| Finch 900 | 16.9 s | 50 m | 135 km/h |
| Marlin 1300 | 15.1 s | 49 m | 145 km/h |
| Bison 4x4 | 14.0 s | 49 m | 150 km/h |
| Harrier GT | 7.4 s | 43 m | 214 km/h |

A Marlin with every upgrade: 0-80 km/h in 6.0 s instead of 10.1 s, 80-0 in 25 m instead of 32 m.
Frame rate with four own cars and the display cars: 67 to 111 fps in most views. One run that shared the
computer with the test suites went down to 47 fps.

How it fits together: a `Vehicle` works on its own copy of its `VehicleConfig`; `UpgradeCatalog.apply()` writes the
upgraded values into it, so no system knows about upgrades. `BodyModel` holds the shared body code and each
car changes its measurements. `CarMarket.estimate()` values a car by the health of each part, weighted by price.
Tests check that a new car is worth more than its parts, and that restoring used cars is no money machine.

## Phase 6 - The living town: complete

- [x] Day and night: a day takes 48 minutes; sun, moon, stars, dusk, 26 street lamps and lit windows. The couch in
      the garage lets time pass until morning, midday or evening. Clock and weather are on the HUD
- [x] Weather: clear, cloudy, rain, thunderstorm and fog, changing gradually by itself
- [x] Rain has consequences: wet roads give less grip (worn tires much less), drops cover the windshield, wipers
      work by themselves while somebody drives with power on, dirt washes off, roofs keep the rain out
- [x] Traffic lights at both town crossings, with lamps for people; stop signs at five highway junctions
- [x] 45 road signs: stop, yield, speed limits, bends, lights ahead, crossings, directions, street names, bend boards
- [x] Up to 14 cars that keep lanes, distance and limits, give way, indicate, brake for people, honk at and drive
      around things that block the road, and use their lights
- [x] Crashing into them: they become real rigid bodies, stand with hazard lights, then drive on or are removed
- [x] Up to 16 people who walk the sidewalks, cross on green or at zebra crossings, carry umbrellas in the rain
      and jump aside after a moment to react. Hitting somebody costs $250; they get up again
- [x] Better art: dents that follow the damage of hood, trunk, doors and bumpers, working interior and driver's
      mirror, kerbs, house details, grass, bushes, conifers, new sky, staff in the shop and at the dealership
- [x] Settings for the amount of traffic and people and for the mirrors
- [x] Time, weather and wet roads are saved; saves from Phases 2 to 5 load and start on a clear morning

Measured in tests: 60-0 km/h takes 18 m on dry roads, 22 m in the wet and 39 m in the wet on worn tires.
A busy town costs about 0.13 s of processor time per second of play (0.07 s without traffic).
Rendering at 1600x900 on Intel integrated graphics: 59 to 112 fps outside, 45 (rain) to 57 fps from the driver's seat with mirrors.

How it fits together: `RoadNetwork` derives lanes, turns, conflicts and speed limits from the road measurements in
`World`. A `TrafficCar` slides along a lane as a kinematic body and only `crash()` makes it a dynamic one, just before
contact. `Traffic.things` is the list of circles that drivers and people avoid. `CarShell` bakes the detailed
car model into eight surfaces; the display cars at the dealership use it too. `SurfaceMap.wetness` is the only
link from weather to grip. Dents are a blend shape set from `VehicleComponent.damage`, so repairs and saves need no extra code.
Tests switch traffic and weather changes off, except in the suites about them.

## Player character: complete

The mechanic is an artist-made figure (see "People" below). Another rigged model placed in `assets/characters/player/` replaces it without code changes.

- [x] `PlayerCharacter.tscn`: `CharacterBody3D` with a capsule that follows standing and crouching
- [x] Rigged humanoid, 1.81 m, 52 bones with fingers, 7,470 triangles, colour and relief pictures, LODs
- [x] Loader for other humanoid models: bone names, scale, facing, rolled bones, A-pose, texture limit
- [x] Third person (V): camera follows, stays out of walls; the character turns to where it walks; sprint, jump, crouch
- [x] First person: body only throws a shadow, arms and hands of their own, drawn in front of walls
- [x] AnimationTree state machine with 23 states; walking and running blend by speed
- [x] Motions come from clips, else are generated in code, else a marked placeholder. Standing, walking, running, repairing, kneeling, jumping and changing seats are recorded (15), the other 11 generated
- [x] Hands are placed on tools, parts, doors, lids and the steering wheel; the body steps up and leans to reach them
- [x] Doors, trunk and bonnet, engine inspection, oil check, refuelling, pouring, tire change, wrench, battery,
      repairs, jack: the animation runs with the real interaction. Doors, lids and the inspection screen wait for its events
- [x] New: checking the oil with the dipstick reports the real level and condition
- [x] Getting in and out with animation, walking around the car first if needed

All suites about the character also passed with a second test model that has Mixamo
bone names, centimetres, rolled bones and lowered arms, and with a clip loaded from a file.

How it fits together: `InteractionController` finds the target, `Interactable.action()` names the action,
`ActionCatalog` gives state and hand movement, `VehicleInteractionController` runs it, and the clip reports back through
`CharacterAnimationController.event`. Effects stay in `HingedPanel` and `VehicleService`.

## People: complete

- [x] 15 figures from Rocketbox: mechanic, shop clerk, car dealer, six women and six men in town; 7,000 to 9,000 triangles each,
      simpler versions with distance. Before anybody appears twice in town, all twelve have had their turn
- [x] Recorded walk for women and men, run and standing. Steps follow the real speed. Clerks breathe and shift while in view
- [x] Four seated drivers for traffic, cut off below the hips, not drawn beyond 120 m
- [x] The mechanic's recorded walk and run have longer steps (1.75 and 3.40 m for two steps instead of 1.21 and 2.11), because the player is faster

All figures have the same 52 bones in T-pose without rotations, so any motion of the library `assets/characters/people/motions.scn` fits all.
Measured on 30 December against the version before, alternating, 30 views at 1600x900 on high, two runs each: 50 fps on average in both, with fewer
draw calls now. 16 people cost about 130 ms of processor time per second in both. Pictures: `docs/people_before_after.jpg`.

`Skeleton3D.motion_scale` holds the height of the hips. The skin keeps the original posture with lowered arms as its reference.

## House model: complete

- [x] Coastal villa (`assets/houses/villa.glb`), an original design: recessed arched windows with curtains, barrel-tile hip
      roofs, porch, garage with a terrace above, shutters, planting, palms, baked shading, PBR textures, LODs
- [x] 48 plots use it in seven colours, half of them mirrored, with paved path and driveway and lit windows at night
- [x] Any model in `assets/houses/` is used; see the README there. Without one the simple houses return
- [x] Collision follows the walls; the porch can be entered. Benches, hydrants and signs keep out of driveways

About 21,000 triangles nearby, 13,000 beyond 75 m, fewer with LODs. 91 to 117 fps in the review views at 1600x900.

## Hardening after an outside review: complete

- [x] Everything read from the save is checked for type, shape, finite numbers and a place inside the town
      (`SaveData`). Wrong entries are left out and get their defaults. **A new entry in any `to_dict()` must also be
      added to the shape in `save_data.gd`**; suite `broken_save` fails when it is missing
- [x] A save that cannot be used at all is renamed to `*.unreadable`, the backup is loaded and the player is told
- [x] `SaveGame.steps`: one function per change of the save format. Still version 1, so none is needed yet
- [x] A patched puncture earns the bonus for excellent work; the job screen says so. The advance for the unused tire
      still goes back
- [x] Values and job choice skip parts a model lacks; a car without parts gives no invalid numbers
- [x] Chase camera stays out of other cars and loose things, and glides back
- [x] Planting ends after 6,000 tries; trees and bushes are drawn in cells of 110 m
- [x] Graphics setting (low, medium, high) for shadows, rain and edge smoothing. Low: 76 to 165 fps in the town views, high: 52 to 149

## Gamepad and changeable controls: complete, not tried with a real gamepad

- [x] Every action has a keyboard or mouse slot and a gamepad slot in `GameInput.ACTIONS`; a new action needs only a line there
- [x] Analog gas, brake, steering and walking; look speed and reversed look in the settings
- [x] In the car the view swings back when the stick is let go
- [x] Hints on screen name the keys as they are set, and switch with the device used last
- [x] All screens, the pause menu, its question and its drop-down list work by gamepad
- [x] Controls screen: a key in use is swapped, so no action is left without one and none clash. Changes are kept in
      `settings.cfg`; wrong entries there are ignored. Esc and Start are fixed
- [x] The game pauses when the gamepad in use is disconnected

Code reads single presses with `GameInput.began(event, action)`: a trigger sends many events while it is held.
Tests must send gamepad events between physics steps (`press`, `pad` and `stick` in `test_runner.gd` do).

## Off-road driving, slower wear, finding parts: complete

- [x] Fixed: wheels without drive locked up on grass, so most cars crawled along with the driven wheels spinning
- [x] Each surface has its own grip, rolling drag, drag that grows with speed, unevenness and steering response
      (`SurfaceMap`). 0-60 km/h with the Marlin: 6.6 s asphalt, 7.8 s gravel, 14 s grass. The Bison 4x4: 6.0, 6.1, 7.8 s
      (`soft_ground_drag` in its `.tres`). In the same bend a car turns about half as far on grass as on asphalt
- [x] The unevenness only acts on the suspension; the ground is drawn and collides flat, so nothing crashes on it
- [x] Dust on dry gravel, soil on grass
- [x] Parts wear about four times slower than before, the clutch six times (`SimBalance.WEAR`, constants in `WearSystem`).
      Per 100 km of constant stop-and-go: front pads 6 %, front tires 5 %, clutch 15 %. Wear already in a save stays
- [x] Brakes can be worked on from the left or the right wheel of the axle; one set of pads covers both wheels
- [x] Looking at a wheel names worn parts behind it
- [x] "Show me on the car" in the inspection screen: an arrow with the next step, the tool, and where to get what is missing.
      Works for all 46 parts. Not saved

## Better graphics: complete

- [x] Photographed surfaces: roads, repairs, pavements, concrete, garage floor, gravel, lawn, soil, plaster, wood, roof sheets,
      shutter, leather, cloth, rubber, bark, roof tiles; photographed leaves, hedges and grass. Generated still: painted blocks,
      brushed metal, paint flakes, lamp ribs, spruce needles
- [x] 42 props from the downloaded models, each one mesh of at most 10,000 triangles with simpler versions for the distance: tool
      trolley and chest, racks, cartons, drums, tires, compressor, vise, drill press, hand tools on the wall, benches, bins, hydrants,
      a wire fence round the garage yard, concrete blocks at the far edge of the proving ground
- [x] Screwdriver, wrench, ratchet, multimeter and fuel canister in the hand are photographed models too. Jack, tire iron,
      funnel, drain pan, scanner and bottles are still built in code
- [x] Cars (these bodies are the backup now, see the next chapter): rounded front and rear, side crease, wheel arch lips, panel gaps, real pillars with rubber seals and trim, glass that
      reflects at an angle, lamps with reflector, cover and frame, new alloy and steel wheels and tires, clearcoat paint with
      flakes, cushioned seats, manifolds, belt, wiring and pipes in the engine bay. Part ids and work points are unchanged
- [x] Traffic uses the same bodies, with simpler versions by distance (`ImporterMesh`)
- [x] World: broadleaf trees, spruces, bushes and hedges from leaves that move in the wind, lawn with bare spots, wheel tracks on
      the roads, grey backs on road signs. Trees and hedges have a simple version beyond 75 m. All trees stand where they stood
- [x] Garage, parts shop, dealership and fuel station furnished and textured; reflection probes light the rooms.
      The garage has a window and new solid objects along the right wall
- [x] Soft contact shadows (SSAO) on high graphics only; extra grass from medium up

Measured at 1600x900 on Intel integrated graphics: high 38 to 95 fps, mostly 45 to 60, medium 47 to 129, low 58 to 150.
The photographed surfaces and models cost 0 to 10 fps per view on high.
Before this work the review views mostly ran at 75 to 100 fps on high. Pictures: `tests/screenshots.tscn` with `--cars`, `--places` or `--props`.

This is not the level of a big studio game: people have still faces, no ray tracing.

## Modelled cars: complete

- [x] The four cars of the player have bodies, glass, lamps, seats, dashboards and wheels by Daniel Zhabotinsky (`docs/ASSET_LIST.md`, group 6)
- [x] Hood, trunk or tailgate and both front doors open. Doors and tailgates were cut out exactly along the grooves of the panels, with
      edges and linings added. The Finch and the Harrier have a full hatch with window, the Bison a back door that swings sideways
- [x] All 46 parts, their work points, fluids, gauges, live mirrors, cracks in the glass, dents, rain, dirt and resprays work as before.
      Engine bay, brakes and underside are the game's own and were fitted into each body
- [x] Eight more kinds of cars in traffic, each with its own cabin and lamps
- [x] Data that changed with the bodies: axles, track, collision boxes; the Bison has larger wheels (0.37 m) with gears and brakes to match
- [x] Credits screen in the pause menu, required by the licence
- [x] Backup: the bodies made in code still build and are tested (`suite_bodies`). To go back, set `model_script` in `data/vehicles/<car>.tres`
      to `marlin_model.gd`, `finch_model.gd`, `bison_model.gd` or `harrier_model.gd`; traffic follows by itself

`suite_bodies` checks that nothing pokes through a closed hood, wheels fit arches and data, heads fit under roofs and no part hangs loose.
Dents move every layer of a panel (skin, lining, trims, badges) by the same amount, so nothing shows through; metal around panes and plates stays flat.

Measured on 30 December, old and new cars alternating, three runs each, 20 views in town at 1600x900 on high: 51.6 fps on average with the
old cars, 54.7 with the new ones, about the same number of draw calls. Pictures: `docs/cars_before_after.jpg`.

## The city: complete

The small town became a city in the style of New York. Garage, shops, fuel stations, test track, highway and gravel track
stay where they were, so saved games keep working.

- [x] Street grid: Broadway, 5th, 8th and Park Avenue, 42nd and 14th Street inside the highway loop; six crossings with
      lights, double yellow lines, yellow signal heads, green street names; 48 lanes and 108 turns for traffic
- [x] 183 buildings from fixed plots, 9 kinds of walls: brick, tenements with fire escapes, brownstones with stoops, limestone, cast iron,
      art deco, glass, bronze and concrete; cornices, water towers, roof huts. 30 towers over 60 m, the highest 285 m
- [x] Three landmarks in the manner of famous ones, but not copies: a stepped tower with a mast, one with a steel crown, a glass prism
- [x] 220 shops with names, awnings and shutters; rooms and shelves are seen behind the glass, and windows light up at night
- [x] Ten moving screens at Broadway and 5th Avenue, all with invented brands; painted advertisements on bare walls
- [x] Park with a wood, a pond, lamps and benches; river with quay and railing, suspension bridge, skyline on the other shore
- [x] Street trees, six subway entrances, letter boxes, newspaper boxes, hot dog carts, scaffolds, steam from grates
- [x] Up to 18 cars instead of 14, every third a yellow cab with a lit sign
- [x] Cars that were held up until their light turned red now wait instead of still driving across
- [x] Every building is solid. A save made where a house stands today brings the player and car home instead
- [x] Test suite `city`: overlaps, free roads and footpaths, solid buildings, cabs, night lights, old saves

The city is built in 0.2 s when the game starts. Measured on 30 December at 1600x900 on high, town and city alternating, three runs each,
eight views: 65 fps on average in the old town, 53 in the city. When the laptop is hot, both are slower (36 and 29 before the last savings).
All 99 suites passed, `traffic_1` and `traffic_3` after changes in a second run. For `traffic_1` the lowest average speed that is
accepted went from 18 to 14 km/h, because there are six crossings with lights instead of two.
Pictures: `docs/city_before_after.jpg`; more with `tests/screenshots.tscn -- --out=<folder> --city` (`--only=<name>` for some of them).

## Main menu: complete

- [x] The game opens on a menu: Continue, New game, Garage, Quit; by mouse, keyboard or gamepad
- [x] Continue and Garage can only be chosen with a usable save (or a usable backup, which the menu then says)
- [x] New game asks before it deletes a save. Without a usable save it starts at once; damaged files put aside are kept
- [x] Garage shows level, money and the cars in the save with mileage, condition and what needs work. It changes nothing
- [x] Test suite `main_menu`

The menu is a scene of its own and `scenes/main.tscn` still loads the save by itself, so tests and review renders start the game directly.
"Start over" in the pause menu goes straight into the new game, not back to the menu.

## Graphics effects and speed: complete

What was asked for, and how it is done. "Before" means it was already in the game.

| Wish | In the game |
|---|---|
| Procedural noise | Before: ground, clouds. New: one shared noise breaks up the repetition of roads, pavements and floors |
| Normal, roughness maps, ambient occlusion | Before: about 20 surfaces, SSAO on high. New: also for all trims of the buildings, and the baked light of the city below |
| HDRI sky | Three HDR cloud pictures (clear, cloudy, rain), worked out by `tests/bake`, lit anew for every hour. A photographed sky would stand still, so it does not fit day, night and weather |
| Soft shadows | Sun shadows get softer with distance from what throws them (high). One soft shadow from the garage lamp |
| Planar reflection | `planar_mirror.gd`: one mirror for the ground. Runs only on high, at half size, near the pond, in the garage and dealership, or on wet roads |
| Subsurface scattering | Skin of the mechanic, townspeople and drivers |
| Particles | Before: rain, steam, smoke, dirt. New: sparks, dust and splinters in crashes, tire smoke, spray, splashes, leaves in the park, dust in the garage air |
| Volumetric light | Haze with beams of the sun and lamps (high) |
| Motion blur | `motion_blur.gd` as a compositor effect; the cabin of the own car stays sharp. High only, switch in the pause menu |
| Colour grade | `color_grade.gd`: a colour table, and saturation by hour and weather |
| Frustum culling | The engine does it. New: grass, trees and street things are split into cells, so that it has something to leave out |
| Occlusion culling | The houses had occluders, but the project setting was off. It is on now, and the garage walls, roof and door hide the city too |
| Draw call batching | Before: MultiMesh for plants and props. New: all trims of the buildings share one material |
| Billboard imposters | Trees beyond 75 m are pictures from eight sides, with normals (`imposters.gd`) |
| Light baking | `assets/city/sky_light.res`: how much sky every spot of the streets and walls sees |
| Object pooling | Before: traffic and people. New: particle bursts (`effects.gd`) |
| Mesh quantization | Meshes made in code (city, plants, furniture) are stored compressed. The model files of props and cars are not |
| Trim sheets | `assets/city/trims*.res`: eight strips for plaster, mouldings, boards, steel, sheet metal, coping, felt and canvas |
| Tree shaking | `tools/unused_assets.gd` finds files that nothing uses; `-- --write` leaves them out of the export (4 files, 2.8 MB) |
| Audio synthesis | Before: all sounds. New: hum of the city, wind, birds, crickets, wet tires, echo in the garage |
| Procedural generation | Before: the city. New: trim sheet, clouds, tree pictures and baked light are made from it by `tests/bake` |

Not done, with the reason:

- Godot's own lightmaps: they need a scene made in the editor and a sun that stands still. Here the world is built at the start and the
  sun moves, so only the light of the sky is baked.
- Tree shaking of the engine itself needs a self-compiled Godot.

After changes to buildings run `tests/bake/bake.tscn -- skylight`, after changes to trees `-- imposters` (`suite_graphics` checks the first).
Low and medium graphics go without mirror, haze, motion blur and soft sun shadows.

Measured with `tests/benchmark.tscn` on 31 December (Ryzen 5 3600XT, RX 6600 XT, 1920x1080, high), old and new version in turn, two runs each.
Aim: 60 fps everywhere and no lower average than before.

| Place | before, fps | after, fps |
|---|---|---|
| Average of 18 still views | 118 to 121 | 148 to 155 |
| Garage, door shut | 119 to 121 | 96 to 99 |
| Outside the garage | 108 to 110 | 126 to 160 |
| Broadway | 106 | 161 to 164 |
| Broadway in the rain | 100 to 104 | 94 to 104 |
| Crossing at night in the rain | 123 to 132 | 81 to 142 |
| Avenue at night | 101 to 107 | 176 to 178 |
| Drive through the streets | 101 to 102 | 133 to 137 |
| Drive, slowest 1% of frames | 62 to 65 | 35 to 36 |

The garage and rain pay for mirror and lamp shadow. The slowest frames of the drive became slower. Draw calls fell by about 40%.
Video memory rose from 1341 to 1556 MB, the start takes 0.5 s longer. Not measured on the laptop with Intel graphics.
All 101 suites passed.
Pictures: `docs/graphics_before_after.jpg` (left before, right after).

## Light, plants and camera: complete

| Wish | In the game |
|---|---|
| Sun and sky light | Warm sun (stronger than before), cool light in the shade; neutral in the shut garage |
| AgX tone mapping | Replaces ACES; bright things fade to white softly |
| SSAO and SSIL | SSAO was there; SSIL is new, high graphics only |
| SDFGI | Works, but is off until switched on under Esc > View. It costs about 1 to 2 ms per frame and up to 350 MB of video memory, and shaded streets get darker. MSAA is off while it is on: the gaps in the depth picture described under "Daytime realism" turned into dark lines all over shaded places. SMAA smooths the edges alone then (`Settings.edge_smoothing()`) |
| Fog and ground mist | Depth fog was there. New: drifting mist over lawns and the pond in the morning, at night and after rain (`mist.gdshader`), thin over roads and paths |
| Outward leaf normals, wind | Leaves are lit as one round canopy; the gusts are moving noise and the same for trees and grass. Pictures of distant trees made again |
| Bending grass | `meadow.gdshader`: vertex alpha is 0 at the root and 1 at the tip |
| Material mask | `ground_mask.gd`: dry grass, then earth along paths, at doorways, benches, lamps and the pond |
| MultiMesh | `meadow.gd`: 20,000 tufts and 3,000 flowers around the camera, medium 7,000 and 800. They fade out at 23 m and cast no shadows; the thinner grass from before goes on to 62 m |
| Fill light, local lights | `local_lights.gd`: weak light on the character in third person; 197 park lanterns and shop windows share 10 real lights |
| Field of view, depth of field | `lens.gd`: 60 to 95 degrees, wider at speed; the background blurs when something is looked at from close by |
| Edges, vignette, grain, dust | SMAA on top of 2x MSAA on high, smooth edges on leaves and grass, dark corners and grain, dust on the lens where something glows |
| MSAA, VSync, shadows, fps | High uses SMAA with 2x MSAA; 4x MSAA gave no clear difference in speed and its look was not compared. New under Esc > View: VSync, frame limit, frame rate display. Shadow sizes stay as they were |

Measured on 31 December like above, version before and this one in turn, two runs each, high: average of 18 still views 144 before, 120 to 124 now;
Broadway 148 to 160 before, 134 to 138 now; drive 132 to 145 before, 114 to 116 now; garage 86 to 92 before, 83 to 84 now. Medium: 137 on average.
In the rain the frame rate jumps between 60 and 125 with the same settings, probably because the graphics card changes its clock speed; this also
happened before, but less often. Video memory 1556 before, 1651 MB now. Pictures: `docs/graphics2_before_after.jpg` (left before, right after).
All 101 suites passed; `daylight` after a correction of the sun in a second run.

## Billboards and city lighting: complete

`signage.gd` draws all signs, `screen.gdshader`, `neon.gdshader` and `halo.gdshader` their looks.

| Wish | In the game |
|---|---|
| LED, LCD, backlit vinyl | 10 screens at the crossing and 14 boards on roofs. LED walls show single red, green and blue lamps from close by, LCD walls their panels, vinyl the tubes behind it |
| Glow and different brightness | Every board has its own brightness, modules age differently, LED is darker from the side |
| Wear and content | Dirt, streaks of running water in the rain, dead lamps, short signal faults, a tube that flickers. 16 advertisements change every 11 seconds |
| Coloured light on the surroundings | One lamp without shadows in front of each board follows its colours; SSIL adds light close by and the planar mirror shows the boards in wet streets (both high only). `AreaLight3D` was tried: 3 took 2.5 ms, 24 took 5 ms per frame, so it is not used |
| Haze and halos | Lamps and boards light the volumetric fog (high); a halo around each street lamp and lantern on all levels |
| Dark nights | Ambient light at night 0.36 instead of 0.6, darker haze, brighter street lamps |
| Colour temperature | Side streets 2100 to 2700 K, Broadway 3650 to 4250 K, homes about 2700 to 3200 K, offices about 5000 to 6000 K; neon in magenta, cyan, red, violet, green |
| Windows | Rooms are dark, dim or bright, some have a television, offices light whole floors; fewer are lit after midnight |
| Speed | Screens, neon and halos are one MultiMesh each, no new shadows, lamps fade out at 70 to 100 m |

Measured on 31 December, version before and this one in turn, two runs each, high: average of 18 views 131 before, 111 and 124 now. Clear night
at the crossing 162 before, 109 and 151 now; avenue 154 before, 148 now. Medium 141. Video memory 1651 before, 1743 MB now.
Rain at night: 130 before, 54 now in both runs. A longer test of that view jumped between about 58 and 128 with the same settings, also with all
new lamps switched off (4 of 6 samples slow), so the lamps are not the only cause; the cause of the jumps is not found. In the fast state the lamps take 0.5 to 0.9 ms;
their range was reduced after these runs. Pictures: `docs/graphics3_before_after.jpg` (left before, right after). All 101 suites passed; the four that
concern signs and light once more after the last change.

## Daytime realism: complete

| Wish | In the game |
|---|---|
| Sky | `sky.gdshader` and `air.gd` work out Rayleigh and Mie scattering and ozone from the angle of the sun, the same in the shader and in GDScript, so sky, haze and sunlight always fit together. Two layers of clouds; thin parts glow around the sun |
| Haze | `fog_aerial_perspective` 0.75: far houses take on the colour of the sky behind them |
| Sun and shade | Sunlight is white light minus what the air takes away: warm by day, orange when low; bluish light from the sky. AgX and SSAO as before |
| Shadows | High: 4 blended pictures of 4096 / 2 pixels up to 190 m (the first reaches 9 m); medium 2 pictures up to 90 m. Smaller biases |
| Plants | `plant.gdshaderinc`, shared by leaves, bark, grass and imposters: light through leaves, trunk sway, branches, fluttering tips. Every plant has its own rhythm, hue and gloss |
| Smoke and steam | `smoke.gdshader`: soft against walls, a lit and a shaded side, glow against the sun, dissolves from its thin places. Used for road grates, cars and dust. Curl noise moves the steam |
| Reflections | `street_probes.gd`: 10 reflection probes along Broadway and the avenue for paint and glass, redrawn one at a time when the light has changed by 0.4 hours (high only). Wet ground keeps the planar mirror. Water has the specular value of real water |

Tried and left out:

- **Contact shadows.** With MSAA the RX 6600 XT delivers a depth picture in which blocks of four rows are empty. Contact shadows became dashed lines.
  Without MSAA they are fine, but leaves and wires need MSAA. `smoke.gdshader` works around the same gap by asking neighbouring rows.
- **SSR.** About 1 ms per frame, and the planar mirror already shows wet streets better.
- A healthy engine still blows no visible smoke, because smoke tells the player about a fault.

An older flaw turned up: with a low sun, the soft shadow filter lost the shadows of houses standing in front of the shadow picture, and whole streets were lit through
walls. `directional_shadow_pancake_size` 400 cured it, so narrow streets are now rightly in the shade in the morning and evening.

Measured on 31 December, version before and this one in turn, two runs each, high: average of 18 views 113 and 115 before, 109 and 108 now; driving
109 and 110 before, 129 and 125 now. Medium 140. Video memory 1743 before, 1754 MB now. Dusk and foggy morning ran at 57 to 59 in both runs of
this version (before: 128 and 61, 138 and 136); rain on Broadway 86 and 55 (before 110 and 60).

Those jumps between about 130 and 60 were there before. Part of the cause is known now: physics runs 120 times a second, so after one long frame three or four
steps come at once; the graphics card waits and takes twice as long for the next picture, most likely because it lowers its clock; that frame is
long again. `steady_pace.gd` allows at most two steps per frame, so the clock of the game waits for a moment instead, and gives a computer that stays under
50 frames per second its full number of steps back. Without it this version averaged 80 and 88. It does not prevent every slow spell.
During one, the game itself runs a little slower too (about 95 instead of 120 steps a second).

Pictures: `docs/graphics4_before_after.jpg` (left before, right after).

## Advertisements, lettering and placement: complete

| Wish | In the game |
|---|---|
| Sharp lettering | Letters are stored as distances to their edge (one channel for headlines, one for small letters, one for boxes), so the shaders draw a crisp edge at every distance and angle. `assets/signs/` holds the finished pictures |
| Typography | `ads.gd` lists 12 brands and 6 painted walls. Each has a wordmark, a headline, a tagline and small print in fonts that suit it, with drop shadow, badge and knockout box |
| Layouts | `tests/bake/ad_painter.gd` draws logo, hero picture, badge and text from shapes: three layouts in 2:3, two in 16:9, one in 4:1, two for painted walls. Nothing is ever stretched |
| Painted walls | `mural.gdshader` reads the same brick picture and relief as the wall below, so joints and bumps show through. Paint is thinner in the joints and on the edges, flaked in patches, bleached and streaked with soot |
| Mounted signs | Box, border, steel brackets to the wall; print has gooseneck lamps whose cones match the light on it. Roof boards stand on a steel truss with crossed braces |
| Shop names | `letters.gdshader`: 33 names in sheet metal with real depth. One flat quad each; the shader follows the ray through the letters. Lit from the front, from behind, or not at all |
| Placement | `sign_places.gd` knows every wall with its windows, fire escapes, roof huts, tanks and air conditioning. It refuses whatever covers a window or another sign, hides behind a fire escape or reaches over a corner |
| Screens at the crossing | Hang on clad parts of the wall which take the place of whole windows |
| Painted walls, choice | Only bare side walls, above the house next door, checked with rays from the street; the brand that stands out best from the bricks |

After changes to the brands run `tests/bake/bake.tscn -- signs` (about 40 seconds), after new shop names `-- names`. The painter reads fonts of Windows and Office
(`C:/Windows/Fonts`), so it needs a PC that has them; the game itself only contains pictures of the letters, no font.

Street signs and small boards keep `Label3D`, now with a narrow, bold MSDF version of the engine's own font (`Signage.print_font`).

The random numbers of the city were left alone: all houses are the same as before.

Measured on 31 December in turn with the version before, two runs each, high: averages 60 and 97 before, 97 and 83 now. The slow spells described above decide
these averages; views without one in either version cost the same (crossing 6.0 ms before, 6.1 ms now; SoHo 6.0 and 6.2; Midtown 5.9 and 6.0). Dusk, foggy
mornings and rain on Broadway stay at 45 to 57 during a slow spell in both versions. Medium 130. Video memory 1754 before, 1680 MB now. Two runs each started in
5.1 and 5.5 s before, 5.8 and 6.7 s now; loading the pictures takes 0.13 s of that, choosing the painted walls about 0.12 s.

Pictures: `docs/graphics5_before_after.jpg` (left before, right after).

## Speed bumps, potholes and grates: complete

- [x] 11 speed bumps on the side streets, 24 m before crossings with lights and between the houses with gardens; none on Broadway or the highway
- [x] 75 potholes, most on 14 St and 8 Av, where the wheels run; some hold rainwater, all fill up in the rain
- [x] 112 storm drains at the kerbs, 50 grates and 54 manhole covers in the lanes. 22 of them steam; steam comes from nowhere else (the roof vents have none now)
- [x] Springs are pressed in and rebound, wheels drop into holes, the wheel on that side pulls at the steering, the view trembles, it thumps or bangs, puddles splash
- [x] Traffic slows to 20 km/h for bumps and rocks over both; people step over bumps

How it fits together: `RoadRelief` holds every bump and hole and answers how high a round tire stands at a place (`tire()`: it bridges short holes and
climbs an edge before it is on it). `VehicleWheel._follow_relief()` adds that to the hit of its ray, so the ground stays one flat collider. Bumps have
real shapes too, on the layer "road", for feet only. The six hole shapes are small pictures: the shader `pothole.gdshader` marches through the same
picture that the wheels read, so a wheel drops where the hole is seen. `RoadHazards.taken` is the list of rectangles already used on the roads.

Bumps and potholes do no damage to the car. Grates are flush and are not felt. Feet do not sink into potholes. Suites: `hazards`, `hazards_drive` (all four cars).

Measured on 31 December at 1920x1080 on high (RX 6600 XT), before and after in turn, two runs each, 7 views: 111 and 109 fps before, 109 and 107 now;
the start takes half a second longer. Another program used the computer during part of the runs. Pictures: `docs/road_hazards.jpg`, made with `--hazards`.
Together with the advertisements (merged on 31 December), 6 views, one run each: 73 fps without the road work, 81 with it, within the usual variation.
In one full test run `swap_body@finch_900` crashed the engine once (segmentation fault, no message); 24 repeats passed, cause unknown.

## The desert road: complete

The mechanics follow the game "Drive Beyond Horizons"; its files, names and pictures are not used. The city, garage, jobs and look are unchanged.

- [x] A tunnel at the south end of the avenue (sign DESERT HIGHWAY) leads to a road without an end, on foot or by car, and back
- [x] Every game has its own road: dunes, table mountains, power line, a place every 560 m, never more than 3.6 km between two pumps
- [x] 15 kinds of places: house, gas station, garage, motel, diner, radio mast, water tower, camp, graves, dump, wreck, bus stop, billboard, mine field, ramp
- [x] Health, food, water, rest and bladder; they only change on the road. Eat, drink, sleep in beds, buy from machines, find things
- [x] Wrecked cars with parts to take off and use, or to repair and keep (four cars at most). A tow truck brings everything home for money
- [x] Bat, crowbar, pistol; zombies, more awake at night; mines; pumps that explode; a flying saucer at night far from the city that a radio mast keeps away
- [x] Dust storms, wells and taps, canisters to fill with fuel or water, a fifth shop tab "Road trip", four achievements
- [x] Saved with the game: place on the road, needs, taken things, wrecks, cars left behind

How it fits together: `DesertMap` answers everything from the seed, so the save holds a number and what was changed. The desert lies 4 km beside the city,
which is hidden and stopped meanwhile. After 4.6 km everything is moved back, so that positions stay exact; `Horizons.along()` gives the metres from the tunnel.
A new kind of place needs an entry in `DesertMap.KINDS`, a function in `RoadShells` for the look and one in `RoadPlace` for the use.

Left out on purpose: loading things into the trunk or on a roof rack, playing together, parts that fly, slopes on the road itself.
Suites: `road_trip`, `road_life`, `road_save`. Pictures: `docs/desert_road.jpg`, made with `--horizons`; add `--people` or `--drive` for things in the hand or a timed drive.

Measured on 31 December at 1920x1080 on high (RX 6600 XT): standing in the desert 5 to 6 ms per frame; driving at 120 km/h 8.1 ms (median), 1 % of the
frames above 34 ms, longest 83 ms. In the city, before and after in turn, one run each: garage 27.8 and 28.0 ms, street 9.7 and 8.3 ms. Both versions had the slow spells described above.

## Pending

- A real recording of somebody getting into and out of a car: sitting down on a chair stands in for it (docs/ASSET_LIST.md, group 7)
- Recorded motions for crouching, doors and lids, looking into the engine bay, checking the oil, pouring and driving, which are still generated

## Known issues

- Gamepads were tested with simulated events only, and they do not vibrate.
- The `cost` test compares the game with a fixed piece of work timed alongside it, so that a slow spell does not fail it. Its limits
  (250 ms empty, 500 ms full) are for a computer that needs 14.4 ms for that work; there the town takes about 120 and 200 ms. The figure
  comes from a Linux computer: check on the laptop that the printed values are similar, and run it with nothing else running.
- City buildings cannot be entered, and their walls are flat pictures with relief: window frames and shelves have no real depth
  from very close. Subway entrances are closed and only painted downwards. The bridge cannot be driven on.
- The eight villas left on 14th Street share one model; their doors, garages and windows do not open.
- Faces do not move: no blinking, no expressions. Clothes and hair are stiff. In a full street the same person can appear twice.
- Boxes of spare parts and items held in the hands were not remodelled.
- Hands can end a little short of a part when the player works from far away, and may pass through bodywork.
- A big tire held in first person is mostly below the view, so its hands are not seen.
- Small parts win over large panels on the same line of sight. In third person, looking over the closed trunk from the
  side can select the rear tire behind it; standing straight behind the car avoids that.
- The passenger's door mirror only reflects the sky, and working mirrors are updated at a quarter of the frame rate each.
- Traffic does not use the road to the proving ground and never turns into the businesses. The police do not exist:
  the player can run red lights and speed without a penalty, and is not charged for damage to other cars.
- Traffic cars show no dents after a crash, and people keep to their paths apart from jumping aside.
- Traffic cars and people are not saved; the streets are filled anew when the game is loaded.
- Wipers and the lights of traffic cars work by themselves; the player has no wiper switch.
- Windows do not open yet. One job at a time.
- All four cars share the same engine bay layout and engine sound character, and parts fit every model at the same price.
- Upgrades cannot be taken off again and do not show on the car, except for the respray.
- The rear doors of the four-door Marlin do not open, and the tail lamps of the Finch stay on the body when the hatch opens.
- Traffic cars carry the artist's number plates, all the same on cars of one kind. Badges show invented makes, not the names in the game.
- Seen from very close, the cars show flat edges on round shapes, such as steering wheels: they are models for games on weaker computers.
- Mileage falls in value only up to 250,000 km, and buying a car is final: the dealer pays far less than the new price.
- The tab has no limit for given-up jobs and no interest, so a player can live on advances by giving up jobs.
- Nobody can be seen at the fuel stations, and fuel canisters cannot be refilled at the pump.
- Prices and wages come from calculation, not from long play; they may need tuning.
- Nothing limits how much can be carried; even an engine fits in the inventory.
- Parts bolted to the engine leave and return with it when the whole engine is swapped.
- Many parts look like a labelled box while held in the hands.
- Sounds have been checked for signal level only; how they sound needs a human ear.

- Only hood, trunk, doors and bumpers dent; the fenders, roof and frame keep their shape.
- The standalone .exe was built on Linux and has not been started on Windows yet. It is not signed, so Windows SmartScreen may warn about it.
