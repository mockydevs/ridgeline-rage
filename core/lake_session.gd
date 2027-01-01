class_name LakeSession
extends Node3D
## Lake Victoria by boat: on foot on a pier, at the engine of a hired boat with passengers who pay,
## or as a passenger of a water taxi, between Kisumu, Homa Bay and Mbita. One place is loaded at a
## time; the open water between two is left out, with the hours it takes.

signal quit_requested ## unheard when the session runs alone, which then quits by itself
signal menu_requested

enum Mode { WALK, DRIVE, RIDE, BUSY, TALK, DATE, DANCE, ROAD } ## ROAD: on the own bike or in the own car

const PEOPLE_KG: float = 70.0
const PASSERS: Dictionary = {TimeOfDay.DAY: 1.0, TimeOfDay.DUSK: 1.0, TimeOfDay.NIGHT: 0.6} ## share of the people on the pavements
const REACH: float = 4.5 ## m from a boat at which one can get in
const FROM_WALLS: float = 1.2 ## m that people who stand about keep from a house
const DOCK: float = 16.0 ## m from a berth at which one can get out onto the pier
const EDGE: float = 60.0 ## m inside the map's edge at which the open lake begins
const CRUISE_KMH: float = 32.0 ## over the open lake
const FADE: float = 0.6 ## s
const WADES: float = -0.35 ## m; feet lower than this are in the animals' reach
const ARREST: float = 1.8 ## s that the officers stand with the player before they take them away
const KNOWN: float = 420.0 ## s that a seller remembers a thief
const RISKS: Vector2 = Vector2(0.10, 0.25) ## of being robbed, a minute among people: by day and after dark
const GIVES_UP: float = 0.7 ## of the money, to a robber
const FINES: int = 400 ## shillings for each level one is wanted at
const DRAINS: float = 1.5 ## of health a second, from a deep cut that nobody presses on
const SQUARES: float = 4.0 ## s the fists stay up after a blow
const BITES: Dictionary = {&"hippo": 34.0, &"crocodile": 20.0}
const BLOWS: int = 4 ## that make an animal let go, one soon after the other
const WRENCH: float = 0.07 ## of its grip, lost at every pull to the other side
const REGRIPS: float = 0.09 ## of its grip a second
const CARE: int = 200 ## shillings, for being fished out
const DOCTOR: Dictionary = {"public": 100, "private": 400} ## shillings to be made whole at once; made up for the game
const DOOR: float = 3.6 ## m
const MESSAGE_S: float = 5.0
const PROMPTS: float = 0.1 ## s between two looks at what F would do
const LOOK_SPEED: float = 0.0032 ## rad a pixel
const CLUB_AT: StringName = &"kisumu"
const CLUB_STANDS := Vector3(-722.65, 7.74, 517.72)
const CLUB_FACES := Vector3(0.316, 0.0, -0.949)
const CLUB_HIGH: float = 400.0 ## m over the lake, where the club's room is
const SODA: int = 50 ## shillings
const PARKED_AT: StringName = &"kisumu" ## the only one of the places here with a road to the rest of the world
const SINKS: float = -0.55 ## m; a vehicle lower than this is in the lake
const COMES: float = 0.7 ## s for the view to come over from the road
const HELP: String = "W A S D: walk or steer     Shift: run     Mouse: look round     F: get in, get out, talk     Left mouse or E: hit     G: grab without paying\nWith a gun: right mouse: aim     Left mouse: shoot     R: reload     Q: take it out or hide it     X: the other gun\n1 to 5: choose     T: skip the taxi ride     C: man or woman     Esc: pause     F1: show or hide this"

## What the player asks for in one physics step. Tests fill it themselves with `sampling` off.
class Wish extends RefCounted:
	var move := Vector2.ZERO ## x right, y forward
	var run: bool = false
	var act: bool = false
	var skip: bool = false
	var hit: bool = false
	var change: bool = false ## play the other person
	var grab: bool = false ## take something without paying
	var pick: int = 0 ## 1 to 9 on the press
	var aim: bool = false ## the gun, if there is one
	var fire: bool = false ## as long as it is held
	var reload: bool = false
	var draw: bool = false ## takes it out, or hides it
	var other: bool = false ## the other gun
	var look := Vector2.ZERO ## rad

var place: StringName = &"kisumu"
var parked: ParkedRide ## the bike or car the player came with; null when the lake is played alone
var map: CityMap
var mode: Mode = Mode.BUSY
var walker: Walker
var hire: Boat ## the boat to drive
var taxi: Boat
var plays: String = "man" ## or "woman"
var money: int = 200 ## shillings, of this visit to the lake
var wish := Wish.new()
var sampling: bool = true
var waves := LakeWaves.new()
var fares: Array[Person] = [] ## people waiting on the pier or sitting in the hired boat
var fares_to: StringName = &"" ## where they want to go; empty when there are none
var fares_from: StringName = &""
var aboard: bool = false
var choices: Array[StringName] = [] ## places offered now
var hours_text: String = ""
var vitals := Vitals.new()
var life: LakeLife
var folk: Townsfolk
var roads: Traffic ## what drives in a town the player came to by water; the own bike or car brings its own
var accident: AccidentScene ## who gathers round somebody hurt
var medics: Medics ## who comes when somebody is badly hurt; goes with the map
var police: Police ## who comes when somebody has been hit; goes with the map
var passers: Passers ## who only walks by; goes with the map
var town: TownLife ## who sells, buys and walks about; goes with the map
var memory: String = "" ## the file that keeps `known` when the game is closed; empty, none is kept
var known: Dictionary = {} ## number -> Acquaintance: whom the player has met
var talk: Conversation ## the one going on, or null
var trade: Trade ## the same at a stall
var _beside: float = 0.45 # where the camera stands while the player eats, see _free_side()
var _counter := Vector3.ZERO # where the player is served
var _steps_up: float = 0.0 # s left to get there
var _buying: StringName = &"" # paid for, and still on the table
var _paid: bool = false # the money has gone over the table
var _owes_clothes: bool = false # bought, and not yet put on
var outfit: String = "" ## or "_b", the other clothes, bought at a stall
var _customer: Dictionary = {} # place and stall -> how often the player bought there
var date: BoatDate ## somebody comes along in the hired boat, or null
var nightlife: bool = true ## the club is open, and one can ask people out; switched in the pause menu
var club: Club ## when the player is inside, or null
var dance: Dance ## the one going on, or null
var holder: Beast ## has the player in its jaws

var _models: Dictionary = {} # Boat -> BoatModel
var _wakes: Dictionary = {}
var _sounds: Dictionary = {}
var _player: Person ## as seated in a boat
var _boatman: Person
var _guest: Person ## the date, as seated in the boat
var _riders: Array[Person] = []
var _pilot: BoatPilot
var _fishers: FishingBoats
var _arriving: bool = false
var _caught: Caught
var _grip: float = 0.0 ## 1 held fast, 0 free
var _pulled: float = 0.0 ## the side the player last pulled to
var _bleeds: float = 0.0 ## s until the next blood
var _wound: float = 0.0 ## s the player still leaves blood in the water
var _shake: float = 0.0
var _blows := Melee.new() # of the player, on foot in a town
var _fists: Fists
var gun: TownGun ## what was taken from the police
var _told_blood: bool = false
var _squares: float = 0.0 # s the fists stay up
var _wanted: Label
var stolen: Dictionary = {} ## what the player took without paying, and has not used: what, name, health
var _thief_at: Dictionary = {} # place and stall -> until when they know the player there
var _thief_looks: String = ""
var _clock: float = 0.0
var _snatches: float = 0.0
var _bruises: float = 0.0 # health lost to fists, which leave no wound
var _dry: Array[Vector3] = [] ## place and heading where the vehicle last was safe from the lake
var _in_kit: bool = false ## the walker still wears the riding kit
var _came_from: Transform3D ## where the view was on the road
var _comes: float = 1.0 ## how far it has come from there
var _churn: Splash ## the water round a fight
var _rams: int = 0
var _warned: StringName = &""
var _red: ColorRect
var _bar: ColorRect
var _hold: ColorRect ## how firmly an animal has the player
var _hold_bar: ColorRect
var _thump: AudioStreamPlayer
var _bows: Dictionary = {} # Boat -> its two splashes at the bow
var _strokes: Splash ## where the swimmer's arms go in
var _was_wet: bool = false
var _camera: Camera3D
var _soft := CameraAttributesPractical.new()
var _yaw: float = 0.0
var _pitch: float = -0.22
var _looked: float = 10.0 ## s since the view was last turned by hand
var _held: Dictionary = {}
var _message: Label
var _box: ChoiceBox
var _spoken_to: int = -1
var _pair: Array[Together] = []
var _goods: PierGoods # goes with the map
var _outside: Townsfolk ## the people on the pier while the player is in the club
var _rested: Dictionary = {} # Node -> its process mode, of what rests while the player is in Taa Nane
var _club_front: Node3D
var _hour: StringName = TimeOfDay.DAY ## what the player has waited for
var _beach: BeachClub ## the open-air club on the shore, where there is one
var _ring: BeatRing
var _partners: Array[Dancer] = [] ## the player and who dances with them
var _talk_ends: float = 0.0
var _message_left: float = 0.0
var _prompt: Label
var _prompt_left: float = 0.0 # s until the words are looked up again
var _status: Label
var _help: Label
var _help_fade: KeysFade
var _black: ColorRect
var _black_text: Label
var _pause_menu: RideSession.PauseMenu
var weather: RideWeather
var ambience: WorldAmbience
var story := StoryBook.new() ## the roadbook
var chapter := StoryScene.new() ## the story mission of this map
var _air_left: float = 0.0
var _night_button: CheckButton
var _blood_button: CheckButton


func _ready() -> void:
	if sampling and memory == "":
		memory = "user://people_met.json"
	_recall()
	_recall_market()
	waves.rough = 0.06
	_camera = Camera3D.new()
	_camera.far = 14000.0
	_camera.fov = 68.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	_camera.make_current()
	_build_overlay()
	add_child(chapter)
	chapter.setup(self)
	walker = Walker.new()
	add_child(walker)
	walker.setup(plays + outfit)
	hire = _new_boat(0)
	taxi = _new_boat(2)
	_boatman = _seat(taxi, 8, 2)
	_boatman.reaching_back = true
	_boatman.pose(0.0)
	for who: int in 3:
		_riders.append(_seat(taxi, [0, 3, 5][who], 7 + who * 2))
	_strokes = Splash.new(200, 0.026, 2.2)
	walker.dipped.connect(func(at: Vector3) -> void: Splash.burst(self, Vector3(at.x, 0.03, at.z), 0.6, 1.7))
	add_child(_strokes)
	_churn = Splash.new(320, 0.05, 4.6)
	add_child(_churn)
	_player = Person.new()
	_player.setup_as(plays + outfit, true)
	_sit(_player, hire, 8)
	_player.visible = false
	if sampling:
		story.open()
	_load_place(place)
	_stand_on_pier()
	say("%s. Press F at the blue boat to drive it, or at the green one for a water taxi." % Landings.title(place))
	var page: String = story.arrive(place)
	if not page.is_empty():
		say("New page in your roadbook (Esc): “%s”" % page)
	if sampling and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Left out of its own pause: whatever comes next is not to stand still.
	if _pause_menu != null and _pause_menu.visible:
		get_tree().paused = false


# Places and people.

func _new_boat(paint: int) -> Boat:
	var boat := Boat.new()
	boat.water = _water
	add_child(boat)
	var model := BoatModel.new()
	boat.add_child(model)
	model.build(paint)
	_models[boat] = model
	var wake := BoatWake.new()
	wake.boat = boat
	add_child(wake)
	_wakes[boat] = wake
	_bows[boat] = []
	for side: float in [-1.0, 1.0]:
		var bow := Splash.new(220, 0.06, 2.6, Vector3(side, 0.9, 0.2))
		(bow.process_material as ParticleProcessMaterial).emission_sphere_radius = 0.14
		boat.add_child(bow)
		bow.position = Vector3(side * 0.42, 0.2, -3.0)
		_bows[boat].append(bow)
	var sound := BoatSound.new()
	sound.boat = boat
	boat.add_child(sound)
	_sounds[boat] = sound
	return boat


## For good: a boat of the police that nobody needs any more.
func _end_boat(boat: Boat) -> void:
	(_wakes[boat] as Node).queue_free()
	for of_boat: Dictionary in [_models, _wakes, _sounds, _bows]:
		of_boat.erase(boat)
	boat.queue_free()


func _water(at: Vector3) -> float:
	if map == null or map.water_depth(at) <= 0.0:
		return -INF
	return waves.height_at(at.x, at.z, Engine.get_physics_frames() / float(Engine.physics_ticks_per_second))


func _seat(boat: Boat, seat: int, who: int) -> Person:
	var person := Person.new()
	person.setup(who, true, who == 0)
	_sit(person, boat, seat)
	return person


func _sit(person: Person, boat: Boat, seat: int) -> void:
	if person.get_parent() != null:
		person.get_parent().remove_child(person)
	var model: BoatModel = _models[boat]
	model.add_child(person)
	person.sitting = true
	person.seat = BoatModel.BENCH - BoatModel.BOARDS
	person.reaching_back = seat == 8
	person.transform = Transform3D(Basis.IDENTITY, model.seats()[seat])
	person.pose(0.0)


## Another time of day, under the same weather.
func _light(hour: StringName) -> void:
	if weather != null:
		weather.let_go()
	TimeOfDay.apply(map, hour)
	if weather != null:
		weather.take_up()


## The weather and the sounds of the place. They go with the map.
func _add_air() -> void:
	weather = RideWeather.new(map, &"lake", hash([Time.get_date_string_from_system(), place]))
	map.add_child(weather)
	ambience = WorldAmbience.new()
	ambience.name = "Ambience"
	map.add_child(ambience)
	var lines: Array = []
	for road: Dictionary in map.roads():
		lines.append(road["points"])
	ambience.setup(lines, [], MapCatalog.info(place).half_extent)


## Once a second: whether there is a roof over the player and whether the lake can be heard.
func _feel_air(delta: float) -> void:
	_air_left -= delta
	if _air_left > 0.0 or weather == null:
		return
	_air_left = 1.0
	weather.indoors = club != null
	ambience.process_mode = Node.PROCESS_MODE_DISABLED if club != null else Node.PROCESS_MODE_INHERIT
	var near: float = 0.0
	for ring: float in [12.0, 35.0]:
		for turn: int in 6:
			var at: Vector3 = _camera.global_position + Vector3(ring, 0.0, 0.0).rotated(Vector3.UP, turn * TAU / 6.0)
			if map.water_depth(at) > 0.0:
				near = maxf(near, 1.0 if ring < 20.0 else 0.45)
	weather.cycle.lake_near = near if club == null else 0.0


## Puts the world of a landing round the player. The old one goes first: one place at a time.
func _load_place(id: StringName) -> void:
	if parked != null:
		parked.away()
	if roads != null:
		roads.free()
		roads = null
	var hunted: bool = police != null and is_instance_valid(police) and police.hunted
	if police != null and is_instance_valid(police):
		police.pursuit.end()
	if map != null:
		remove_child(map)
		map.free()
	if _fishers != null:
		remove_child(_fishers)
		_fishers.free()
	place = id
	MarketStall.warm()
	map = CityMap.new(id)
	add_child(map)
	map.show_blocks()
	weather = null
	if _hour != TimeOfDay.DAY:
		_light(_hour)
	_add_air()
	var yards: TownYards = map.get_node("Yards")
	yards.plants.set_bikes([walker])
	var way: Vector3 = Landings.ALL[id]["way"]
	var door: Vector3 = club_door().origin
	yards.open_market(way, PackedVector3Array([Vector3(door.x - CLUB_FACES.x * 8.0, door.z - CLUB_FACES.z * 8.0, 15.0)] if id == CLUB_AT else []))
	_load_pier(id, yards)
	chapter.enter(map, id, yards)
	_leave_beach()
	town = TownLife.new()
	map.add_child(town)
	town.setup(map, yards.posts)
	chapter.join(town)
	town.player = walker
	town.hits_back.connect(_hit_back)
	police = Police.new()
	map.add_child(police)
	police.player = walker
	police.town = town
	police.streets = streets
	police.hunted = hunted # their face is known all round the lake
	police.pursuit.new_boat = _new_boat.bind(BoatModel.POLICE)
	police.pursuit.end_boat = _end_boat
	police.pursuit.depth = map.water_depth
	town.offended.connect(police.report)
	town.draws.connect(func() -> void: say("They have a panga! Get away, or keep out of its reach."))
	town.ways = police.ways
	police.public = _in_street
	police.shot.connect(_shot_at)
	police.bang.connect(_gunfire)
	police.recognised.connect(say.bind("Somebody knows your face, and is phoning. Get away from here!"))
	town.killed.connect(police.report_death)
	town.killed.connect(func(_at: Vector3, _seen: int) -> void: say("They do not get up any more."))
	town.told.connect(police.call_in)
	town.paid_back.connect(func(much: int) -> void:
		money += much
		say("You have your %d shillings back." % much))
	town.shouts.connect(say)
	police.hits.connect(_hit_back)
	police.called.connect(say.bind("Somebody is calling the police."))
	police.arrived.connect(func() -> void: say("Armed police! They shoot. Take cover, or get away." if police.hunted else "Police! Stand still, or get out of their sight."))
	police.lost.connect(say.bind("They have lost you."))
	police.caught.connect(_arrested)
	town.gather(Landings.ALL[id]["stand"], true)
	passers = Passers.new()
	map.add_child(passers)
	passers.setup(map, yards)
	passers.around = town.around
	passers.share = PASSERS[_hour]
	passers.player = walker
	passers.hits_back.connect(_hit_back)
	passers.offended.connect(func(at: Vector3, seen: int, down: bool) -> void: police.report(at, seen + town.witness(at, walker.global_position), down))
	passers.killed.connect(func(at: Vector3, seen: int) -> void:
		police.report_death(at, seen + town.witness(at, at))
		say("They do not get up any more."))
	town.offended.connect(func(at: Vector3, _seen: int, _down: bool) -> void: passers.witness(at, walker.global_position))
	passers.gather(Landings.ALL[id]["stand"], true)
	medics = Medics.new()
	map.add_child(medics)
	medics.player = walker
	medics.town = town
	medics.passers = passers
	medics.streets = streets
	medics.from = _whose_ambulance
	medics.unsafe = _is_fighting
	medics.hospital = _whose_hospital
	medics.tells.connect(say)
	medics.called.connect(say.bind("Somebody has called an ambulance."))
	medics.arrived.connect(say.bind("The ambulance is here."))
	accident = AccidentScene.new()
	accident.town = town
	accident.passers = passers
	accident.medics = medics
	accident.player = walker
	accident.streets = streets
	accident.place = map.title() if map.has_method(&"title") else String(place).capitalize()
	accident.unsafe = func() -> bool: return police.gun_out or accident.is_on() and _is_fighting(accident.at)
	accident.tells.connect(say)
	town.offended.connect(func(_at: Vector3, _seen: int, down: bool) -> void: accident.by_vehicle = down and mode != Mode.WALK)
	passers.offended.connect(func(_at: Vector3, _seen: int, down: bool) -> void: accident.by_vehicle = down and mode != Mode.WALK)
	map.add_child(accident)
	_fishers = FishingBoats.new()
	add_child(_fishers)
	_fishers.setup(Landings.ALL[id]["fishers"])
	if life != null:
		remove_child(life)
		life.free()
	holder = null
	_rams = 0
	_warned = &""
	life = LakeLife.new()
	add_child(life)
	life.setup(id, map)
	for beast: Beast in life.beasts:
		beast.bit.connect(_on_bit)
		beast.rammed.connect(_on_rammed)
	if folk != null:
		remove_child(folk)
		folk.free()
	talk = null
	trade = null
	folk = Townsfolk.new()
	EatingPlace.put_on(map, id)
	add_child(folk)
	var company: Array[Townsfolk.Spot] = chapter.clear_spots(_standing_spots())
	var at := PackedVector3Array()
	for spot: Townsfolk.Spot in company:
		at.append(spot.at)
	folk.setup(id, at, Landings.ALL[id]["stand"], known)
	folk.arrange(company, walker)
	folk.around = town.around if town != null else null
	folk.height = map.height_at
	folk.dry = func(at: Vector3) -> bool: return map.water_depth(at) <= 0.0
	folk.ran_down.connect(_ran_down_folk)
	walker.depth_at = map.water_depth
	if _club_front != null:
		_club_front.free()
		_club_front = null
	if _beach != null:
		_beach.free()
		_beach = null
	if id == CLUB_AT:
		_club_front = Club.front(sampling)
		add_child(_club_front)
		_club_front.transform = club_door()
		_beach = BeachClub.new()
		add_child(_beach)
		_beach.transform = BeachClub.at()
		_beach.setup(known, sampling, map.height_at)
		KisumuPlaces.put_on(map, map.get_node_or_null(^"Yards") as TownYards)
	_moor(hire, "hire")
	_moor(taxi, "taxi")
	_show_parked()
	_fill_roads.call_deferred() # the own vehicle may still be on its way here
	if not aboard:
		_gather_fares()


## Leaves the player's bike or car where the pier meets the land. It waits there while they are away over the lake.
func park(vehicle: ParkedRide) -> void:
	parked = vehicle
	add_child(parked)
	parked.left.connect(_off_the_road)
	parked.menu_requested.connect(func() -> void: menu_requested.emit())
	parked.quit_requested.connect(_pause_menu.quit_requested.emit)
	_show_parked()


func _show_parked() -> void:
	if parked == null:
		return
	parked.visible = place == PARKED_AT
	if not parked.visible:
		return
	var stand: Vector3 = Landings.ALL[place]["stand"]
	var way: Vector3 = Landings.ALL[place]["way"]
	var side: Vector3 = way.cross(Vector3.UP)
	for back: float in [8.0, 12.0, 16.0, 21.0, 27.0, 36.0, 46.0]:
		for aside: float in [3.2, -3.2, 5.0, -5.0, 8.0, -8.0, 12.0, -12.0]:
			var at: Vector3 = stand - way * back + side * aside
			at.y = map.height_at(at)
			if map.water_depth(at) > 0.0 or at.y < 0.3 or map.normal_at(at).y < 0.97 or not _open_ground(at) \
					or club_door().origin.distance_to(at) < 5.0:
				continue
			var up: Vector3 = map.normal_at(at)
			var nose: Vector3 = (-way - up * -way.dot(up)).normalized()
			parked.stand(RideMap.new(place, map), Transform3D(Basis(nose.cross(up), up, -nose), at), plays)
			town.own = parked
			passers.own = parked
			if roads != null and parked.traffic() != null:
				roads.free()
				roads = null
			_camera.make_current()
			_meet_traffic(true)
			return


## What drives in the streets here, or null.
func streets() -> Traffic:
	if roads != null:
		return roads
	return parked.traffic() if parked != null and parked.visible else null


## A place the player comes to without a vehicle has its traffic all the same.
func _fill_roads() -> void:
	if roads != null or streets() != null or map == null or map.roads().is_empty():
		return
	roads = Traffic.for_map(RideMap.new(place, map))
	add_child(roads)
	_meet_traffic(mode == Mode.WALK)


## The cars in the streets see somebody on foot, and can knock them down.
func _meet_traffic(on_foot: bool) -> void:
	var traffic: Traffic = streets()
	if traffic == null:
		return
	# Vehicles are as solid as the ground.
	walker.collision_mask = 3
	if on_foot:
		traffic.track(walker)
	else:
		traffic.forget(walker)
	if not traffic.struck_walker.is_connected(_run_into):
		traffic.struck_walker.connect(_run_into)


func _run_into(_who: CharacterBody3D, speed: float, way: Vector3) -> void:
	if speed >= FootMode.HURTS:
		_say_goodbye()
	if mode != Mode.WALK or speed < FootMode.HURTS:
		return
	walker.velocity += way.normalized() * minf(speed, 6.0) + Vector3.UP * 1.5
	vitals.hit((speed - FootMode.HURTS) * FootMode.HARM, null)
	_red.modulate.a = 0.38
	_shake = 1.0
	_thump.play()
	if vitals.is_down():
		_carried_home("You were run over. Look right, left and right again")


# On the road.

## From on foot to the own bike or car: the player walks up to it and gets on.
func _take_the_road() -> void:
	var at: Vector3 = walker.global_position
	var face: Vector3 = -walker.global_basis.z
	_onto_the_road()
	parked.mount(at, face, _camera.global_transform)


## Comes into town by the road.
func ride_in(at: Vector3, heading: Vector3) -> void:
	_onto_the_road()
	parked.arrive(at, heading)
	say("%s. The lake is at the far end of town." % Landings.title(place))


func _onto_the_road() -> void:
	_meet_traffic(false)
	_stop_walking()
	mode = Mode.ROAD
	_dry.clear()
	_message_left = 0.0
	_message.visible = false
	_status.visible = false
	_help.visible = false
	(map.get_node("Yards") as TownYards).plants.set_bikes([parked.body()])


## The player has got off and stands there.
func _off_the_road(at: Vector3, face: Vector3, view: Transform3D) -> void:
	if parked.kit() != null:
		_dress(plays, parked.kit())
		_in_kit = true
	_start_walking()
	walker.place(at, face)
	_yaw = view.basis.get_euler().y
	_pitch = clampf(view.basis.get_euler().x, -1.1, 0.35)
	_came_from = view
	_comes = 0.0
	_camera.make_current()
	_status.visible = true
	_help.visible = true
	_held[&"act"] = true
	_meet_traffic(true)
	(map.get_node("Yards") as TownYards).plants.set_bikes([walker])
	if sampling and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A bike or a car in the lake is put back where it was dry.
func _keep_dry() -> void:
	var vehicle: RigidBody3D = parked.body()
	var at: Vector3 = vehicle.global_position
	if at.y < SINKS and map.water_depth(at) > 0.0 and not _dry.is_empty():
		Splash.burst(self, Vector3(at.x, 0.05, at.z), 2.4)
		parked.arrive(_dry[0], _dry[1])
		say("That was the lake. Your %s is back on dry land." % parked.called())
		return
	var soon: Vector3 = at + vehicle.linear_velocity * Vector3(1.5, 0.0, 1.5)
	if at.y > 0.4 and vehicle.global_basis.y.y > 0.9 and map.water_depth(soon) <= 0.0 and map.normal_at(at).y > 0.95:
		var ahead: Vector3 = -vehicle.global_basis.z * Vector3(1.0, 0.0, 1.0)
		if _dry.is_empty() or _dry[0].distance_to(at) > 6.0:
			_dry = [at, ahead.normalized()]


## Somebody who stood about was knocked over: the player's doing if it was their ride.
func _ran_down_folk(person: Person, by: int) -> void:
	if town != null and parked != null and parked.session != null and parked.riding and parked.body().get_instance_id() == by:
		town.offended.emit(person.global_position, town.witness(person.global_position, person.global_position), true)


## The club's door, looking out to the street that goes down to the pier.
static func club_door() -> Transform3D:
	return Transform3D(Basis.looking_at(CLUB_FACES), CLUB_STANDS)


## Dry places for people, about where the pier meets the land.
func _standing_spots() -> Array[Townsfolk.Spot]:
	var spots: Array[Townsfolk.Spot] = []
	var stand: Vector3 = Landings.ALL[place]["stand"]
	var way: Vector3 = Landings.ALL[place]["way"]
	var side: Vector3 = way.cross(Vector3.UP)
	var random := RandomNumberGenerator.new()
	random.seed = hash(place)
	# Three who talk, one on the telephone, two, one who looks over the water, two more, one who reads messages.
	var company: Array[int] = [3, 1, 2, 1, 2, 1]
	var left: Array[int] = [0, 1, 2, 3, 4, 5] # of company, who has no place yet
	var middles := PackedVector3Array()
	for back: float in [5.0, 9.0, 14.0, 19.0, 25.0, 32.0, 40.0, 50.0, 60.0]:
		for aside: float in [2.4, -2.8, 6.0, -6.5, 12.0, -12.0, 20.0, -20.0]:
			if left.is_empty():
				break
			var middle: Vector3 = stand - way * (back + absf(aside) * 0.2 + random.randf_range(-1.2, 1.2)) + side * (aside + random.randf_range(-0.6, 0.6))
			var clear: bool = Landings.may_stand(place, middle, 0.8)
			for other: Vector3 in middles:
				clear = clear and other.distance_to(middle) > 5.5
			if not clear:
				continue
			var first: float = random.randf() * TAU
			# Whoever is next, or the first of the others who fits in here.
			var found: Array[Townsfolk.Spot] = []
			var number: int = -1
			for one: int in left:
				for turn: int in 6 if company[one] > 1 else 1:
					found = _stand_together(middle, company[one], first + turn * PI / 6.0, one, random)
					if not found.is_empty():
						break
				if not found.is_empty():
					number = one
					break
			if number < 0:
				continue
			left.erase(number)
			if number == 1:
				found[0].does = StandHands.Way.CALLS
			elif number == 3:
				_to_the_edge(found[0], side * signf(aside))
			elif number == 5:
				found[0].does = StandHands.Way.READS
			middles.append(middle)
			spots.append_array(found)
	if is_instance_valid(_goods):
		for n: int in _goods.seats.size():
			var seat: Transform3D = _goods.seats[n]
			if spots.size() < 11 and seat.origin.distance_to(stand) < 45.0 and Landings.may_stand(place, seat.origin, 0.3) \
					and map.water_depth(seat.origin - seat.basis.z * 1.0) <= 0.0:
				var sits := Townsfolk.Spot.new(seat.origin, seat.basis.get_euler().y, -1)
				sits.seat = _goods.seat_heights[n]
				spots.append(sits)
	return spots


## So many round a middle on level, open ground, or nobody.
func _stand_together(middle: Vector3, many: int, first: float, group: int, random: RandomNumberGenerator) -> Array[Townsfolk.Spot]:
	var found: Array[Townsfolk.Spot] = []
	for n: int in many:
		var from: Vector3 = Vector3.BACK.rotated(Vector3.UP, first + TAU * n / many + random.randf_range(-0.25, 0.25))
		var at: Vector3 = middle + (from * 0.74 * random.randf_range(0.95, 1.2) if many > 1 else Vector3.ZERO)
		at.y = map.height_at(at)
		if map.water_depth(at) > 0.0 or at.y < 0.25 or at.y > 7.0:
			return []
		if not found.is_empty() and absf(at.y - found[0].at.y) > 0.22:
			return [] # nobody talks from one step to another
		if not _open_ground(at):
			return []
		found.append(Townsfolk.Spot.new(at, atan2(from.x, from.z), group if many > 1 else -1))
	return found


## As near to the water as is safe, looking out over it.
func _to_the_edge(spot: Townsfolk.Spot, out: Vector3) -> void:
	spot.face = atan2(-out.x, -out.z)
	for n: int in 24:
		var next: Vector3 = spot.at + out * 0.5
		if map.water_depth(next + out * 0.8) > 0.0 or not _open_ground(next) or not Landings.may_stand(place, next, 0.5):
			return
		next.y = map.height_at(next)
		if absf(next.y - spot.at.y) > 0.3:
			return
		spot.at = next


## Cargo stands on the pier, but not where boats lie, people wait or somebody sells.
func _load_pier(id: StringName, yards: TownYards) -> void:
	var landing: Dictionary = Landings.ALL[id]
	var keep := PackedVector3Array([Vector3(landing["stand"].x, landing["stand"].z, 4.0)])
	for called: String in ["hire", "taxi", "waiting"]:
		keep.append(Vector3(landing[called].x, landing[called].z, PierGoods.ROOM))
	for stall: Transform3D in yards.stalls:
		keep.append(Vector3(stall.origin.x, stall.origin.z, 4.5))
	_goods = PierGoods.new()
	_goods.setup(id, map._piers, CityMap.DECK, landing["stand"], landing["way"], keep)
	map.add_child(_goods)


## No house within a step and no stall near.
func _open_ground(at: Vector3) -> bool:
	if is_instance_valid(_goods) and not _goods.is_free(at):
		return false
	for stall: Transform3D in (map.get_node("Yards") as TownYards).stalls:
		if stall.origin.distance_to(at) < 3.0:
			return false
	for building: Dictionary in map.buildings():
		var shape: PackedVector2Array = []
		for corner: Array in building["shape"]:
			shape.append(Vector2(corner[0], corner[1]))
		var here := Vector2(at.x, at.z)
		if Geometry2D.is_point_in_polygon(here, shape):
			return false
		for n: int in shape.size():
			if Geometry2D.get_closest_point_to_segment(here, shape[n], shape[(n + 1) % shape.size()]).distance_to(here) < FROM_WALLS:
				return false
	return true


func _moor(boat: Boat, berth: String) -> void:
	var at: Transform3D = Landings.berth(place, berth)
	at.origin.y = -0.16
	boat.place(at)
	boat.set_load(PEOPLE_KG * _people_in(boat))
	boat.freeze = false
	(_wakes[boat] as BoatWake).clear()
	(_sounds[boat] as BoatSound).running = false


func play_as(who: String) -> void:
	plays = who
	_dress(who + outfit)
	_in_kit = false
	var seated: Node = _player.get_parent()
	_player.free()
	_player = Person.new()
	_player.setup_as(who + outfit, true)
	_sit(_player, hire if seated == _models[hire] else taxi, 8 if seated == _models[hire] else 6)
	_player.visible = false


## The figure is made anew; the panga, the wound and its bandage are the player's and stay.
func _dress(look: String, kit: RiderLook = null) -> void:
	if gun != null:
		gun.hide_it()
	var armed: bool = Panga.of(walker.person) != null
	var cut: Wounded = Wounded.of(walker.person)
	var old: Wound = cut.wound if cut != null else null
	var limb: String = old.limb if old != null else ""
	var local: Vector3 = old._local if old != null else Vector3.ZERO
	var lost: float = old.lost if old != null else 0.0
	var bleeds: float = old.bleeds if old != null else 0.0
	var bound: bool = old != null and old.bound
	var cuts: int = old.cuts if old != null else 0
	walker.setup(look, kit)
	if armed:
		Panga.give(walker.person)
	if limb == "":
		return
	var skeleton: Skeleton3D = walker.person._skeleton
	var at: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(limb)).orthonormalized() * local
	var inward: Vector3 = Vector3(walker.global_position.x, at.y, walker.global_position.z) - at
	var again: Wounded = Wounded.cut(walker.person, at, inward, 30.0)
	again.wound.limb = limb
	again.wound._local = local
	again.wound.cuts = cuts
	again.wound.lost = lost
	again.wound.bleeds = bleeds
	if bound:
		again.bind()
		again._bound = Wounded.KEEPS # the hand has long let go


## Why the player cannot be somebody else just now, or nothing.
func _busy_hands() -> String:
	if town.is_healing() or medics.crew.any(func(medic: Medics.Medic) -> bool: return medic.binds != null):
		return "Not while somebody is tying up your wound."
	if chapter.carrying() or not stolen.is_empty() or Loot.of(walker.person) != null or Snack.of(walker.person) != null or HandsUp.of(walker.person) != null or gun != null and gun.is_out():
		return "Not with your hands full."
	return ""


func _people_in(boat: Boat) -> int:
	var count: int = 0
	for node: Node in (_models[boat] as BoatModel).get_children():
		count += int(node is Person and (node as Person).visible)
	return count


## New people on the pier with somewhere to go.
func _gather_fares() -> void:
	for person: Person in fares:
		if is_instance_valid(person):
			person.free()
	fares.clear()
	var others: Array[StringName] = Landings.ids()
	others.erase(place)
	fares_from = place
	fares_to = others[randi() % others.size()]
	var middle: Vector3 = Landings.ALL[place]["waiting"]
	var way: Vector3 = Landings.ALL[place]["way"]
	for who: int in 3:
		var person := Person.new()
		add_child(person)
		person.setup(10 + randi() % 40, true)
		person.motion.starts(randf() * 90.0)
		person.motion.pastime.allowed = true
		person.motion.pastime.cramped = true
		person.global_position = middle + way * (who - 1) * 0.9
		person.rotation.y = atan2(-way.x, -way.z) + PI * 0.5 + (who - 1) * 0.5
		fares.append(person)


func _stand_on_pier() -> void:
	var at: Vector3 = Landings.ALL[place]["stand"]
	walker.place(at + Vector3.UP * 0.05, Landings.ALL[place]["way"])
	_start_walking()


func _start_walking() -> void:
	mode = Mode.WALK
	walker.visible = true
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	_player.visible = false
	hire.throttle = 0.0
	hire.steer = 0.0
	(_sounds[hire] as BoatSound).running = false
	_yaw = walker.rotation.y


func _stop_walking() -> void:
	_take_off_kit()
	walker.visible = false
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	walker.global_position = Vector3(0.0, -200.0, 0.0)


## Out of the riding kit.
func _take_off_kit() -> void:
	if _in_kit:
		_dress(plays + outfit)
		_in_kit = false


## Whom the player knows, from the last time.
func _recall() -> void:
	if memory == "":
		return
	var kept: Dictionary = SafeFile.read(memory)
	for number: String in kept:
		if kept[number] is Dictionary:
			var who := Acquaintance.new(int(number))
			who.remember(kept[number])
			known[int(number)] = who


## What was bought where, and what the player wears: in a file of its own beside the other.
func _market_file() -> String:
	return memory.get_basename() + "_market.json" if memory != "" else ""


func _recall_market() -> void:
	if memory == "":
		return
	var kept: Dictionary = SafeFile.read(_market_file())
	outfit = "_b" if kept.get("outfit") is String and kept["outfit"] == "_b" else ""
	nightlife = not kept.get("nightlife") is bool or kept["nightlife"]
	Wound.shown = not kept.get("blood") is bool or kept["blood"]
	var bought: Variant = kept.get("bought")
	if bought is Dictionary:
		for stall: String in bought:
			_customer[stall] = maxi(int(SafeFile.number(bought[stall])), 0)


func _keep_market() -> void:
	if memory == "":
		return
	SafeFile.write(_market_file(), {"outfit": outfit, "bought": _customer, "nightlife": nightlife, "blood": Wound.shown})


## Everything the game remembers of the player here. For when it is about to end.
func keep() -> void:
	_keep()
	_keep_market()


func _keep() -> void:
	if memory == "":
		return
	var kept: Dictionary = {}
	for number: int in known:
		var who: Acquaintance = known[number]
		if who.stage != Acquaintance.Stage.STRANGER or absf(who.liking) > 0.5:
			kept[number] = who.to_dict()
	SafeFile.write(memory, kept)


# What the player can do.

## The nearest thing F would do: [name, words]. Empty when there is none.
func offer() -> Array:
	if holder != null:
		return []
	var asked: Array = chapter.offer()
	if not asked.is_empty() or chapter.carrying():
		return asked
	match mode:
		Mode.WALK:
			var at: Vector3 = walker.global_position
			if club != null:
				return _offer_inside(at)
			if _club_front != null and _flat(at, club_door().origin) < 2.6:
				return [&"enter", "F: go into %s" % Club.TITLE] if nightlife else [&"closed", "The club is closed. Esc: switch nightlife on"]
			if _away(at, hire) < REACH and _away(at, hire) <= _away(at, taxi):
				if fares_to != &"" and not aboard and _flat(at, Landings.ALL[place]["hire"]) < 20.0:
					return [&"drive", "F: take the boat. %d people want to go to %s, %d shillings" % [fares.size(), Landings.title(fares_to), _fares_pay()]]
				return [&"drive", "F: take the boat"]
			if _away(at, taxi) < REACH:
				return [&"taxi", "F: ask the boatman where he is going"]
			var house: Dictionary = _named_door(at)
			if not house.is_empty() and house["kind"] == "hospital" and _needs_doctor() and not walker.swimming:
				return [&"doctor", "F: see a doctor, %d shillings" % DOCTOR[house["run"]]]
			if town.asking() != null:
				return [&"pay", "F: hand over your money     Or run, or hit first"]
			var cut: Wounded = Wounded.of(walker.person)
			if cut != null and cut.bleeds() and not walker.swimming and medics.free_near(at) != null:
				return [&"medic", "F: let the medics see to the wound"]
			if cut != null and cut.bleeds() and not walker.swimming and not town.is_healing() and town.healer_near(at) >= 0:
				return [&"heal", "F: ask for help with the wound"]
			if not walker.swimming and police.gun_near(at) != null:
				return [&"gun", "F: take the gun     Armed police will hunt you, and shoot"]
			if not walker.swimming and Panga.of(walker.person) == null and Panga.near(at, get_tree()) != null:
				return [&"panga", "F: pick up the panga"]
			var seller: int = town.seller_near(at) if not walker.swimming else -1
			if seller >= 0:
				return [&"trade", "F: greet the %s     G: grab something and run" % Trade.SELLERS[MarketStall.sells(town.stall_of(seller))].to_lower()]
			if not stolen.is_empty() and Loot.of(walker.person) == null and Snack.of(walker.person) == null and not walker.swimming:
				return [&"stolen", "F: put the clothes on" if stolen["what"] == &"clothes" else "F: eat %s" % stolen["name"]]
			if parked != null and parked.visible and parked.within_reach(at):
				return [&"ride_on", "F: " + ("get on your motorbike" if parked.called() == "motorbike" else "get into your car")]
			var someone: int = folk.near(at) if not walker.swimming else -1
			if someone >= 0:
				return [&"talk", "F: talk to %s" % (folk.name_of(someone) if _acquaintance(someone).stage > Acquaintance.Stage.STRANGER else ("her" if folk.is_woman(someone) else "him"))]
			if walker.swimming and _shore(at, 0.0) != Vector3.INF:
				return [&"climb", "F: climb out"]
			if not house.is_empty():
				return [&"named", house["said"]]
		Mode.DRIVE:
			if hire.linear_velocity.length() > 2.2:
				return []
			if date != null and BoatDate.quiet(_flat(hire.global_position, Landings.ALL[place]["hire"]), hire.linear_velocity.length()):
				return [&"stop", "F: stop here and talk to %s" % date.name]
			if _flat(hire.global_position, Landings.ALL[place]["hire"]) < DOCK:
				return [&"dock", "F: tie up and get out"]
			if _shore(hire.global_position, 1.0) != Vector3.INF:
				return [&"beach", "F: get out here"]
	return []


func _offer_inside(at: Vector3) -> Array:
	var here: Vector3 = club.global_transform.affine_inverse() * at
	if club.at_door(here):
		return [&"leave", "F: go outside"]
	var someone: int = folk.near(at)
	# Among people at the bar one can still order: only who stands right there is meant.
	if someone >= 0 and (club.at_bar(here) or club.at_rest(here)) and _flat(at, folk.people[someone].global_position) > 0.95:
		someone = -1
	if someone >= 0:
		return [&"talk", "F: talk to %s" % (folk.name_of(someone) if _acquaintance(someone).stage > Acquaintance.Stage.STRANGER else ("her" if folk.is_woman(someone) else "him"))]
	if club.at_bar(here):
		return [&"soda", "F: a cold soda, %d shillings" % SODA]
	if club.at_rest(here):
		return [&"later", {TimeOfDay.DAY: "F: sit down and wait for the sunset", TimeOfDay.DUSK: "F: stay until it is night"}.get(TimeOfDay.current, "F: stay until the morning")]
	return []


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Metres from the side of a boat.
static func _away(at: Vector3, boat: Boat) -> float:
	var local: Vector3 = boat.global_transform.affine_inverse() * at
	return Vector2(maxf(absf(local.x) - boat.beam * 0.5, 0.0), maxf(absf(local.z) - boat.length * 0.5, 0.0)).length()


## Dry ground to step onto within a few steps, or INF. more: m to add for whoever stands in a boat.
func _shore(from: Vector3, more: float) -> Vector3:
	for reach: float in ([1.2, 2.4] if more == 0.0 else [2.5, 4.5, 6.5]):
		for turn: int in 12:
			var at: Vector3 = from + Vector3(reach + more, 0.0, 0.0).rotated(Vector3.UP, turn * TAU / 12.0)
			var high: float = map.height_at(at)
			if map.water_depth(at) <= 0.0 and high > 0.15 and high < 1.6:
				return Vector3(at.x, high, at.z)
	return Vector3.INF


func _fares_pay() -> int:
	return Landings.fare(fares_from, fares_to) * fares.size()


func act() -> void:
	var now: Array = offer()
	if now.is_empty():
		return
	match now[0]:
		ChapterRunner.OFFER:
			chapter.act()
		&"drive":
			_board_hire()
		&"taxi":
			_offer_places()
		&"stop":
			_sit_together()
		&"dock":
			if date != null:
				_end_date()
			_moor(hire, "hire")
			_stand_on_pier()
			_let_off()
		&"beach":
			if date != null:
				_end_date()
			var at: Vector3 = _shore(hire.global_position, 1.0)
			walker.place(at + Vector3.UP * 0.1, at - hire.global_position)
			_start_walking()
		&"ride_on":
			_take_the_road()
		&"enter":
			_enter_club()
		&"later":
			_let_time_pass()
		&"leave":
			_leave_club()
		&"soda":
			if money < SODA:
				say("Water is free, she says, and pours you a glass.")
			else:
				money -= SODA
				vitals.health = minf(vitals.health + 10.0, Vitals.FULL)
				say("Cold and sweet. Now the dance floor?")
		&"pay":
			_pay_robber()
		&"heal":
			_ask_for_help(town.healer_near(walker.global_position))
		&"medic":
			medics.treat(medics.free_near(walker.global_position))
			say("Pole sana! Hold still, we will see to it.")
		&"doctor":
			_see_doctor()
		&"panga":
			_pick_up_panga()
		&"gun":
			_take_gun()
		&"stolen":
			_use_stolen()
		&"trade":
			_start_trading(town.seller_near(walker.global_position))
		&"talk":
			_start_talking(folk.near(walker.global_position))
		&"climb":
			var at: Vector3 = _shore(walker.global_position, 0.0)
			walker.place(at + Vector3.UP * 0.1, at - walker.global_position)


func _acquaintance(n: int) -> Acquaintance:
	return known[folk.number(n)]


func _start_talking(n: int) -> void:
	if _attacked():
		say("Not now!")
		return
	mode = Mode.TALK
	walker.wish = Vector3.ZERO
	if club != null and n < club.dancing():
		club.dancers[n].on = false
	folk.turn_to(n, walker.global_position)
	var way: Vector3 = folk.people[n].global_position - walker.global_position
	walker.rotation.y = atan2(-way.x, -way.z)
	# From over the shoulder, so that both are seen.
	_yaw = walker.rotation.y + 0.45
	_pitch = -0.08
	talk = Conversation.new(_acquaintance(n), folk.name_of(n), StringName(plays), club != null, not nightlife)
	_talk_ends = 0.0
	_message.visible = false
	_message_left = 0.0
	_box.open(talk.name, talk.words, talk.answers())
	FaceLife.of(folk.people[n]).say(talk.words)
	FaceLife.of(folk.people[n]).smile = clampf(_acquaintance(n).liking / 60.0, 0.0, 0.9)
	_spoken_to = n


func _stall_key() -> String:
	return "%s %d" % [place, town.stall_of(town.busy)]


func _start_trading(n: int) -> void:
	if _attacked():
		say("Not now!")
		return
	if _thief_at.get("%s %d" % [place, town.stall_of(n)], 0.0) > _clock and _thief_looks == plays + outfit:
		# They know that face.
		say("You again? Thief!")
		town.rob(n)
		return
	mode = Mode.TALK
	walker.wish = Vector3.ZERO
	town.busy = n
	var stands: Transform3D = (map.get_node("Yards") as TownYards).stalls[town.stall_of(n)]
	_counter = stands * MarketStall.COUNTER
	town.customer = _counter
	_steps_up = 4.4
	_buying = &""
	_paid = false
	var way: Vector3 = town.people[n].global_position - _counter
	_yaw = atan2(-way.x, -way.z) + 0.45
	_pitch = -0.12
	trade = Trade.new(MarketStall.sells(town.stall_of(n)), _customer.get(_stall_key(), 0))
	_talk_ends = 0.0
	_message.visible = false
	_message_left = 0.0
	_show_trade()


func _show_trade() -> void:
	_box.aside = true
	_box.open(trade.name, trade.words, trade.answers() if not trade.over else PackedStringArray())
	var face: FaceLife = FaceLife.of(town.people[town.busy])
	face.process_mode = Node.PROCESS_MODE_INHERIT
	face.say(trade.words, trade.line)
	face.smile = 0.7 if trade.greeted or trade.bought > 0 else 0.15


## From which side the camera has room to see the player eat, as a turn against the player's own;
## rather from the right, where the food is. With a wall close by, from behind the shoulder.
func _free_side() -> float:
	var from: Vector3 = walker.global_position + Vector3.UP * 1.55
	for turn: float in [1.05, 0.8, -1.05, -0.8]:
		var to: Vector3 = from + Basis(Vector3.UP, walker.rotation.y + turn).z * 2.1
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.exclude = [walker.get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return turn
	return 0.45


func _change_clothes() -> void:
	_owes_clothes = false
	var facing: float = walker.rotation.y
	play_as(plays)
	walker.rotation.y = facing
	if trade != null and not trade.over:
		trade.words = trade.later
		trade.line = &"haya"
		_show_trade()


## The player goes to the table and turns to whoever sells. True once there.
func _step_up(delta: float) -> bool:
	if _steps_up <= 0.0:
		return true
	_steps_up -= delta
	var left: Vector3 = _counter - walker.global_position
	left.y = 0.0
	var seller: Vector3 = town.people[town.busy].global_position - walker.global_position
	seller.y = 0.0
	if left.length() > 0.12 and _steps_up > 0.8:
		walker.wish = (left.normalized() + _round_others(left)).normalized() * clampf(left.length() * 1.6, 0.3, 0.8)
		return false
	_steps_up = minf(_steps_up, 0.8)
	if absf(angle_difference(walker.rotation.y, atan2(-seller.x, -seller.z))) > 0.06 and _steps_up > 0.0:
		walker.wish = seller.normalized() * 0.08 # just enough to turn on the spot
		return false
	walker.wish = Vector3.ZERO
	_steps_up = 0.0
	return true


## A push to the side past whoever stands between the player and the table.
func _round_others(way: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for n: int in town.people.size():
		var off: Vector3 = town.people[n].global_position - walker.global_position
		off.y = 0.0
		if n == town.busy or not town.people[n].visible or off.length() > 1.4 or off.dot(way) < 0.0:
			continue
		# Past their back, for in front of them is the table.
		var side: Vector3 = way.normalized().cross(Vector3.UP)
		push += side * (1.0 if side.dot(_counter - town.people[town.busy].global_position) >= 0.0 else -1.0) * clampf((1.4 - off.length()) * 3.6, 0.0, 3.0)
	return push


## Nobody looks at the watch while the other one waits for an answer.
func _pay_attention(other: Person) -> void:
	other.motion.pastime.pause(2.0)
	walker.person.motion.pastime.pause(2.0)


func _go_on_trading(delta: float) -> void:
	_pay_attention(town.people[town.busy])
	if _step_up(delta) and _buying != &"" and not trade.over and Snack.of(town.people[town.busy]) == null:
		var meets: Vector3 = Handing.between(walker.person, town.people[town.busy])
		if not _paid:
			_paid = true
			_beside = _free_side()
			Snack.stop(walker.person)
			Handing.give(walker.person, &"note", meets)
			Snack.eat(town.people[town.busy], &"note", meets)
		else:
			Handing.stop(walker.person)
			Handing.give(town.people[town.busy], _buying, meets)
			var taken: Snack = Snack.eat(walker.person, _buying, meets)
			if _buying == &"clothes":
				taken.finished.connect(_change_clothes, CONNECT_DEFERRED)
			else:
				trade.words = trade.later
				trade.line = &"haya"
				_show_trade()
			_buying = &""
	if _paid:
		# Round to the side, where one sees what is eaten.
		_yaw = lerp_angle(_yaw, walker.rotation.y + _beside, 1.0 - exp(-3.0 * delta))
	if trade.over:
		_talk_ends += delta
		if _talk_ends > 1.8 or wish.act or wish.pick > 0:
			trade = null
			town.busy = -1
			_box.close()
			_box.aside = false
			walker.wish = Vector3.ZERO
			mode = Mode.WALK
		return
	# One thing at a time: what is paid for comes over the table first.
	var snack: Snack = Snack.of(walker.person)
	if wish.pick == 0 or _buying != &"" or (snack != null and (snack.time < 0.0 or snack.what in Food.KEPT)):
		return
	trade.pick(wish.pick, money)
	if trade.price > 0:
		money -= trade.price
		vitals.health = minf(vitals.health + trade.health, Vitals.FULL)
		_customer[_stall_key()] = trade.bought
		if trade.food != &"":
			_buying = trade.food
			_paid = false
		if trade.dresses:
			outfit = "" if outfit != "" else "_b" # worn once it is in the hand
			_owes_clothes = true
		_keep_market()
	_show_trade()


func _go_on_talking(delta: float) -> void:
	_pay_attention(folk.people[_spoken_to])
	if talk.over:
		_talk_ends += delta
		if _talk_ends > 2.5 or wish.act or wish.pick > 0:
			var together: bool = talk.going_out
			var dances: bool = talk.dancing
			talk = null
			_box.close()
			mode = Mode.WALK
			if dances:
				_start_dancing(_spoken_to)
				return
			if club != null and _spoken_to < club.dancing():
				club.dancers[_spoken_to].on = true
			if together:
				_go_out(_spoken_to)
		return
	if wish.pick == 0:
		return
	talk.pick(wish.pick)
	_box.open(talk.name, talk.words, talk.answers() if not talk.over else PackedStringArray())
	var face: FaceLife = FaceLife.of(folk.people[_spoken_to])
	face.say(talk.words)
	face.smile = clampf(talk.who.liking / 60.0, 0.0, 0.9)
	if talk.over:
		_keep()


# The club.

func _enter_club() -> void:
	mode = Mode.BUSY
	_message.visible = false
	_message_left = 0.0
	walker.wish = Vector3.ZERO
	_black_text.text = Club.TITLE
	await _fade(1.0)
	_take_off_kit()
	club = Club.new()
	add_child(club)
	club.global_position = (Landings.ALL[place]["stand"] as Vector3) * Vector3(1.0, 0.0, 1.0) + Vector3.UP * CLUB_HIGH
	club.setup(known, sampling)
	_outside = folk
	folk = club.folk
	_show_lake(false)
	walker.place(club.global_transform * (Club.DOOR + Vector3(0.0, 0.05, -0.6)), Vector3(0.35, 0.0, -1.0))
	_yaw = walker.rotation.y
	_pitch = -0.10
	_camera.environment = Club.air()
	mode = Mode.WALK
	say("%s. F on somebody to talk or to ask for a dance, F at the bar for a soda." % Club.TITLE)
	await _fade(0.0)


func _leave_club() -> void:
	mode = Mode.BUSY
	walker.wish = Vector3.ZERO
	_black_text.text = ""
	await _fade(1.0)
	_out_of_club()
	var door: Transform3D = club_door()
	walker.place(door * Vector3(0.0, 0.1, -1.6), -door.basis.z)
	_yaw = walker.rotation.y
	mode = Mode.WALK
	await _fade(0.0)


## From whichever club the player is in, if any.
func _out_of_club() -> void:
	if club == null:
		return
	if club == _beach:
		_leave_beach()
		return
	_keep()
	folk = _outside
	_outside = null
	club.free()
	club = null
	_show_lake(true)
	_camera.environment = null


## Nothing outside is seen or lights the room while the player is in the club, and the town rests:
## it goes on from where it was when they come out.
func _show_lake(on: bool) -> void:
	var pier: Townsfolk = folk if on else _outside
	for thing: Node3D in [map, _fishers, life, pier, hire, taxi, _club_front, _beach]:
		thing.visible = on
	if on:
		for node: Node in _rested:
			if is_instance_valid(node):
				node.process_mode = _rested[node]
		_rested.clear()
		return
	var still: Array[Node] = [_club_front, _beach, pier, town, police, medics, passers, accident, streets()]
	for crew: Pursuit.Crewed in police.pursuit.boats:
		still.append(crew.boat)
	for node: Node in still:
		if node != null:
			_rested[node] = node.process_mode
			node.process_mode = Node.PROCESS_MODE_DISABLED


## The club on the shore has no door: who walks down its steps is in it, and who walks away has left.
func _visit_beach() -> void:
	if _beach == null or (club != null and club != _beach):
		return
	var there: bool = _beach.holds(walker.global_position)
	if there and club == null:
		club = _beach
		_outside = folk
		folk = club.folk
		say("%s. F on somebody to talk or to ask for a dance, F at the bar for a soda, F at a sofa to wait for the evening." % club.title())
		if _in_kit:
			_leave_kit_at_the_gate()
	elif not there and club == _beach:
		_leave_beach()


func _leave_beach() -> void:
	if _beach == null or club != _beach:
		return
	_keep()
	folk = _outside
	_outside = null
	club = null


func _leave_kit_at_the_gate() -> void:
	mode = Mode.BUSY
	walker.wish = Vector3.ZERO
	_black_text.text = club.title()
	await _fade(1.0)
	_take_off_kit()
	mode = Mode.WALK
	await _fade(0.0)


## Day, dusk, night, and the day again.
func _let_time_pass() -> void:
	mode = Mode.BUSY
	walker.wish = Vector3.ZERO
	_message.visible = false
	_message_left = 0.0
	var next: StringName = {TimeOfDay.DAY: TimeOfDay.DUSK, TimeOfDay.DUSK: TimeOfDay.NIGHT}.get(TimeOfDay.current, TimeOfDay.DAY)
	_black_text.text = {TimeOfDay.DUSK: "The sun goes down", TimeOfDay.NIGHT: "Later that night", TimeOfDay.DAY: "The next morning"}[next]
	await _fade(1.0)
	_hour = next
	if next == TimeOfDay.DAY:
		# A new day is a freshly built place.
		var at: Vector3 = walker.global_position
		var faces: Vector3 = -walker.global_basis.z
		TimeOfDay.current = next
		_load_place(place)
		walker.place(at, faces)
	else:
		_light(next)
		if passers != null:
			passers.share = PASSERS[next]
		_beach.light_up()
	mode = Mode.WALK
	await _fade(0.0)


func _start_dancing(n: int) -> void:
	if _attacked():
		if n < club.dancing():
			club.dancers[n].on = true
		return
	mode = Mode.DANCE
	var partner: Person = folk.people[n]
	# On the dance floor, opposite each other.
	var middle: Vector3 = club.middle()
	walker.place(middle + Vector3(-Dancer.APART * 0.5, 0.02, 0.0), Vector3.RIGHT)
	walker.held = true
	partner.global_position = middle + Vector3(Dancer.APART * 0.5, 0.0, 0.0)
	folk.turn_to(n, walker.global_position)
	var mine: Dancer = Dancer.of(walker.person, club.beat, 0)
	var theirs: Dancer = club.dancers[n] if n < club.dancing() else Dancer.of(partner, club.beat, n)
	Dancer.couple(mine, theirs)
	mine.on = true
	theirs.on = true
	_partners = [mine, theirs]
	for other: int in club.dancing():
		# Room for the two.
		if other != n and _flat(folk.people[other].global_position, middle) < 1.3:
			folk.people[other].global_position += (folk.people[other].global_position - middle).normalized() * 1.0
	dance = Dance.new(int(club.off_step().y))
	_ring.visible = true
	_yaw = 0.25
	_pitch = -0.10
	say("F on every closing ring. T: stop dancing.")


func _go_on_dancing() -> void:
	var now: Vector2 = club.off_step()
	var step: int = int(now.y)
	_ring.nearness = clampf(1.0 - absf(now.x) * club.bpm / 60.0, 0.0, 1.0) if now.x <= 0.0 else clampf(1.0 - now.x * 8.0, 0.0, 1.0)
	if wish.act and step >= dance.first:
		if dance.press(now.x, step):
			_ring.good = 1.0
	for one: Dancer in _partners:
		one.energy = 0.55 + 0.7 * clampf(float(dance.hits - dance.misses) / maxf(step - dance.first + 1.0, 4.0), 0.0, 1.0)
	if dance.over(step) or wish.skip:
		_stop_dancing()


func _stop_dancing() -> void:
	var n: int = _spoken_to
	var well: float = dance.score()
	_acquaintance(n).danced(well)
	_keep()
	_end_dance()
	mode = Mode.WALK
	say("%s: %s" % [folk.name_of(n), "Where did you learn that? Again, later!" if well > 0.7 else ("That was fun. Thank you!" if well > 0.3 else "My poor feet! But thank you for asking.")])


func _end_dance() -> void:
	_partners[0].let_go()
	_partners[0].on = false
	_partners[0].queue_free()
	if _spoken_to < club.dancing():
		_partners[1].energy = 0.9
	else:
		_partners[1].on = false
		_partners[1].queue_free()
	_partners.clear()
	dance = null
	_ring.visible = false
	walker.held = false


## Into the boat with somebody, from wherever on the landing the two were talking.
func _go_out(n: int) -> void:
	if n < 0 or aboard:
		say("There are passengers in your boat. Take them where they want to go first.")
		return
	date = BoatDate.new(_acquaintance(n), folk.name_of(n), n)
	folk.people[n].visible = false
	_moor(hire, "hire")
	_guest = Person.new()
	_guest.setup_as(folk.look_of(n), true)
	_sit(_guest, hire, 7)
	_board_hire()
	say("Take %s out on the lake, away from the pier, and stop." % date.name)


## The engine off, side by side on a bench, and evening comes.
func _sit_together() -> void:
	mode = Mode.BUSY
	_message.visible = false
	_message_left = 0.0
	_black_text.text = "The sun goes down"
	await _fade(1.0)
	if _hour == TimeOfDay.DAY:
		_light(TimeOfDay.DUSK)
	# The bow to the evening sun.
	var sun: Vector3 = (map.find_child("Sun", true, false) as Node3D).global_basis.z
	var face_it: float = atan2(-sun.x, -sun.z)
	hire.linear_velocity = Vector3.ZERO
	hire.place(Transform3D(Basis(Vector3.UP, face_it), hire.global_position))
	(_wakes[hire] as BoatWake).clear()
	var seats: Array[Vector3] = (_models[hire] as BoatModel).seats()
	for who: int in 2:
		var person: Person = [_player, _guest][who]
		var at: Vector3 = seats[6 + who]
		person.reaching_back = false
		person.transform = Transform3D(Basis(Vector3.UP, 0.30 * (who * 2 - 1)), Vector3((who * 2 - 1) * 0.255, at.y, at.z))
	_pair = Together.pair(_player, _guest)
	# The boat lies still: the jackets come off.
	_wear_jacket(_player, false)
	_wear_jacket(_guest, false)
	_light_faces(true)
	_talk_ends = 0.0
	_yaw = face_it + PI - 0.35
	_pitch = -0.06
	mode = Mode.DATE
	date.begin()
	_box.open(date.name, date.words, date.answers())
	_pair[1].life.say(date.words)
	await _fade(0.0)


func _wear_jacket(person: Person, on: bool) -> void:
	for part: Node in person.find_children("Jacket", "MeshInstance3D", true, false):
		(part as MeshInstance3D).visible = on


## Two soft lamps for faces in the dusk, as a film would have: a warm one in front, a weaker one from behind.
func _light_faces(on: bool) -> void:
	for lamp: Node in hire.find_children("FaceLight*", "SpotLight3D", false, false):
		lamp.free()
	if not on:
		return
	var middle: Vector3 = (_player.position + _guest.position) * 0.5 + Vector3.UP * 0.95
	for n: int in 2:
		var lamp := SpotLight3D.new()
		lamp.name = "FaceLight%d" % n
		lamp.light_color = [Color(1.0, 0.80, 0.63), Color(1.0, 0.78, 0.66)][n]
		lamp.light_energy = [2.6, 0.8][n]
		lamp.light_size = 0.4
		lamp.light_specular = [0.6, 0.15][n]
		lamp.spot_range = 5.0
		lamp.spot_angle = 26.0
		lamp.spot_angle_attenuation = 0.6
		lamp.shadow_enabled = n == 0
		lamp.shadow_blur = 2.5
		lamp.shadow_bias = 0.09
		lamp.shadow_normal_bias = 2.5
		lamp.position = middle + [Vector3(-1.1, 0.95, -2.0), Vector3(-1.7, 0.7, 1.1)][n]
		hire.add_child(lamp)
		lamp.look_at(hire.global_transform * middle)


func _go_on_dating(delta: float) -> void:
	hire.throttle = 0.0
	hire.steer = 0.0
	if date.over:
		_talk_ends += delta
		if _talk_ends > {BoatDate.Ending.HOME: 2.0, BoatDate.Ending.HANDS: 8.0, BoatDate.Ending.KISS: 8.0}[date.ending]:
			_come_home()
		elif _talk_ends > 1.6 and date.ending != BoatDate.Ending.HOME:
			# Nobody else is needed now: the words go, and the view with them.
			_box.close()
			_help.visible = false
			if date.ending == BoatDate.Ending.HANDS:
				# Only the sun, for this one.
				var lamp := hire.get_node_or_null("FaceLight0") as SpotLight3D
				if lamp != null:
					lamp.light_energy = move_toward(lamp.light_energy, 0.3, delta)
		return
	if wish.pick == 0:
		return
	date.pick(wish.pick)
	_talk_ends = 0.0
	_box.open(date.name, date.words, date.answers() if not date.over else PackedStringArray())
	_pair[1].life.say(date.words)
	if date.ending in [BoatDate.Ending.KISS, BoatDate.Ending.HANDS]:
		for one: Together in _pair:
			one.mood = Together.Mood.KISS if date.ending == BoatDate.Ending.KISS else Together.Mood.HANDS


## The rest of the evening is theirs: black, and the pier again.
func _come_home() -> void:
	mode = Mode.BUSY
	_box.close()
	var called: String = date.name
	_black_text.text = {BoatDate.Ending.HOME: "Back at the pier", BoatDate.Ending.HANDS: "You watch the sun go down together",
			BoatDate.Ending.KISS: "A kiss, and the lake is very quiet"}[date.ending]
	await _fade(1.0)
	_help.visible = true
	_end_date()
	# Another day.
	_hour = TimeOfDay.DAY
	TimeOfDay.current = TimeOfDay.DAY
	_load_place(place)
	_stand_on_pier()
	mode = Mode.BUSY # nobody walks about in the black
	walker.wish = Vector3.ZERO
	await _wait(1.2)
	await _fade(0.0)
	mode = Mode.WALK
	say("%s: thank you for today." % called)


func _end_date() -> void:
	for one: Together in _pair:
		one.on = false
		one.queue_free()
	_pair.clear()
	_light_faces(false)
	_wear_jacket(_player, true)
	_sit(_player, hire, 8)
	_keep()
	folk.people[date.number].visible = true
	_guest.free()
	_guest = null
	date = null
	hire.set_load(PEOPLE_KG * _people_in(hire))


func _board_hire() -> void:
	if date == null and not aboard and fares_to != &"" and _flat(hire.global_position, Landings.ALL[place]["hire"]) < 20.0:
		aboard = true
		for i: int in fares.size():
			_sit(fares[i], hire, [2, 5, 7][i])
		say("They want to go to %s. Head out onto the open lake." % Landings.title(fares_to))
	_stop_walking()
	_player.visible = true
	hire.set_load(PEOPLE_KG * _people_in(hire))
	(_sounds[hire] as BoatSound).running = true
	mode = Mode.DRIVE
	_yaw = hire.global_rotation.y
	_looked = 10.0


## Passengers who have come where they wanted to go pay and leave.
func _let_off() -> void:
	if not aboard or fares_to != place:
		return
	var paid: int = _fares_pay()
	money += paid
	aboard = false
	hire.set_load(0.0)
	_gather_fares()
	say("Your passengers paid %d shillings. Others are waiting for %s." % [paid, Landings.title(fares_to)])


func _offer_places() -> void:
	choices = Landings.ids()
	choices.erase(place)


## Takes one of the places offered; anything else sends the offer away.
func choose(which: int) -> void:
	if which < 1 or which > choices.size():
		if which > choices.size():
			choices.clear()
			if mode == Mode.DRIVE:
				_turn_back()
		return
	var to: StringName = choices[which - 1]
	choices.clear()
	if mode == Mode.DRIVE:
		_travel(to, false)
		return
	var price: int = Landings.fare(place, to)
	if money < price:
		say("That costs %d shillings and you have %d. Passengers of your own would pay you." % [price, money])
		return
	money -= price
	_stop_walking()
	_sit(_player, taxi, 6)
	_player.visible = true
	taxi.set_load(PEOPLE_KG * _people_in(taxi))
	(_sounds[taxi] as BoatSound).running = true
	mode = Mode.RIDE
	_yaw = taxi.global_rotation.y
	_looked = 10.0
	_arriving = false
	fares_goal = to
	_pilot = BoatPilot.new(Landings.route(place), false)
	say("Off to %s. Look round with the mouse; T skips the ride." % Landings.title(to))


var fares_goal: StringName = &"" ## where the taxi is going


## The open water, left out: black, the hours, and the next place.
func _travel(to: StringName, by_taxi: bool) -> void:
	mode = Mode.BUSY
	var hours: float = Landings.distance(place, to) / CRUISE_KMH
	var half_hours: int = maxi(roundi(hours * 2.0), 1)
	hours_text = "%s\n%s later" % [Landings.title(to), "half an hour" if half_hours == 1 else ("an hour" if half_hours == 2 else (
			"%d hours" % (half_hours / 2) if half_hours % 2 == 0 else "%d and a half hours" % (half_hours / 2)))]
	_black_text.text = hours_text
	await _fade(1.0)
	var boat: Boat = taxi if by_taxi else hire
	boat.freeze = true
	await _wait(0.02)
	_load_place(to)
	var at: Transform3D = Landings.arrival(to)
	at.origin.y = -0.16
	boat.place(at)
	boat.linear_velocity = -at.basis.z * 4.0
	(_sounds[boat] as BoatSound).running = true
	(_wakes[boat] as BoatWake).clear()
	_yaw = boat.global_rotation.y
	_looked = 10.0
	if by_taxi:
		var home: PackedVector3Array = Landings.route(to)
		home.reverse()
		home.remove_at(0)
		home.append(Landings.berth(to, "taxi").origin)
		_pilot = BoatPilot.new(home, true)
		_arriving = true
		mode = Mode.RIDE
	else:
		mode = Mode.DRIVE
		say("%s. The pier is ahead." % Landings.title(to))
	await _wait(0.05)
	await _fade(0.0)


## A wait that is the session's own: it rests while the session does, and is gone with it.
func _wait(seconds: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_interval(seconds)
	await tween.finished


func _fade(to: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_black, "modulate:a", to, FADE)
	await tween.finished


func _turn_back() -> void:
	var at: Vector3 = hire.global_position
	var home: Vector3 = Vector3(at.x, 0.0, at.z).limit_length(1.0)
	at = Vector3(clampf(at.x, -1024.0 + EDGE + 25.0, 1024.0 - EDGE - 25.0), -0.16, clampf(at.z, -1024.0 + EDGE + 25.0, 1024.0 - EDGE - 25.0))
	hire.place(Transform3D(Basis.looking_at(-home), at))
	(_wakes[hire] as BoatWake).clear()


func _physics_process(delta: float) -> void:
	if mode == Mode.ROAD:
		life.watch(null, null)
		if parked.riding:
			_keep_dry()
		return
	if sampling:
		_sample()
	if wish.act or wish.pick > 0:
		_prompt_left = 0.0 # the words are anew at once
	if not choices.is_empty() and wish.pick > 0:
		choose(wish.pick)
	elif wish.act:
		act()
	life.watch(walker if in_the_water() and not vitals.is_down() else null, hire if mode == Mode.DRIVE else null)
	if _go_on_shooting(delta):
		wish.hit = false
	if wish.hit and not chapter.sits():
		strike()
	if wish.grab:
		snatch()
	if wish.change and mode == Mode.WALK and holder == null:
		if _busy_hands() == "":
			play_as("woman" if plays == "man" else "man")
		else:
			say(_busy_hands())
	if walker.swimming or not mode in [Mode.WALK, Mode.TALK]:
		Snack.stop(walker.person)
	if mode in [Mode.TALK, Mode.DANCE] and _attacked():
		_say_goodbye()
	match mode:
		Mode.TALK:
			if chapter.talking():
				chapter.go_on_talking(delta)
			elif trade != null:
				_go_on_trading(delta)
			else:
				_go_on_talking(delta)
		Mode.DATE:
			_go_on_dating(delta)
		Mode.DANCE:
			_go_on_dancing()
		Mode.WALK:
			var way: Vector3 = Basis(Vector3.UP, _yaw) * Vector3(wish.move.x, 0.0, -wish.move.y)
			_snatches -= delta
			walker.wish = way if _snatches <= 0.0 else Vector3.ZERO
			walker.running = wish.run
			if gun != null and gun.is_out() and wish.aim:
				walker.wish = Vector3.ZERO
			_go_on_boxing(delta)
			_be_threatened()
			_visit_beach()
			if club == null or club == _beach:
				_mind_the_water(delta)
			else:
				vitals.step(delta)
			if not choices.is_empty() and _away(walker.global_position, taxi) > REACH * 1.5:
				choices.clear()
		Mode.DRIVE:
			_drive()
		Mode.RIDE:
			_pilot.steer(taxi)
			if wish.skip and not _arriving:
				_pilot.next = _pilot.points.size()
			if _pilot.done() or (wish.skip and _arriving):
				if _arriving:
					_step_ashore()
				else:
					_travel(fares_goal, true)
	wish.act = false
	wish.skip = false
	wish.hit = false
	wish.change = false
	wish.grab = false
	wish.pick = 0
	wish.reload = false
	wish.draw = false
	wish.other = false


func _drive() -> void:
	if choices.is_empty():
		hire.throttle = wish.move.y
		hire.steer = wish.move.x
	else:
		hire.throttle = 0.0
	var at: Vector3 = hire.global_position
	if maxf(absf(at.x), absf(at.z)) > map.extent().x * 0.5 - EDGE:
		if date != null:
			say("Not so far. %s wants to be home tonight." % date.name)
			_turn_back()
			return
		if choices.is_empty():
			_offer_places()
		if maxf(absf(at.x), absf(at.z)) > map.extent().x * 0.5 - EDGE * 0.4:
			choices.clear()
			_turn_back()
	elif not choices.is_empty():
		choices.clear()
	if hire.global_basis.y.y < 0.1:
		say("The boat turned over. You are back at the pier.")
		_spoil_date()
		_moor(hire, "hire")
	_warn_of_ground(at)


func _step_ashore() -> void:
	_moor(taxi, "taxi")
	_sit(_player, hire, 8)
	taxi.set_load(PEOPLE_KG * _people_in(taxi))
	_stand_on_pier()
	say("%s. You have %d shillings." % [Landings.title(place), money])


func in_the_water() -> bool:
	return holder != null and mode == Mode.WALK or mode == Mode.WALK and walker.global_position.y < WADES and map.water_depth(walker.global_position) > 0.0


func _mind_the_water(delta: float) -> void:
	var at: Vector3 = walker.global_position
	if at.y < map.height_at(at) - 8.0 and at.y < -8.0:
		_stand_on_pier()
	if holder != null and (holder.state != Beast.State.HOLD or not in_the_water()):
		_let_go()
	if holder != null:
		_struggle(delta)
	elif _wound > 0.0:
		_wound -= delta
		_bleeds -= delta
		if _bleeds <= 0.0 and in_the_water():
			_bleeds = 0.8
			Blood.spill(self, walker.global_position, 0.45)
	vitals.step(delta)
	if in_the_water() and life.hunting() != &"" and _message_left <= 0.0:
		say("%s! Get to a boat, the pier or the shore. Shift: faster. Left mouse: hit it when it bites." % ("Hippo" if life.hunting() == &"hippo" else "Crocodile"))
	_warn_of_ground(at)


## Said once on coming near the animals' water.
func _warn_of_ground(at: Vector3) -> void:
	var kind: StringName = LakeLife.ground_at(place, at, 25.0)
	if kind != &"" and kind != _warned and (mode == Mode.DRIVE or in_the_water()):
		say("Hippos live here. They charge boats that come too near." if kind == &"hippo" else "Crocodiles live here. Stay out of the water.")
	_warned = kind


func _on_bit(beast: Beast) -> void:
	if not in_the_water() or vitals.is_down():
		return
	if holder != beast:
		_grip = 1.0
		_pulled = 0.0
		_bleeds = 0.0
		# From here on its jaws move the player.
		walker.set_physics_process(false)
		walker.velocity = Vector3.ZERO
		if _caught == null or _caught.person != walker.person:
			_caught = Caught.new()
			_caught.setup(walker.person)
		_caught.seize(beast)
	holder = beast
	walker.held = true
	_wound = 14.0
	_shake = 1.0
	town.hears(walker.global_position, 0.9)
	vitals.hit(BITES[beast.kind], beast)
	_red.modulate.a = 0.38
	_thump.play()
	Splash.burst(self, Vector3(walker.global_position.x, 0.05, walker.global_position.z), 1.6)
	Blood.spill(self, beast.grip().origin, 1.0 if beast.kind == &"crocodile" else 1.3)
	if vitals.is_down():
		_fished_out()
	else:
		say("It has you! Hit it: left mouse or E. Pull free: A, D, A, D!")


## Thrown about in its jaws, until the grip gives.
func _struggle(delta: float) -> void:
	var teeth: Transform3D = holder.grip()
	var flat: Vector3 = -teeth.basis.z
	flat.y = 0.0
	flat = flat.normalized()
	# Held by the middle: leaning over the head as long as it can, stretched out ahead of it and spun
	# with it in a roll.
	var upright := Basis(flat.cross(Vector3.UP), 0.62) * Basis.looking_at(-flat)
	var thrown: Basis = Basis.looking_at(flat)
	thrown = Basis(teeth.basis.orthonormalized() * thrown.inverse())
	upright = Basis(Quaternion.IDENTITY.slerp(thrown.get_rotation_quaternion(), 0.75)) * upright
	var spun := teeth.basis * Basis(Vector3.RIGHT, -PI * 0.5 + 0.08) * Basis(Vector3.UP, PI)
	var lies: Quaternion = upright.get_rotation_quaternion().slerp(spun.get_rotation_quaternion(), smoothstep(0.0, 0.6, holder.rolling))
	# The body has weight: it comes after the head, and firmly only where the teeth are.
	var body := Basis(walker.global_basis.get_rotation_quaternion().slerp(lies, 1.0 - exp(-(30.0 if holder.rolling > 0.3 else 13.0) * delta)))
	var there: Vector3 = teeth.origin - body.y * 0.95
	walker.global_transform = Transform3D(body, there if holder._fight > 0.15 else walker.global_position.lerp(there, 1.0 - exp(-25.0 * delta)))
	_churn.global_position = Vector3(teeth.origin.x, 0.05, teeth.origin.z)
	_churn.flow = holder.violence
	_bleeds -= delta
	if _bleeds <= 0.0:
		_bleeds = 0.42
		Blood.throw_up(self, teeth.origin, 0.6)
		if randf() < 0.45:
			Blood.spill(self, teeth.origin, 0.8)
	_shake = maxf(_shake, holder.violence * 0.6)
	var side: float = signf(wish.move.x) if absf(wish.move.x) > 0.5 else 0.0
	if side != 0.0 and side != _pulled:
		_pulled = side
		_loosen(WRENCH)
	_grip = minf(_grip + REGRIPS * delta, 1.0) if holder != null else 0.0


func _loosen(by: float) -> void:
	_grip -= by
	if _grip > 0.0:
		return
	holder.repel()
	_let_go()
	Splash.burst(self, Vector3(walker.global_position.x, 0.05, walker.global_position.z), 1.8)
	say("It let go. Get out of the water!")


func _let_go() -> void:
	holder = null
	walker.held = false
	_churn.flow = 0.0
	if _caught != null and is_instance_valid(_caught):
		_caught.let_go()
	if walker.is_physics_processing():
		return
	walker.set_physics_process(true)
	walker.global_transform = Transform3D(Basis(Vector3.UP, _yaw), Vector3(walker.global_position.x, maxf(Walker.FLOAT, map.height_at(walker.global_position) + 0.05), walker.global_position.z))
	walker.reset_physics_interpolation()


## A blow at whatever holds the player.
func strike() -> void:
	if holder == null:
		_punch()
		return
	_caught.punch()
	_thump.play()
	_shake = 1.0
	_loosen(1.0 / BLOWS + 0.02)


## A blow with the fist, at whoever stands nearest in front.
func _punch() -> void:
	if mode != Mode.WALK or walker.swimming or walker.held or club != null or date != null or town == null:
		return
	if not is_instance_valid(_fists) or _fists.person != walker.person:
		var armed: bool = Panga.of(walker.person) != null
		_blows.weapon = &"panga" if armed else &"fists"
		_fists = PangaHands.arm(walker.person, _blows) if armed else Fists.give(walker.person, _blows)
		_blows.folk = _reaches
	if Loot.of(walker.person) != null:
		Loot.of(walker.person).tuck()
	_squares = SQUARES
	if _fists is PangaHands and not (_fists as PangaHands).is_ready():
		_fists.guard = true
		return # it has to be out first
	var who: Person = _before(2.1, 1.2)
	if who == null and vitals.health < Vitals.FULL:
		# Whoever is being hit turns to the one who does it.
		who = _before(1.5, PI)
	if not _blows.strike() or who == null:
		return
	town.sees_blow(who)
	passers.sees_blow(who)
	police.sees_blow(who)
	# One turns to whom one means, and steps in with the blow.
	var way: Vector3 = who.global_position - walker.global_position
	way.y = 0.0
	walker.rotation.y = atan2(-way.x, -way.z)
	walker.velocity += way.normalized() * clampf((way.length() - (1.35 if _fists is PangaHands else 1.0)) * 5.0, 0.0, 3.0)


## Takes something off the table without paying: a quick hand, and then one had better run.
func snatch() -> void:
	if mode != Mode.WALK or walker.swimming or walker.held or club != null or date != null or town == null or Loot.of(walker.person) != null:
		return
	var n: int = town.seller_near(walker.global_position)
	if n < 0:
		return
	var stall: int = town.stall_of(n)
	var stands: Transform3D = (map.get_node("Yards") as TownYards).stalls[stall]
	var here: Vector3 = stands.affine_inverse() * walker.global_position
	if here.z > -0.4 or here.z < -1.75 or absf(here.x) > 1.5:
		say("Go up to the table first.")
		return
	var goods: Array = Trade.GOODS[MarketStall.sells(stall)][Trade.SNATCHED[MarketStall.sells(stall)]]
	stolen = {"what": goods[3], "name": goods[0], "health": goods[2]}
	_thief_at["%s %d" % [place, stall]] = _clock + KNOWN
	_thief_looks = plays + outfit
	Snack.stop(walker.person)
	var lies: Vector3 = stands * Vector3(clampf(here.x + 0.12, -0.85, 0.85), MarketStall.TOP + 0.08, -0.28)
	Loot.grab(walker.person, goods[3], lies)
	var way: Vector3 = lies - walker.global_position
	way.y = 0.0
	walker.rotation.y = atan2(-way.x, -way.z)
	walker.velocity += way.normalized() * clampf((way.length() - 0.55) * 4.0, 0.0, 3.0)
	_snatches = Loot.HAS
	police.report(walker.global_position, town.rob(n), false)


func _use_stolen() -> void:
	var what: Dictionary = stolen
	stolen = {}
	if what["what"] == &"clothes":
		outfit = "" if outfit != "" else "_b"
		_change_clothes()
		if police.disguise():
			say("You look like somebody else now. They walk past you.")
		return
	vitals.health = minf(vitals.health + float(what["health"]), Vitals.FULL)
	Snack.eat(walker.person, what["what"])


## What was taken goes back.
func _give_back() -> void:
	stolen = {}
	Loot.stop(walker.person)
	town.settle()


func _go_on_boxing(delta: float) -> void:
	if not is_instance_valid(_fists):
		return
	_squares -= delta
	_fists.guard = _squares > 0.0
	if _squares < -0.4 and _fists is PangaHands:
		_fists.let_go() # back into the belt
		_fists = null
		return
	var who: Person = _before(1.4, 1.0)
	_fists.target = Vector3.INF
	if who != null:
		var away: Vector3 = who.global_position - walker.global_position
		_fists.target = who.global_transform * who.joint("Head") - Vector3(away.x, 0.0, away.z).normalized() * 0.09
	_blows.step(delta, walker)


func _reaches(from: Vector3, ahead: Vector3, reach: float, damage: float) -> bool:
	var cheek: float = 1.0 if _blows.hand == 0 else -1.0
	var body: bool = _fists.is_low()
	var edge: Vector3 = (_fists as PangaHands).panga.cuts() if _fists is PangaHands else Vector3.INF
	police.armed = edge != Vector3.INF
	if police.take_blow(from, ahead, reach + 0.12, damage, cheek, body, edge) or town.take_blow(from, ahead, reach + 0.12, damage, cheek, body, edge) \
			or passers.take_blow(from, ahead, reach + 0.12, damage, cheek, body, edge):
		_fists.meets()
		_thump.play()
		_shake = 0.35
	return true


## In Taa Nane, over the lake: the town outside rests, and nothing of it reaches the player.
func _inside() -> bool:
	return club != null and club != _beach


## Whether somebody is at the player with fists, a blade or a gun.
func _attacked() -> bool:
	if town == null or _inside():
		return false
	if town.mugger != null and town.mugger.does in [Mugger.Does.DEMANDS, Mugger.Does.FIGHTS]:
		return true
	if town._keepers.any(func(one: Keeper) -> bool: return one != null and one.is_after() and _flat(one.one.person.global_position, walker.global_position) < 6.0):
		return true
	if town._brawls.any(func(one: Brawler) -> bool: return one != null and not one.over) or not passers._brawls.is_empty():
		return true
	if police.officers.any(func(officer: Police.Officer) -> bool: return officer.brawl != null):
		return true
	return police.hunted and police.alarm.level > 0 and (police.pursuit.sees or police.officers.any(func(officer: Police.Officer) -> bool: return officer.out and officer.sees))


## A talk, a trade or a dance ends at once: back to walking, where one can be hit and hit back.
func _say_goodbye() -> void:
	if mode in [Mode.TALK, Mode.DANCE]:
		_break_off()
		mode = Mode.WALK


## Somebody in the town hits the player.
func _hit_back(damage: float, from: Vector3) -> void:
	_say_goodbye()
	if mode != Mode.WALK or vitals.is_down():
		return
	var way: Vector3 = walker.global_position - from
	way.y = 0.0
	way = way.normalized()
	vitals.hit(damage)
	_bruises += damage
	walker.velocity += way * 1.4
	var here: Vector3 = walker.global_basis.orthonormalized().inverse() * way
	walker.person.motion.life.shoved(Vector2(-here.z, -here.x) * 2.4)
	walker.person.motion.fight.struck(here, signf(randf() - 0.5), clampf(damage / 12.0, 0.5, 1.6), from.y - walker.global_position.y < 1.3)
	_blows.stop()
	_squares = SQUARES
	_red.modulate.a = 0.30
	_shake = 0.8
	_thump.play()
	if vitals.is_down():
		# Only a robber who is at it: one who merely follows has not touched the player.
		if town.mugger != null and town.mugger.does in [Mugger.Does.DEMANDS, Mugger.Does.TAKES, Mugger.Does.FIGHTS]:
			_carried_home("You were robbed and left lying there", "They took %d shillings.", money)
		elif town.is_hunted() and not stolen.is_empty():
			_give_back()
			_carried_home("The seller was stronger. The police only had to pick you up", "You paid a fine of %d shillings.", FINES)
		else:
			_carried_home("You were beaten. Somebody brought you home")


## Whoever stands before the player to be hit: an officer first, or null.
func _before(reach: float, wide: float) -> Person:
	var from: Vector3 = walker.global_position + Vector3.UP * Melee.HEIGHT
	var ahead: Vector3 = -walker.global_basis.z
	var officer: Person = police.before(from, ahead, reach, wide)
	if officer != null:
		return officer
	var n: int = town.before(from, ahead, reach, wide)
	return town.people[n] if n >= 0 else passers.before(from, ahead, reach, wide)


func _arrested() -> void:
	if mode == Mode.WALK or mode == Mode.DRIVE:
		mode = Mode.BUSY
		var fine: int = FINES * maxi(police.alarm.level, 1)
		say("You are under arrest." if stolen.is_empty() else "You are under arrest. What you took goes back.")
		_give_back()
		hire.throttle = 0.0
		hire.steer = 0.0
		await _wait(ARREST)
		_carried_home("The police took you to the station", "You paid a fine of %d shillings.", fine)


## The first charge shakes the boat, every second one throws the driver out.
func _on_rammed(beast: Beast) -> void:
	if mode != Mode.DRIVE:
		return
	_rams += 1
	_thump.play()
	_red.modulate.a = 0.25
	Splash.burst(self, Vector3(beast.global_position.x, 0.05, beast.global_position.z), 2.0)
	var push: Vector3 = hire.global_position - beast.global_position
	push.y = 0.0
	push = push.normalized()
	hire.apply_impulse((push * 2.0 + Vector3.UP * 0.9) * hire.mass, push * -0.6)
	if _rams % 2 == 1:
		say("A hippo hit the boat! Get away from it, the next one throws you out.")
		return
	var side: Vector3 = hire.global_position + push * 4.0
	var deep: float = map.water_depth(side)
	if deep < 0.8:
		return
	_spoil_date()
	_start_walking()
	walker.place(Vector3(side.x, maxf(Walker.FLOAT, 0.05 - deep), side.z), push)
	say("You are overboard! Swim back to the boat and press F.")


## Nobody likes to end a date in the water.
func _spoil_date() -> void:
	if date != null:
		date.who.went_out(false)
		_end_date()


func _fished_out() -> void:
	_carried_home("Fishermen pulled you out just in time")


## The hospital, office, bank or shop at whose door this is, or nothing.
func _named_door(at: Vector3) -> Dictionary:
	var services := map.get_node_or_null(^"Services") as TownServices
	return services.at_door(map.to_local(at), DOOR) if services != null else {}


## The nearest hospital sends its ambulance; where none is known, the county.
func _whose_ambulance(at: Vector3) -> StringName:
	var services := map.get_node_or_null(^"Services") as TownServices
	var house: Dictionary = services.nearest("hospital", map.to_local(at)) if services != null else {}
	return &"private_ambulance" if house.get("run", "public") == "private" else &"ambulance"


func _whose_hospital(at: Vector3) -> String:
	var services := map.get_node_or_null(^"Services") as TownServices
	return services.nearest("hospital", map.to_local(at)).get("title", "the hospital") if services != null else "the hospital"


## Somebody still fights near there, or the player has a blade in the hand.
func _is_fighting(at: Vector3) -> bool:
	var panga: Panga = Panga.of(walker.person)
	if panga != null and panga.drawn and walker.global_position.distance_to(at) < 25.0:
		return true
	return not passers._brawls.is_empty() or town._brawls.any(func(one: Brawler) -> bool: return one != null)


func _needs_doctor() -> bool:
	return vitals.health < Vitals.FULL - 1.0 or Wounded.of(walker.person) != null


## A doctor makes the player whole. These are real hospitals: nobody is ever sent away, with money or without.
func _see_doctor() -> void:
	var house: Dictionary = _named_door(walker.global_position)
	if house.is_empty() or house["kind"] != "hospital" or not _needs_doctor():
		return
	var cost: int = DOCTOR[house["run"]]
	mode = Mode.BUSY
	var paid: int = mini(cost, money)
	money -= paid
	_black_text.text = "%s\nA doctor looks after you" % house["title"]
	await _fade(1.0)
	vitals.restore()
	Wounded.clear(walker.person)
	_wound = 0.0
	walker.pace = 1.0
	_red.modulate.a = 0.0
	await _fade(0.0)
	mode = Mode.WALK
	say("You are well again. That was %d shillings." % paid)


func _carried_home(words: String, bill: String = "The clinic cost %d shillings.", cost: int = CARE) -> void:
	var from: Vector3 = police.at() if police != null else walker.global_position
	var rode: bool = mode == Mode.ROAD
	mode = Mode.BUSY
	_end_everything()
	var paid: int = mini(cost, money)
	money -= paid
	# Whoever is hurt wakes up at the nearest public hospital, where the town has one.
	var services := map.get_node_or_null(^"Services") as TownServices
	var ward: Dictionary = services.nearest("hospital", map.to_local(from), "public") if services != null and bill.begins_with("The clinic") else {}
	if not ward.is_empty():
		words += ".\n%s" % ward["title"]
		bill = "The hospital cost %d shillings."
	_black_text.text = words
	await _fade(1.0)
	_out_of_club()
	_spoil_date()
	if rode:
		# Their bike or car was brought back to where it always stands.
		_show_parked()
	(map.get_node("Yards") as TownYards).plants.set_bikes([walker])
	_status.visible = true
	_help.visible = true
	_moor(hire, "hire")
	vitals.restore()
	Wounded.clear(walker.person)
	walker.pace = 1.0
	_stand_on_pier()
	if not ward.is_empty():
		walker.place(map.to_global(ward["door"]) + Vector3.UP * 0.05, ward["out"])
	mode = Mode.BUSY # free once the picture is back
	_red.modulate.a = 0.0
	await _fade(0.0)
	mode = Mode.WALK
	say(bill % paid)


## Whatever the player was saying, buying or dancing is over at once.
func _break_off() -> void:
	chapter.break_off()
	if talk != null:
		if club != null and _spoken_to < club.dancing():
			club.dancers[_spoken_to].on = true
		_keep()
		talk = null
	if trade != null:
		trade = null
		Handing.stop(walker.person)
		if town.busy >= 0:
			Handing.stop(town.people[town.busy])
		town.busy = -1
		_buying = &""
		_steps_up = 0.0
		if _owes_clothes:
			_change_clothes()
	if dance != null:
		_end_dance()
	_box.close()
	_box.aside = false
	walker.wish = Vector3.ZERO


## The one end of everything, for every way the player is taken home: nothing that was going on
## goes on, and their hands are empty.
func _end_everything() -> void:
	_break_off()
	chapter.runner.let_fall(walker.global_position)
	choices.clear()
	_let_go()
	_wound = 0.0
	_snatches = 0.0
	_squares = 0.0
	_blows.stop()
	life.watch(null, null)
	hire.throttle = 0.0
	hire.steer = 0.0
	Snack.stop(walker.person)
	Loot.stop(walker.person)
	Handing.stop(walker.person)
	stolen = {}
	if HandsUp.of(walker.person) != null:
		HandsUp.of(walker.person).let_go()
	Panga.forget(walker.person)
	if gun != null:
		gun.lose()
	if is_instance_valid(_fists):
		_fists.let_go()
		_fists = null
	if town != null:
		town.settle()
		for n: int in town._brawls.size():
			if town._brawls[n] != null:
				town._brawls[n].stop()
				town._brawls[n] = null
		for one: Binding in town._binds:
			if one != null:
				one.give_up()
				one.over = true
	if passers != null:
		for look: int in passers._brawls.keys():
			passers._end_brawl(look)
	if police != null:
		police.stand_down()
	if medics != null:
		medics.stand_down()


## The player has been cut: weaker by the minute, until somebody ties it up.
func _bleed(delta: float) -> void:
	var cut: Wounded = Wounded.of(walker.person)
	if cut == null:
		_told_blood = false
		walker.pace = 1.0
		vitals.open = false
		return
	walker.pace = cut.pace()
	vitals.open = cut.bleeds()
	cut.hand_free = _squares <= 0.0 and Loot.of(walker.person) == null and Snack.of(walker.person) == null and trade == null
	FaceLife.of(walker.person).pain = 0.85 if cut.bleeds() else 0.0
	if not cut.bleeds():
		return
	if not _told_blood and _squares <= 0.0:
		_told_blood = true
		say("You are bleeding. Ask somebody to tie it up, or get weaker.")
	var before: float = vitals.health
	vitals.health = minf(vitals.health - DRAINS * cut.wound.bleeds * (0.3 if cut.wound.pressed else 1.0) * delta, Vitals.FULL * (1.0 - cut.wound.lost))
	_bruises += before - vitals.health # the cut shows itself; no bites all over
	if mode in [Mode.WALK, Mode.TALK, Mode.DANCE] and vitals.health <= 0.0:
		_carried_home("You lost too much blood. Somebody carried you to the clinic")


## The hands go up while somebody holds a fist or a panga over the player, unless they run or fight.
func _be_threatened() -> void:
	var who: Person = town.asking() if town != null and not _inside() else null
	var scared: bool = who != null and walker.wish.length() < 0.1 and _squares <= 0.0 and walker.gait_now() < 0.6 and Loot.of(walker.person) == null and Snack.of(walker.person) == null
	if scared:
		HandsUp.raise(walker.person)
		walker.person.motion.pastime.pause(2.0)
		var way: Vector3 = who.global_position - walker.global_position
		walker.rotation.y = lerp_angle(walker.rotation.y, atan2(-way.x, -way.z), 0.07)
	elif HandsUp.of(walker.person) != null:
		HandsUp.of(walker.person).let_go()


## The robber gets most of what the player has on them.
func _pay_robber() -> void:
	var who: Person = town.asking()
	var much: int = mini(money, maxi(int(money * GIVES_UP), 50))
	if who == null or not town.mugger.pay(much):
		return
	money -= much
	var way: Vector3 = who.global_position - walker.global_position
	walker.rotation.y = atan2(-way.x, -way.z)
	_snatches = 1.2 # stands while handing it over
	var meets: Vector3 = Handing.between(walker.person, who)
	Snack.stop(walker.person)
	Handing.give(walker.person, &"note", meets)
	Snack.eat(who, &"note", meets)
	say("You gave them %d shillings." % much)


## How likely it is that somebody comes for the player's money.
func _danger() -> float:
	if mode != Mode.WALK or club != null or date != null or walker.swimming or money < 100 or police.alarm.level > 0 or not stolen.is_empty() or Wounded.of(walker.person) != null:
		return 0.0
	return RISKS.x if _hour == TimeOfDay.DAY else RISKS.y


## Somebody near ties it up.
func _ask_for_help(n: int) -> void:
	var cut: Wounded = Wounded.of(walker.person)
	town.heal(n, cut)
	say("Pole sana! Hold still, I will tie a cloth round it.")
	var way: Vector3 = town.people[n].global_position - walker.global_position
	walker.rotation.y = atan2(-way.x, -way.z)


## Everybody of the town who can be seen now, but for the police.
func _in_street() -> Array[Person]:
	var all: Array[Person] = []
	for n: int in town.people.size():
		if town._at[n] >= 0 and town.people[n].visible and town.reactions[n].mood != Reaction.Mood.DOWN:
			all.append(town.people[n])
	for look: int in passers._reactions.size():
		if passers._used[look] >= 0 and passers._reactions[look].mood != Reaction.Mood.DOWN:
			all.append(passers._reactions[look].person)
	return all


func _gunfire(at: Vector3) -> void:
	town.gunfire(at)
	passers.gunfire(at)
	if folk != null and club == null:
		folk.gunfire(at)


func _take_gun() -> void:
	var officer: Police.Officer = police.gun_near(walker.global_position)
	if officer == null:
		return
	if is_instance_valid(_fists):
		_fists.let_go()
		_fists = null
	if gun == null:
		gun = TownGun.new(walker, _camera)
		add_child(gun)
		gun.people = func() -> Array[Person]: return _in_street() + police.in_street()
		gun.meets = _bullet_meets
		gun.bangs = func(at: Vector3) -> void:
			_gunfire(at)
			police.hears_shot(walker.global_position)
	var which: StringName = police.take_gun(officer)
	gun.take(which, 24 if which == &"service_pistol" else 60)
	say("You have a police gun. A special unit is coming, and they will shoot. Run, swim, ride, or find a boat.")


## The gun in the hand, once a physics step. Whether there is one.
func _go_on_shooting(delta: float) -> bool:
	police.gun_out = gun != null and gun.is_out() and mode == Mode.WALK
	if gun == null or not gun.has_one():
		return false
	var may: bool = mode == Mode.WALK and not walker.swimming and holder == null and club == null and date == null and _snatches <= 0.0
	if gun.is_out() and not may:
		gun.hide_it()
	elif may and wish.draw:
		if gun.is_out():
			gun.hide_it()
		else:
			if is_instance_valid(_fists):
				_fists.let_go()
				_fists = null
			gun.draw()
	if not gun.is_out():
		return false
	if wish.reload:
		gun.controller.reload()
	if wish.other:
		gun.change()
	gun.step(delta, wish.aim, wish.fire, wish.hit, _yaw, _pitch)
	return true


func _bullet_meets(who: Person, from: Vector3, way: Vector3, damage: float) -> void:
	Blood.throw_up(self, who.global_position + Vector3.UP * 1.2, 0.3)
	if police.take_shot(who, from, damage):
		return
	var flat := Vector3(way.x, 0.0, way.z).normalized()
	var near: Vector3 = who.global_position - flat * 0.4
	near.y = from.y
	if not town.take_blow(near, flat, 0.6, damage, 0.0, true):
		passers.take_blow(near, flat, 0.6, damage, 0.0, true)
	for one: Reaction in town.reactions + passers._reactions:
		if one != null and one.person == who and one.mood == Reaction.Mood.DOWN and not one.dead:
			one._break_leg(true) # they stay down until the ambulance takes them


## A bullet of the special unit.
func _shot_at(damage: float, from: Vector3) -> void:
	_say_goodbye()
	if not mode in [Mode.WALK, Mode.DRIVE, Mode.ROAD] or vitals.is_down():
		return
	if mode == Mode.ROAD and parked.called() == "car":
		damage *= 0.45 # most of it stays in the doors
	vitals.hit(damage)
	_bruises += damage * 0.5
	_red.modulate.a = 0.34
	_shake = 0.6
	if mode != Mode.WALK:
		if vitals.is_down():
			_carried_home("You were shot. They took the gun, and brought you to a doctor", "The clinic cost %d shillings.", CARE)
		return
	var way: Vector3 = walker.global_position - from
	way.y = 0.0
	var here: Vector3 = walker.global_basis.orthonormalized().inverse() * way.normalized()
	walker.person.motion.life.shoved(Vector2(-here.z, -here.x) * 1.2)
	if vitals.is_down():
		_carried_home("You were shot. They took the gun, and brought you to a doctor", "The clinic cost %d shillings.", CARE)


func _pick_up_panga() -> void:
	var fallen: Node3D = Panga.near(walker.global_position, get_tree())
	if fallen == null:
		return
	fallen.remove_from_group(&"pangas")
	fallen.queue_free()
	Panga.give(walker.person)
	if is_instance_valid(_fists):
		_fists.let_go()
		_fists = null
	say("You have a panga now. People will be afraid of you, and the police will not be gentle.")


# Seeing and asking.

func _process(delta: float) -> void:
	_looked += delta
	_feel_air(delta)
	if town != null:
		town.risk = _danger()
	_yaw -= wish.look.x
	_pitch = clampf(_pitch - wish.look.y, -1.1, 0.35)
	if wish.look.length() > 0.0005:
		_looked = 0.0
	wish.look = Vector2.ZERO
	_clock += delta
	police.active = mode == Mode.WALK and not walker.swimming
	police.ride = hire if mode == Mode.DRIVE else (parked.body() if mode == Mode.ROAD and parked.riding else null)
	_wanted.visible = police.alarm.level > 0
	_wanted.text = "Wanted  " + "★".repeat(police.alarm.level) + "☆".repeat(Alarm.MOST - police.alarm.level)
	if mode != Mode.ROAD:
		_place_camera(delta)
	if map.visible:
		_open_hulls()
	_throw_water()
	if _message_left > 0.0:
		_message_left -= delta
		_message.visible = _message_left > 0.0
	_red.modulate.a = move_toward(_red.modulate.a, 0.0, delta * 1.6)
	_bar.size.x = 220.0 * vitals.health / Vitals.FULL
	_hold.visible = holder != null
	_hold_bar.size.x = 220.0 * maxf(_grip, 0.0)
	_bleed(delta)
	_bruises = minf(_bruises, Vitals.FULL - vitals.health)
	walker.person.set_hurt(clampf(1.0 - (vitals.health + _bruises) / Vitals.FULL, 0.0, 1.0) if Wound.shown else 0.0)
	_bar.color = Color(0.75, 0.15, 0.1).lerp(Color(0.25, 0.65, 0.25), vitals.health / Vitals.FULL)
	(_bar.get_parent() as Control).visible = vitals.health < Vitals.FULL or life.hunting() != &""
	_prompt_left -= delta
	if _prompt_left <= 0.0:
		_prompt_left = PROMPTS
		_show_prompt()
	var boat: Boat = hire if mode == Mode.DRIVE else (taxi if mode == Mode.RIDE else null)
	_status.text = "%d shillings" % money
	if boat != null:
		_status.text += "\n%d km/h" % roundi(boat.linear_velocity.length() * 3.6)
	if aboard:
		_status.text += "\n%d passengers for %s" % [fares.size(), Landings.title(fares_to)]


## What F would do now, in words. Only for the eye: act() looks for itself.
func _show_prompt() -> void:
	var words: Array = offer()
	if not choices.is_empty():
		var lines: PackedStringArray = ["Where to?"]
		for i: int in choices.size():
			lines.append("%d: %s%s" % [i + 1, Landings.title(choices[i]), "" if mode == Mode.DRIVE else ", %d shillings" % Landings.fare(place, choices[i])])
		lines.append("%d: stay here" % (choices.size() + 1))
		_prompt.text = "\n".join(lines)
	else:
		_prompt.text = words[1] if not words.is_empty() else ""


func _place_camera(delta: float) -> void:
	if chapter.frames(_camera, delta):
		return
	var on: Vector3
	var back: float = 3.4
	var lens: float = 68.0
	_camera.attributes = null
	if mode in [Mode.WALK, Mode.TALK] or not (hire.visible and _player.visible):
		on = walker.get_global_transform_interpolated().origin + Vector3.UP * 1.55
		if mode == Mode.TALK:
			back = 1.9
		elif mode == Mode.DANCE:
			on = (_partners[0].person.global_position + _partners[1].person.global_position) * 0.5 + Vector3.UP * 1.15
			back = 3.1
			lens = 50.0
	else:
		var boat: Boat = taxi if _player.get_parent() == _models[taxi] else hire
		var frame: Transform3D = boat.get_global_transform_interpolated()
		on = Vector3(frame.origin.x, 1.5, frame.origin.z)
		back = 8.5
		if mode == Mode.DATE:
			# Close on the two, and not on the boat.
			on = frame * ((_player.position + _guest.position) * 0.5) + Vector3.UP * 0.75
			back = 2.6
			lens = 44.0
			if date != null and date.over and date.ending != BoatDate.Ending.HOME and _talk_ends > 0.0:
				# The kiss from close by; the sunset over their shoulders, in front of the engine.
				var kiss: bool = date.ending == BoatDate.Ending.KISS
				_yaw = lerp_angle(_yaw, frame.basis.get_euler().y + (PI + 0.52 - 0.05 * _talk_ends if kiss else 0.10), 1.0 - exp(-1.6 * delta))
				_pitch = lerpf(_pitch, -0.02 if kiss else -0.07, 1.0 - exp(-1.6 * delta))
				back = lerpf(2.6, 1.55 if kiss else 1.15, smoothstep(0.0, 3.0, _talk_ends))
				lens = lerpf(44.0, 33.0 if kiss else 62.0, smoothstep(0.0, 3.0, _talk_ends))
				if kiss:
					# What is far behind them goes soft.
					_soft.dof_blur_far_distance = back + 0.7
					_soft.dof_blur_far_transition = 3.0
					_soft.dof_blur_far_enabled = true
					_soft.dof_blur_amount = 0.07
					_camera.attributes = _soft
				on += Vector3.UP * (0.21 if kiss else 0.34)
		if _looked > 2.5 and mode != Mode.DATE:
			_yaw = lerp_angle(_yaw, frame.basis.get_euler().y, 1.0 - exp(-2.0 * delta))
	if holder != null:
		# Low over the water and from the side, so that both are seen.
		on = Vector3(on.x, 0.45, on.z).lerp(holder.grip().origin * Vector3(1.0, 0.0, 1.0) + Vector3.UP * 0.45, 0.8)
		back = 2.5
		if _looked > 1.0:
			_yaw = lerp_angle(_yaw, holder.global_rotation.y + 1.15, 1.0 - exp(-3.0 * delta))
			_pitch = lerpf(_pitch, -0.22, 1.0 - exp(-3.0 * delta))
	_shake = maxf(_shake - delta * 2.2, 0.0)
	var way := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	if _shake > 0.0:
		var beat: float = Time.get_ticks_msec() * 0.001
		way *= Basis.from_euler(Vector3(sin(beat * 47.0), sin(beat * 39.0 + 1.0), sin(beat * 31.0 + 2.0)) * 0.022 * _shake)
	if gun != null and gun.is_out() and mode == Mode.WALK:
		# Over the right shoulder, closer while aiming.
		var near: float = smoothstep(0.0, 1.0, gun.aiming())
		on += way * Vector3(lerpf(0.3, TownGun.AIMS.x, near), TownGun.AIMS.y, 0.0)
		back = lerpf(2.7, TownGun.AIMS.z, near)
		lens = lerpf(lens, TownGun.LENS, near)
		var kick: WeaponEffects.CameraKick = gun.controller.effects.kick
		way *= Basis(Vector3.RIGHT, deg_to_rad(kick.pitch_deg)) * Basis(Vector3.UP, deg_to_rad(kick.yaw_deg))
	var eye: Vector3 = on + way * Vector3(0.0, 0.0, back)
	var query := PhysicsRayQueryParameters3D.create(on, eye, 1, [hire.get_rid(), taxi.get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		eye = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.2
	if walker.swimming and mode == Mode.WALK:
		eye.y = maxf(eye.y, 0.9)
	eye.y = maxf(eye.y, 0.35)
	_camera.fov = lens
	var to := Transform3D(way, eye)
	if _comes < 1.0:
		_comes = minf(_comes + delta / COMES, 1.0)
		to = _came_from.interpolate_with(to, smoothstep(0.0, 1.0, _comes))
	_camera.global_transform = to


## Tells the lake where the boats are, so that it does not show inside them.
func _open_hulls() -> void:
	var lake := map.get_node_or_null("Lake") as MeshInstance3D if map != null else null
	if lake == null:
		return
	var list: PackedVector4Array = []
	for boat: Node3D in [hire, taxi] + _fishers.boats:
		var frame: Transform3D = boat.get_global_transform_interpolated()
		var bow := Vector2(-frame.basis.z.x, -frame.basis.z.z).normalized()
		list.append(Vector4(frame.origin.x, frame.origin.z, bow.x, bow.y))
	var count: int = list.size()
	list.resize(12)
	var water := lake.material_override as ShaderMaterial
	water.set_shader_parameter(&"boats", list)
	water.set_shader_parameter(&"boat_count", count)


## Splashes: at the bows, round a swimmer, where somebody falls in.
func _throw_water() -> void:
	for boat: Boat in _bows:
		for bow: Splash in _bows[boat]:
			bow.flow = smoothstep(1.5, 5.0, boat.linear_velocity.length()) * float(boat.afloat > 0.2)
	var at: Vector3 = walker.get_global_transform_interpolated().origin
	var wet: bool = mode == Mode.WALK and walker.swimming
	if wet and not _was_wet:
		Splash.burst(self, Vector3(at.x, 0.05, at.z))
	_was_wet = wet
	var pace: float = Vector2(walker.velocity.x, walker.velocity.z).length()
	_strokes.flow = smoothstep(0.9, 2.2, pace) if wet else 0.0
	_strokes.global_position = Vector3(at.x, 0.02, at.z) + walker.global_basis.z * 0.95 # where the feet kick


func _pressed(name_: StringName, down: bool) -> bool:
	var fresh: bool = down and not _held.get(name_, false)
	_held[name_] = down
	return fresh


func _sample() -> void:
	var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() < 0.18:
		stick = Vector2.ZERO
	var asked: Vector2 = (keys + stick).limit_length(1.0)
	# A boat answers slowly to a key: a tap is a small move.
	wish.move = asked if mode == Mode.WALK else wish.move.move_toward(asked, 0.035)
	wish.run = Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK)
	wish.act = _pressed(&"act", Input.is_physical_key_pressed(KEY_F) or Input.is_joy_button_pressed(0, JOY_BUTTON_Y))
	wish.skip = _pressed(&"skip", Input.is_physical_key_pressed(KEY_T) or Input.is_joy_button_pressed(0, JOY_BUTTON_X))
	wish.change = _pressed(&"change", Input.is_physical_key_pressed(KEY_C) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP))
	wish.grab = _pressed(&"grab", Input.is_physical_key_pressed(KEY_G) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER))
	wish.hit = _pressed(&"hit", Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_E) or Input.is_joy_button_pressed(0, JOY_BUTTON_B))
	wish.aim = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4
	var trigger: bool = Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	wish.fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or trigger
	wish.hit = _pressed(&"trigger", trigger) or wish.hit
	wish.reload = _pressed(&"reload", Input.is_physical_key_pressed(KEY_R) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_DOWN))
	wish.draw = _pressed(&"draw", Input.is_physical_key_pressed(KEY_Q) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT))
	wish.other = _pressed(&"other", Input.is_physical_key_pressed(KEY_X) or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT))
	wish.pick = 0
	for n: int in range(1, 6):
		if _pressed(StringName("pick%d" % n), Input.is_physical_key_pressed((KEY_0 + n) as Key)):
			wish.pick = n
	var turn := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if turn.length() > 0.18:
		wish.look += turn * 0.025


func _unhandled_input(event: InputEvent) -> void:
	# On the road the ride has its own keys and its own pause.
	if mode == Mode.ROAD:
		return
	var mouse := event as InputEventMouseMotion
	if mouse != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		wish.look += mouse.relative * LOOK_SPEED
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1:
		_help_fade.toggle()
	if (key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE) \
			or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START):
		set_paused(true)
		get_viewport().set_input_as_handled()


func set_paused(value: bool) -> void:
	if mode == Mode.ROAD:
		parked.session.call(&"set_paused", value)
		return
	get_tree().paused = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value or not sampling else Input.MOUSE_MODE_CAPTURED
	if value:
		_pause_menu.garage_button.visible = false
		_pause_menu.job_button.visible = false
		_night_button.set_pressed_no_signal(nightlife)
		_blood_button.set_pressed_no_signal(Wound.shown)
		# Not while one is in there or out with somebody.
		_night_button.disabled = club != null or date != null or mode != Mode.WALK
		_pause_menu.menu_button.visible = not menu_requested.get_connections().is_empty()
		_pause_menu.open()
	else:
		_pause_menu.visible = false


func say(text: String) -> void:
	_message.text = text
	_message.visible = true
	_message_left = MESSAGE_S


func _build_overlay() -> void:
	var overlay := CanvasLayer.new()
	overlay.layer = 11
	add_child(overlay)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(root)
	_message = _label(root, 26, Control.PRESET_CENTER_TOP, Vector2(0.0, 28.0))
	_prompt = _label(root, 28, Control.PRESET_CENTER_BOTTOM, Vector2(0.0, -110.0))
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.87, 0.35))
	_status = _label(root, 26, Control.PRESET_BOTTOM_RIGHT, Vector2(-24.0, -20.0))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box = ChoiceBox.new()
	root.add_child(_box)
	_ring = BeatRing.new()
	root.add_child(_ring)
	_help = _label(root, 18, Control.PRESET_BOTTOM_LEFT, Vector2(20.0, -16.0))
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_help.text = HELP
	_help_fade = KeysFade.on(_help)
	_red = ColorRect.new()
	_red.color = Color(0.6, 0.0, 0.0)
	_red.modulate.a = 0.0
	_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_red)
	var frame := ColorRect.new()
	frame.color = Color(0.0, 0.0, 0.0, 0.55)
	frame.position = Vector2(20.0, 20.0)
	frame.size = Vector2(228.0, 22.0)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(frame)
	_wanted = _label(root, 26, Control.PRESET_TOP_RIGHT, Vector2(-290.0, 24.0))
	_wanted.modulate = Color(1.0, 0.62, 0.30)
	_wanted.grow_vertical = Control.GROW_DIRECTION_END
	_wanted.visible = false
	_bar = ColorRect.new()
	_bar.position = Vector2(4.0, 4.0)
	_bar.size = Vector2(220.0, 14.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_bar)
	_hold = frame.duplicate() as ColorRect
	_hold.position.y = 48.0
	_hold.visible = false
	overlay.add_child(_hold)
	_hold_bar = _hold.get_child(0) as ColorRect
	_hold_bar.color = Color(0.85, 0.55, 0.12)
	_label(_hold, 16, Control.PRESET_CENTER, Vector2.ZERO).text = "Its grip"
	_thump = AudioStreamPlayer.new()
	_thump.stream = load(BikeAudio.DIR + "thump.wav")
	add_child(_thump)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.modulate.a = 0.0
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_black)
	_black_text = _label(_black, 40, Control.PRESET_CENTER, Vector2.ZERO)
	_pause_menu = RideSession.PauseMenu.new()
	add_child(_pause_menu)
	_pause_menu.resume_requested.connect(set_paused.bind(false))
	_pause_menu.roadbook_requested.connect(func() -> void: _pause_menu.read(story))
	_night_button = CheckButton.new()
	_night_button.text = "Nightlife and dating"
	_night_button.add_theme_font_size_override("font_size", 22)
	_night_button.toggled.connect(func(on: bool) -> void:
		nightlife = on
		_keep_market())
	_pause_menu.menu_button.get_parent().add_child(_night_button)
	_blood_button = CheckButton.new()
	_blood_button.text = "Blood"
	_blood_button.add_theme_font_size_override("font_size", 22)
	_blood_button.toggled.connect(func(on: bool) -> void:
		Wound.shown = on
		_keep_market())
	_pause_menu.menu_button.get_parent().add_child(_blood_button)
	_pause_menu.quit_requested.connect(func() -> void:
		if quit_requested.get_connections().is_empty():
			Game.end_program(get_tree(), 0)
		else:
			quit_requested.emit())
	_pause_menu.menu_requested.connect(func() -> void: menu_requested.emit())


static func _label(parent: Control, font_size: int, anchor: Control.LayoutPreset, by: Vector2) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_preset(anchor)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH if anchor in [Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM, Control.PRESET_CENTER] \
			else (Control.GROW_DIRECTION_BEGIN if anchor == Control.PRESET_BOTTOM_RIGHT else Control.GROW_DIRECTION_END)
	label.grow_vertical = Control.GROW_DIRECTION_END if anchor == Control.PRESET_CENTER_TOP else (
			Control.GROW_DIRECTION_BOTH if anchor == Control.PRESET_CENTER else Control.GROW_DIRECTION_BEGIN)
	label.offset_left = by.x
	label.offset_right = by.x
	label.offset_top = by.y
	label.offset_bottom = by.y
	parent.add_child(label)
	return label
