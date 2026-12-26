class_name StoryScene
extends Node3D
## The chapter's story in a LakeSession: its people, the things that are carried, what is eaten and
## paid, the talk and the line on the screen. It is all the session knows of the story.

const FOLDER: String = "res://data/story/kisumu"
const PLAYABLE: Array[String] = ["eat_first"] ## the missions the game can play so far
const DRESS: Dictionary = {"margin_writer": "market", "crossing_hand": "boatman"}
const CALLS: float = 15.0 ## m at which Mama sees somebody coming, waves and calls
const KEYS: String = "W A S D  walk     Shift  run     Mouse  look     F  talk and take     Esc  pause"
const SELLS_AT := Vector3(0.0, 0.0, 0.62) ## against the stall: nearer than MarketStall.SELLER
const BESIDE := Vector3(0.5, 0.0, -0.65) ## of Omondi: where the crate is set down, far enough before him to talk over it
const SITS_DOWN: float = 1.3 ## m from the seat at which F sits down
const SITTING: float = 1.0 ## s until the camera is behind the shoulder of who sits
const BEGINS: float = 4.0 ## s ashore before the first one begins
const FISH: int = 3 ## the MarketStall kind of a fish seller
const COUNTER_REACH: float = 0.3 ## m from the counter at which a talk at the stall is held
const STEPS_UP: float = 2.5 ## s at the start of a talk in which one walks up to the counter
const RESUMES: float = 30.0 ## s within which the same person goes on talking without being asked
## What is done at a step, besides what is said: eating what is handed over, or handing over money.
const ACTS: Dictionary = {"eat_first/boat": &"eat", "eat_first/onions": &"eat", "eat_first/paid": &"pay"}
const CARRIED := Vector3(0.0, 0.94, -0.34) ## the crate against the player's feet
const DROPPED := Vector3(0.0, 0.0, -0.5) ## where it is set down, and stood from to pick it up
const LIFTS: float = 0.9 ## s to pick it up or set it down
const PICKS: float = 1.2 ## m from it at most: nothing flies into the hands

var session: LakeSession
var data: ChapterData
var save: ChapterSave
var runner: ChapterRunner
var people: Dictionary = {} ## person id -> NamedPerson, while the chapter's map is loaded
var crate: StoryCrate
var hud: StoryHud
var left: bool = false ## the player has put the story aside for now

var _map: CityMap
var _world := ChapterWorld.new()
var _stall := Transform3D.IDENTITY # the fish stall
var _waits: float = 0.0
var _lift: float = 0.0 # 0 the crate lies, 1 it is carried
var _lies := Transform3D.IDENTITY # where the crate lies, in the world
var _dry := Vector3.ZERO # where the player last stood on firm ground
var _panel: bool = false # the session stands in Mode.TALK for the story
var _dining: bool = false # a seat at Mama's tables is meant for the player
var _sat: bool = false
var _eaten: bool = false
var _sits_for: float = 0.0
var _seat := Transform3D.IDENTITY
var _tables: EatingPlace
var _served: bool = false # Mama is at the table, or on her way
var _from := Transform3D.IDENTITY # the camera as they sat down
var _asked: bool = false # act() was this very step
var _talked: float = 0.0 # s since this talk was opened
var _last_talk: String = ""
var _since_talk: float = INF
var _ends: float = 0.0 # s the last goal line stays
var _mark: Label3D # over the head of whom the story wants
var _called: bool = false # Mama has waved at this coming
var _farewell: bool = false # Omondi has waved
var _keys: String = "" # the session's own lines of keys
var _rests: int = 2 # how often Mama has taken hold of her table again; first with both hands
var _town: StoryCommotion
var _played: String = "" # the step whose act has been done
var _again_button: Button
var _leave_button: Button


func setup(owner_: LakeSession) -> void:
	session = owner_
	process_priority = -1 # the crate is in its place before the hands reach for it
	data = ChapterData.load_folder(FOLDER)
	for error: String in data.errors:
		push_warning("Story: " + error)
	save = ChapterSave.new(ChapterSave.DEFAULT_PATH if session.memory != "" else "")
	save.load_from_disk()
	runner = ChapterRunner.new(data, save)
	runner.line_spoken.connect(_on_line)
	runner.money_settled.connect(_pay)
	runner.item_taken.connect(_on_taken)
	runner.item_handed.connect(_on_handed)
	runner.item_put.connect(_on_put)
	runner.mission_won.connect(_on_won)
	runner.mission_lost.connect(_on_lost)
	hud = StoryHud.new()
	add_child(hud)
	var column: Node = session._pause_menu.menu_button.get_parent()
	_again_button = _button(column, "Story: try again", try_again)
	_leave_button = _button(column, "Story: leave it for now", leave)


func _button(column: Node, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(func() -> void:
		pressed.call()
		session.set_paused(false))
	column.add_child(button)
	return button


## Whether the chapter's map is the one loaded.
func here() -> bool:
	return is_instance_valid(_map) and session.map == _map


# The world of a place.

## Called while a place is put together, before the town takes its places: the fish stall's seller is
## the story's, and the story's people stand in the map.
func enter(map: CityMap, place: StringName, yards: TownYards) -> void:
	people = {}
	crate = null
	_panel = false
	_dining = false
	_sat = false
	_served = false
	_town = null
	_map = null
	_lift = 0.0
	if data.chapter.get("map", "") != String(place):
		return
	_map = map
	_claim_stall(yards)
	_fill_people()
	_mark = Label3D.new()
	_mark.text = "▼"
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.fixed_size = true
	_mark.pixel_size = 0.001
	_mark.font_size = 34
	_mark.outline_size = 10
	_mark.modulate = Color(1.0, 0.82, 0.2)
	_mark.visible = false
	map.add_child(_mark)
	crate = StoryCrate.new()
	map.add_child(crate)
	crate.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lay(_first_spot())


## Mama's is the stall where the story's places put it, whatever the town's numbering would sell
## there: found by what it sells it moved across the water when the town's stalls were laid anew.
func _claim_stall(yards: TownYards) -> void:
	var spot: Vector2 = data.spot("fish_stall")
	var best: int = -1
	for n: int in yards.stalls.size():
		if best < 0 or _off(yards.stalls[n], spot) < _off(yards.stalls[best], spot):
			best = n
	if best < 0:
		push_warning("Story: no stall")
		return
	_stall = yards.stalls[best]
	_sell_fish(yards, best)
	for n: int in range(yards.posts.size() - 1, -1, -1):
		if yards.posts[n].get("stall", -1) == best or yards.posts[n].get("buys", -1) == best:
			yards.posts.remove_at(n)
	var counter: Vector3 = _stall * MarketStall.COUNTER
	# Close up to the table, so that her hand lies on it.
	var seller: Vector3 = _stall * SELLS_AT
	data.places["fish_stall"] = {"at": [counter.x, counter.z], "face": [seller.x, seller.z]}
	data.places["fish_seller"] = {"at": [seller.x, seller.z], "face": [counter.x, counter.z]}


func _off(stall: Transform3D, spot: Vector2) -> float:
	return Vector2(stall.origin.x, stall.origin.z).distance_to(spot)


func _sell_fish(yards: TownYards, n: int) -> void:
	if MarketStall.sells(n) == FISH:
		return
	for child: Node in yards.get_children():
		if child is StaticBody3D and (child as StaticBody3D).position.distance_to(_stall.origin) < 0.1:
			var fish: StaticBody3D = MarketStall.make(FISH, (n * 3 + n / 4) % MarketStall.CLOTHS.size())
			yards.add_child(fish)
			fish.transform = _stall
			yards.remove_child(child)
			child.queue_free()
			return


## Those of the missions that are won, and of the next one.
func _fill_people() -> void:
	for id: String in PLAYABLE:
		var mission: Dictionary = data.missions.get(id, {})
		for step: Dictionary in mission.get("steps", {}).values():
			var who: String = step.get("who", "")
			if who != "" and not people.has(who) and data.people[who].has("model"):
				_stand(who)
		if not save.is_won(id):
			return


func _stand(who: String) -> void:
	var home: Dictionary = data.places[data.people[who]["home"]]
	var at := Vector3(home["at"][0], 0.0, home["at"][1])
	at.y = _map.height_at(_map.to_global(at))
	var face: Array = home.get("face", [at.x, at.z - 1.0])
	var one := NamedPerson.new()
	_map.add_child(one)
	one.setup(data.people[who]["model"], at, atan2(-(float(face[0]) - at.x), -(float(face[1]) - at.z)), -1.0, DRESS.get(who, ""))
	people[who] = one


## The town's people go round the story's.
func join(town: TownLife) -> void:
	if _map == null:
		return
	_town = StoryCommotion.new()
	_town.noises = town.around.noises
	for one: NamedPerson in people.values():
		_town.standing.append(one.person.global_position)
	town.around = _town


## The people who only stand about leave room for the story's. spots: places, or Townsfolk's spots
## with a company each, of which a whole one goes, so that nobody is left talking to the air.
func clear_spots(spots: Variant) -> Variant:
	if _map == null:
		return spots
	var taken: Dictionary = {} # company -> true
	for spot: Variant in spots:
		if spot is Object and spot.group >= 0 and _in_the_way(spot.at):
			taken[spot.group] = true
	var free: Variant = spots.duplicate()
	for n: int in range(free.size() - 1, -1, -1):
		var spot: Variant = free[n]
		var at: Vector3 = spot.at if spot is Object else spot
		if _in_the_way(at) or spot is Object and taken.has(spot.group):
			free.remove_at(n)
	return free


func _in_the_way(at: Vector3) -> bool:
	var taken: bool = at.distance_to(_stall * MarketStall.COUNTER) < 2.5 or at.distance_to(_first_spot().origin) < 1.5
	for one: NamedPerson in people.values():
		taken = taken or at.distance_to(one.person.global_position) < 2.5
	return taken


# What the session asks.

func offer() -> Array:
	if not here() or session.mode != LakeSession.Mode.WALK or session.club != null or session.walker.swimming:
		return []
	if _dining:
		return [ChapterRunner.OFFER, "F: sit down"] if _flat_from_player(_seat.origin) < SITS_DOWN else []
	var asked: Array = runner.offer()
	if not asked.is_empty() and runner.current().get("kind") == "carry" and runner.holding == "" \
			and Vector2(_lies.origin.x - session.walker.global_position.x, _lies.origin.z - session.walker.global_position.z).length() > PICKS:
		return []
	if not asked.is_empty() and runner.current().get("kind") == "carry" and runner.holding != "" \
			and _flat_from_player(_drop_spot().origin) > PICKS + 0.3:
		return []
	return asked


func _flat_from_player(at: Vector3) -> float:
	return Vector2(at.x - session.walker.global_position.x, at.z - session.walker.global_position.z).length()


## On the ground beside Omondi.
func _drop_spot() -> Transform3D:
	var at := Vector3.ZERO
	var turn := Basis(Vector3.UP, 0.3)
	if people.has("crossing_hand"):
		var omondi: NamedPerson = people["crossing_hand"]
		var stands := Basis(Vector3.UP, omondi.home_heading)
		at = omondi.person.global_position + stands * BESIDE
		turn = stands
	else:
		var head: Vector2 = data.spot("pier_head")
		at = Vector3(head.x - 0.2, 0.0, head.y - 0.9)
	at.y = _map.height_at(_map.to_global(at))
	return Transform3D(turn, at)


## Both hands are full: nothing else can be done with them.
func carrying() -> bool:
	return here() and runner.holding != "" and runner.current().get("kind") == "carry"


func act() -> void:
	if session._attacked() and (_dining or runner.current().get("kind") == "talk"):
		session.say("Not now!")
	elif _dining and not _sat:
		_sit()
	elif runner.current().get("kind") == "talk":
		_begin_talk()
	else:
		runner.act()


## Whether the session's talk is the story's; so is sitting at the table.
func talking() -> bool:
	return _panel or _sat


## A blow, a shot or being taken home: the talk or the meal is had again later.
func break_off() -> void:
	var mode: LakeSession.Mode = session.mode
	if _panel:
		runner.break_off()
		_panel = false
		_since_talk = INF # not by itself: with F
	if _sat:
		var again: bool = not runner.step_id in ["plate", "paid", "owed"]
		_get_up()
		_dining = again
		_eaten = false
	session.mode = mode


## Nothing else is done from a bench.
func sits() -> bool:
	return _sat


func _begin_talk() -> void:
	var who: String = runner.current()["who"]
	session.mode = LakeSession.Mode.TALK
	_panel = true
	session.walker.wish = Vector3.ZERO
	var way: Vector3 = _person_at(who) - session.walker.global_position
	# From over the shoulder, so that both are seen.
	session._yaw = atan2(-way.x, -way.z) + 0.45
	session._pitch = -0.12
	session._message.visible = false
	session._message_left = 0.0
	_asked = true
	_talked = 0.0
	runner.act()
	_show_talk()


func _show_talk() -> void:
	if not runner.talking:
		return
	session._box.aside = true
	session._box.open(runner.name_of(runner.speaker), runner.words, runner.answers(), runner.unaffordable())


## Mode.TALK while the story's person speaks: F goes on, a number answers.
func go_on_talking(delta: float) -> void:
	_talked += delta
	if not _panel:
		return # eating
	var who: String = runner.current().get("who", "")
	_last_talk = who
	_since_talk = 0.0
	if not _sat:
		_face_speaker(who)
	if _asked:
		_asked = false
	elif session.wish.pick > 0:
		runner.pick(session.wish.pick)
	elif session.wish.act:
		runner.act()
	if not runner.talking:
		_end_talk()


func _end_talk() -> void:
	_panel = false
	session._box.close()
	session._box.aside = false
	session.walker.wish = Vector3.ZERO
	session.mode = LakeSession.Mode.WALK
	_get_up()


## The player turns to who speaks; at the stall they also step up to the counter.
func _face_speaker(who: String) -> void:
	var walker: Walker = session.walker
	var way: Vector3 = _person_at(who) - walker.global_position
	way.y = 0.0
	walker.wish = Vector3.ZERO
	if data.people.get(who, {}).get("home", "") == "fish_seller":
		var to: Vector3 = _stall * MarketStall.COUNTER - walker.global_position
		to.y = 0.0
		if to.length() > COUNTER_REACH and _talked < STEPS_UP:
			walker.wish = to.normalized() * clampf(to.length() * 1.6, 0.3, 0.7)
			return
	if absf(angle_difference(walker.rotation.y, atan2(-way.x, -way.z))) > 0.08:
		walker.wish = way.normalized() * 0.08 # just enough to turn on the spot


func _person_at(who: String) -> Vector3:
	if people.has(who):
		return (people[who] as NamedPerson).person.global_position
	return session.walker.global_position


# What the story's people do.

## Mama tends her stall; who speaks helps it with the hands.
func _busy(delta: float) -> void:
	var speaking: String = runner.speaker if runner.talking else ""
	for id: String in people:
		var person: Person = (people[id] as NamedPerson).person
		if id == speaking and person.motion.pastime.playing == &"":
			person.motion.pastime.talk(runner.words.length())
		elif id != speaking:
			person.motion.pastime.hush()
	if not people.has("margin_writer"):
		return
	var mama: Person = (people["margin_writer"] as NamedPerson).person
	var hands: StallHands = StallHands.of(mama)
	if hands == null:
		hands = StallHands.give_hands(mama, _stall, FISH, true, 5)
		mama.motion.pastime.allowed = false # the stall is what she does while she stands
	hands.free = not _served and speaking != "margin_writer" and Snack.of(mama) == null and mama.get_node_or_null(^"Waving") == null \
			and mama.get_node_or_null(^"Handing") == null
	# Never idle: whenever her hands would hang, one leans on the table or puts the fish straight.
	if hands.free and hands.playing == StallHands.HANGS_DOWN:
		_rests += 1
		hands._start([StallHands.BOTH, StallHands.TIDIES, StallHands.ONE][_rests % 3], 7.0)


## A wave and a call to who comes, and Omondi's to who goes back.
func _greet() -> void:
	if people.has("margin_writer"):
		var away: float = _flat_from_player((people["margin_writer"] as NamedPerson).person.global_position)
		if away > CALLS * 1.6:
			_called = false
		elif away < CALLS and not _called and runner.state == ChapterRunner.State.ACTIVE \
				and runner.step_id in ["arrive", "back", "report"] and not runner.talking:
			_called = true
			Waving.wave((people["margin_writer"] as NamedPerson).person)
			session.say("Mama Akinyi: %s" % ("Karibu! Over here, the fish is hot!" if runner.step_id == "arrive" else "There you are!"))
	if runner.step_id != "back":
		_farewell = false
	elif not _farewell and people.has("crossing_hand") and not runner.talking and runner.step_time > 0.8:
		_farewell = true
		Waving.wave((people["crossing_hand"] as NamedPerson).person)
		session.say("Mzee Omondi: Greet Akinyi for me!")


# Every step.

func _physics_process(delta: float) -> void:
	if not here() or session.mode == LakeSession.Mode.BUSY:
		return
	_begin_after_arriving(delta)
	var walker: Walker = session.walker
	_fill_world(walker)
	runner.purse = session.money
	_dine()
	if is_instance_valid(session.town):
		# Nothing of the town breaks in on a meal, a clock, or somebody with both hands full.
		session.town.story_holds = _sat or runner.state == ChapterRunner.State.ACTIVE and (runner.current().has("limit_s") or runner.holding != "")
	var was: bool = runner.talking
	var before: String = runner.step_id
	runner.step(delta, _world)
	if _panel and not runner.talking:
		_end_talk()
	if runner.step_id != before or not was and runner.talking:
		_show_talk()
	_since_talk += delta
	_turn_to_crate(delta)
	_greet()
	_play_step()
	_resume_talk()


func _begin_after_arriving(delta: float) -> void:
	if left or runner.state != ChapterRunner.State.IDLE:
		return
	for id: String in PLAYABLE:
		if not save.is_won(id):
			_waits += delta
			if _waits > BEGINS:
				runner.start(id)
				_after_start()
			return


func _after_start() -> void:
	var tables: Node = _map.get_node_or_null(^"EatingPlace")
	if tables != null and tables.has_method(&"keep_free"):
		tables.call(&"keep_free", 1)
	_lay(_first_spot())
	_lift = 0.0


func _fill_world(walker: Walker) -> void:
	_world.position = walker.global_position
	_world.speed = walker.gait_now()
	_world.down = walker.swimming or (walker.held and not _sat) or session.holder != null or session.vitals.is_down()
	_world.hour = TimeOfDay.current
	match session.mode:
		LakeSession.Mode.WALK, LakeSession.Mode.TALK:
			_world.mode = &"foot"
			if not _world.down:
				_dry = walker.global_position
		LakeSession.Mode.ROAD:
			_world.mode = &"bike"
		_:
			_world.mode = &"boat"
	_world.people = {}
	for id: String in people:
		_world.people[id] = (people[id] as NamedPerson).person.global_position


## What is done at a step, once.
func _play_step() -> void:
	var key: String = "%s/%s" % [runner.mission_id, runner.step_id] if runner.state == ChapterRunner.State.ACTIVE else ""
	if key == _played or runner.talking or session.mode != LakeSession.Mode.WALK:
		return
	_played = key
	var act_: StringName = ACTS.get(key, &"")
	if act_ == &"" or not people.has("margin_writer"):
		return
	var walker: Person = session.walker.person
	var mama: Person = (people["margin_writer"] as NamedPerson).person
	if act_ == &"eat":
		_eat()
		return
	var meets: Vector3 = Handing.between(walker, mama)
	Handing.give(walker, &"note", meets)
	Snack.eat(mama, &"note", meets)


# The meal at Mama's tables.

## A seat is meant for the player; they walk to it themselves.
func _eat() -> void:
	var tables := _map.get_node_or_null(^"EatingPlace") as EatingPlace
	if tables == null or not tables.has_seat():
		push_warning("Story: no seat to eat at")
		return
	_tables = tables
	if not tables.plate_empty.is_connected(_on_plate_empty):
		tables.plate_empty.connect(_on_plate_empty)
	_seat = tables.seat()
	_dining = true
	_eaten = false


func _sit() -> void:
	var walker: Walker = session.walker
	_from = session.get_viewport().get_camera_3d().global_transform
	walker.place(_seat.origin, -_seat.basis.z)
	_tables.sit_down(walker.person, &"tilapia")
	walker.held = true
	session.mode = LakeSession.Mode.TALK
	session._message.visible = false
	session._message_left = 0.0
	_sat = true
	_sits_for = 0.0
	if not _served:
		_serve()


## While the meal lasts the step stands still; when the plate is empty and Mama is there, she talks.
func _dine() -> void:
	if _served and not _dining and runner.step_id not in ["plate", "paid", "owed"]:
		_go_home()
	if not _dining:
		return
	var mama: NamedPerson = people["margin_writer"]
	if runner.step_id in ["boat", "onions"]:
		runner.step_time = INF if _sat and _eaten and not mama.walking() else minf(runner.step_time, 0.0)
	elif _sat and runner.step_id == "plate" and not _panel and not runner.talking:
		_begin_talk()


func _get_up() -> void:
	if _sat:
		var camera: Camera3D = session.get_viewport().get_camera_3d()
		session._came_from = camera.global_transform
		session._comes = 0.0
		_tables.get_up(session.walker.person)
		session.walker.held = false
		session._yaw = session.walker.rotation.y
		session.mode = LakeSession.Mode.WALK
	_dining = false
	_sat = false


func _on_plate_empty(person: Person) -> void:
	if person == session.walker.person:
		_eaten = true


## Between the two tables, a step from the player.
func _beside_seat() -> Vector3:
	var local: Vector3 = _tables.to_local(_seat.origin)
	return _tables.to_global(Vector3(0.0, 0.0, 0.05 * signf(local.z)))


## The way from behind her stall to her tables: round the nearer end of the one, in between the others.
func _way_to_table() -> Array[Vector3]:
	var end: Vector3 = _stall * Vector3(1.7, 0.0, 0.62)
	var other: Vector3 = _stall * Vector3(-1.7, 0.0, 0.62)
	if other.distance_to(_tables.global_position) < end.distance_to(_tables.global_position):
		end = other
	# In from the side of the tables that the stall is on, or she would go through the next stall.
	var side: float = signf(_tables.to_local(end).z)
	return [end, _tables.to_global(Vector3(0.18, 0.0, 2.0 * side)), _beside_seat()]


func _serve() -> void:
	var to: Vector3 = _seat.origin - _beside_seat()
	_served = true
	(people["margin_writer"] as NamedPerson).walk(_way_to_table(), atan2(-to.x, -to.z), _height)


func _go_home() -> void:
	_served = false
	if not people.has("margin_writer"):
		return
	var way: Array[Vector3] = _way_to_table()
	way.reverse()
	way.pop_front()
	way.append(_stall * SELLS_AT)
	var faces: Vector3 = _stall * MarketStall.COUNTER - _stall * SELLS_AT
	(people["margin_writer"] as NamedPerson).walk(way, atan2(-faces.x, -faces.z), _height)


func _height(at: Vector3) -> float:
	return _map.height_at(at)


## Over the shoulder of who sits, with the plate and Mama in view, drifting slowly. It stays under the
## cloth. False when the session's own camera is wanted.
func frames(camera: Camera3D, delta: float) -> bool:
	if not _sat:
		return false
	_sits_for += delta
	var side: float = signf((_seat.affine_inverse() * _beside_seat()).x)
	var drift: float = sin(_sits_for * 0.23) * 0.07
	var eye: Vector3 = _seat * Vector3(side * (0.6 + drift), 1.74 + drift * 0.5, 0.72)
	var at: Vector3 = _seat * Vector3(side * 0.24, 0.92, -0.55)
	var to := Transform3D(Basis.looking_at(at - eye), eye)
	camera.fov = 60.0
	camera.global_transform = _from.interpolate_with(to, smoothstep(0.0, SITTING, _sits_for))
	return true


## Somebody who has only just been speaking goes on without being asked again.
func _resume_talk() -> void:
	var step: Dictionary = runner.current()
	if step.get("kind") == "talk" and not runner.talking and step["who"] == _last_talk and _since_talk < RESUMES \
			and not offer().is_empty() and not session._attacked() and session.walker.wish == Vector3.ZERO and session.walker.gait_now() < 0.1:
		_begin_talk()


func _process(delta: float) -> void:
	var on: bool = here() and session.club == null and session.mode != LakeSession.Mode.ROAD and session.mode != LakeSession.Mode.BUSY
	hud.visible = on
	var menu: bool = here() and not (runner.state == ChapterRunner.State.IDLE and save.is_won(PLAYABLE[-1]))
	_again_button.visible = menu and runner.state != ChapterRunner.State.WON
	_leave_button.visible = menu and runner.state == ChapterRunner.State.ACTIVE
	if not here():
		return
	_watch()
	_busy(delta)
	_move_crate(delta)
	_show_keys()
	_point_out()
	if runner.talking:
		_show_talk()
	_ends = maxf(_ends - delta, 0.0)
	var target: Vector3 = _target()
	var away: float = Vector2(target.x - session.walker.global_position.x, target.z - session.walker.global_position.z).length()
	if runner.state == ChapterRunner.State.ACTIVE:
		hud.line.text = runner.goal
		if runner.goal != "" and target != Vector3.INF and away > StoryHud.CLOSE:
			hud.line.text += "   %d m" % roundi(away)
		var step: Dictionary = runner.current()
		if step.has("limit_s") and runner.goal != "":
			var rest: int = maxi(ceili(float(step["limit_s"]) - runner.step_time), 0)
			hud.line.text += "   %d:%02d" % [rest / 60, rest % 60]
	elif runner.state != ChapterRunner.State.LOST and _ends <= 0.0:
		hud.line.text = ""
	if on and runner.state == ChapterRunner.State.ACTIVE and target != Vector3.INF and not runner.talking:
		hud.point_at(get_viewport().get_camera_3d(), target + Vector3.UP * 2.1, away)
		# The mark over the head says it already, when it is in view.
		if _mark.visible and hud.arrow.rotation == 0.0:
			hud.arrow.visible = false
	else:
		hud.arrow.visible = false


## Where the step wants the player, in the world, or INF.
func _target() -> Vector3:
	var step: Dictionary = runner.current()
	if _dining and not _sat:
		return _seat.origin
	if step.is_empty():
		return Vector3.INF
	if step["kind"] == "talk":
		return _person_at(step["who"]) if people.has(step["who"]) else Vector3.INF
	var place: String = ""
	if step["kind"] == "go":
		place = step["at"]
	elif step["kind"] == "carry":
		return _lies.origin if runner.holding.is_empty() else _drop_spot().origin
	if place == "":
		return Vector3.INF
	var spot: Vector2 = data.spot(place)
	var at := Vector3(spot.x, 0.0, spot.y)
	at.y = _map.height_at(_map.to_global(at))
	return at


## The story's people look at the player who comes close, and the player at who speaks.
func _watch() -> void:
	var head: Vector3 = session.walker.global_position + Vector3.UP * 1.6
	for id: String in people:
		var one: NamedPerson = people[id]
		one.speaking = runner.talking and runner.speaker == id
		var near: bool = one.person.global_position.distance_to(session.walker.global_position) < 3.5
		# Mama has her stall to mind and looks up when she speaks; the others look at who comes.
		one.watched = head if one.speaking or near and id != "margin_writer" else Vector3.INF
	if runner.talking and people.has(runner.speaker):
		session.walker.person.motion.watch = (people[runner.speaker] as NamedPerson).person.global_position + Vector3.UP * 1.55
	elif session.mode == LakeSession.Mode.WALK or _sat:
		session.walker.person.motion.watch = Vector3.INF


## A mark over the head of whom the story wants, seen from across the market.
func _point_out() -> void:
	var step: Dictionary = runner.current()
	var who: String = step.get("who", "") if step.get("kind") == "talk" else ("margin_writer" if runner.step_id == "arrive" else "")
	_mark.visible = people.has(who) and not runner.talking and hud.visible
	if _dining:
		_mark.visible = not _sat and hud.visible
		_mark.global_position = _seat.origin + Vector3.UP * 1.5
	elif _mark.visible:
		_mark.global_position = (people[who] as NamedPerson).person.global_position + Vector3.UP * 2.15


## One line of keys while a mission runs, not three.
func _show_keys() -> void:
	if _keys == "":
		_keys = session._help.text
	var short: bool = runner.state != ChapterRunner.State.WON and not left
	session._help.text = KEYS if short else _keys


# The crate.

## Where the crate waits: on the ground beside the counter, or on the pier once it is brought there.
func _first_spot() -> Transform3D:
	if _map == null:
		return Transform3D.IDENTITY
	if save.is_won("eat_first"):
		return _drop_spot()
	# At the end of the stall that one comes past from the tables, not across the counter from them.
	var tables: Vector3 = EatingPlace.ALL[_map.id]["at"]
	var side: float = signf((_stall.affine_inverse() * tables).x)
	var at: Vector3 = _stall * Vector3(side * 1.75, 0.0, -0.3)
	var turn: Basis = _stall.basis
	at.y = _map.height_at(_map.to_global(at))
	return Transform3D(turn, at)


func _lay(at: Transform3D) -> void:
	_lies = at
	if runner.state == ChapterRunner.State.ACTIVE and runner.holding.is_empty():
		runner.lies_at = at.origin


func _on_taken(what: String) -> void:
	if what == "crate":
		var hands: Holding = Holding.of(session.walker.person)
		hands.holds = true
		hands.under = true


func _on_handed(what: String) -> void:
	if what == "crate":
		_lies = _drop_spot()


## Dropped on the way, or the mission is over while it is carried.
func _on_put(what: String, _at: Vector3) -> void:
	if what != "crate" or _map == null:
		return
	if runner.state != ChapterRunner.State.ACTIVE:
		_lay(_first_spot())
		return
	var at: Vector3 = _dry
	at.y = _map.height_at(_map.to_global(at))
	_lies = Transform3D(session.walker.global_basis.orthonormalized(), at)
	runner.lies_at = at


func _move_crate(delta: float) -> void:
	if crate == null:
		return
	var walker: Walker = session.walker
	var held: bool = runner.holding == "crate"
	_lift = move_toward(_lift, 1.0 if held else 0.0, delta / LIFTS)
	var body: Transform3D = walker.get_global_transform_interpolated()
	var carried: Transform3D = body * Transform3D(Basis.IDENTITY, CARRIED)
	# It leaves the ground only when the hands have it.
	var k: float = smoothstep(0.5, 1.0, _lift)
	crate.global_transform = _lies.interpolate_with(carried, k)
	var hands := walker.person.get_node_or_null(^"Holding") as Holding
	if hands == null:
		return
	if _lift <= 0.0 and not held:
		if hands.holds:
			hands.let_go()
		return
	# Knees bent while it is low.
	hands.holds = held or _lift > 0.15
	hands.deep = clampf((1.0 - _lift) * 2.0, 0.0, 1.0) if hands.holds else 0.0
	var frame: Transform3D = crate.global_transform
	hands.grips = [frame * Vector3(-StoryCrate.SIZE.x * 0.5, 0.02, 0.02), frame * Vector3(StoryCrate.SIZE.x * 0.5, 0.02, 0.02)]


## Who picks it up or sets it down faces the place and steps to where the hands reach it.
func _turn_to_crate(delta: float) -> void:
	var up: bool = runner.holding == "crate"
	if crate == null or (up and _lift >= 0.5) or (not up and (_lift <= 0.3 or session.mode != LakeSession.Mode.WALK)):
		return
	var way: Vector3 = _lies.origin - session.walker.global_position
	way.y = 0.0
	session.walker.rotation.y = rotate_toward(session.walker.rotation.y, atan2(-way.x, -way.z), 6.0 * delta)
	var short: float = way.length() + DROPPED.z
	session.walker.global_position += way.normalized() * clampf(short, -delta, delta * 2.0)


# What happens.

func _on_line(who: String, text: String) -> void:
	if people.has(who):
		var face: FaceLife = FaceLife.of((people[who] as NamedPerson).person)
		face.say(text)
		face.smile = 0.5
	if not runner.talking:
		session.say("%s: %s" % [runner.name_of(who), text])
	_show_talk.call_deferred()


func _pay(money: int) -> void:
	session.money = maxi(session.money + money, 0)


func _on_won(money: int) -> void:
	_pay(money)
	_ends = 7.0
	var title: String = data.missions[runner.mission_id]["title"]
	hud.line.text = "%s: done.   +%d shillings" % [title, money]


func _on_lost(reason: StringName) -> void:
	hud.line.text = "" if left else ("Too late. " if reason == &"time" else "") + "Pause, then \"Story: try again\""


# The pause menu.

func try_again() -> void:
	left = false
	_get_up()
	if runner.state == ChapterRunner.State.ACTIVE:
		runner.give_up()
	if _panel:
		_end_talk()
	if not runner.try_again():
		for id: String in PLAYABLE:
			if runner.start(id):
				break
	_played = ""
	_last_talk = ""
	_after_start()


func leave() -> void:
	left = true
	_get_up()
	runner.give_up()
	if _panel:
		_end_talk()
	hud.line.text = ""
