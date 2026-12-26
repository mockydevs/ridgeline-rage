class_name StoryScene
extends Node3D
## The chapter's story in a LakeSession: its people, the things that are carried, what is eaten and
## paid, the talk and the line on the screen. It is all the session knows of the story.

const FOLDER: String = "res://data/story/kisumu"
const PLAYABLE: Array[String] = ["eat_first"] ## the missions the game can play so far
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
var _asked: bool = false # act() was this very step
var _talked: float = 0.0 # s since this talk was opened
var _last_talk: String = ""
var _since_talk: float = INF
var _ends: float = 0.0 # s the last goal line stays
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
	_town = null
	_map = null
	_lift = 0.0
	if data.chapter.get("map", "") != String(place):
		return
	_map = map
	_claim_stall(yards)
	_fill_people()
	crate = StoryCrate.new()
	map.add_child(crate)
	crate.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lay(_first_spot())


## The nearest fish stall to the landing is Mama's: found by what it sells, not by its number.
func _claim_stall(yards: TownYards) -> void:
	var stand: Vector3 = Landings.ALL[String(_map.id)]["stand"]
	var best: int = -1
	for n: int in yards.stalls.size():
		if MarketStall.sells(n) == FISH and (best < 0 or yards.stalls[n].origin.distance_to(stand) < yards.stalls[best].origin.distance_to(stand)):
			best = n
	if best < 0:
		push_warning("Story: no fish stall")
		return
	_stall = yards.stalls[best]
	for n: int in range(yards.posts.size() - 1, -1, -1):
		if yards.posts[n].get("stall", -1) == best or yards.posts[n].get("buys", -1) == best:
			yards.posts.remove_at(n)
	var counter: Vector3 = _stall * MarketStall.COUNTER
	var seller: Vector3 = _stall * MarketStall.SELLER
	data.places["fish_stall"] = {"at": [counter.x, counter.z], "face": [seller.x, seller.z]}
	data.places["fish_seller"] = {"at": [seller.x, seller.z], "face": [counter.x, counter.z]}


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
	one.setup(data.people[who]["model"], at, atan2(-(float(face[0]) - at.x), -(float(face[1]) - at.z)))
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


## The people who only stand about leave room for the story's.
func clear_spots(spots: PackedVector3Array) -> PackedVector3Array:
	if _map == null:
		return spots
	var free: PackedVector3Array = []
	for at: Vector3 in spots:
		var taken: bool = at.distance_to(_stall * MarketStall.COUNTER) < 2.5 or at.distance_to(_first_spot().origin) < 1.5
		for one: NamedPerson in people.values():
			taken = taken or at.distance_to(one.person.global_position) < 2.5
		if not taken:
			free.append(at)
	return free


# What the session asks.

func offer() -> Array:
	if not here() or session.mode != LakeSession.Mode.WALK or session.club != null or session.walker.swimming:
		return []
	var asked: Array = runner.offer()
	if not asked.is_empty() and runner.current().get("kind") == "carry" and runner.holding == "" \
			and Vector2(_lies.origin.x - session.walker.global_position.x, _lies.origin.z - session.walker.global_position.z).length() > PICKS:
		return []
	return asked


## Both hands are full: nothing else can be done with them.
func carrying() -> bool:
	return here() and runner.holding != "" and runner.current().get("kind") == "carry"


func act() -> void:
	if runner.current().get("kind") == "talk":
		_begin_talk()
	else:
		runner.act()


## Whether the session's talk is the story's.
func talking() -> bool:
	return _panel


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
	session._box.open(runner.name_of(runner.speaker), runner.words, runner.answers())


## Mode.TALK while the story's person speaks: F goes on, a number answers.
func go_on_talking(delta: float) -> void:
	_talked += delta
	var who: String = runner.current().get("who", "")
	_last_talk = who
	_since_talk = 0.0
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


# Every step.

func _physics_process(delta: float) -> void:
	if not here() or session.mode == LakeSession.Mode.BUSY:
		return
	_begin_after_arriving(delta)
	var walker: Walker = session.walker
	_fill_world(walker)
	runner.purse = session.money
	var was: bool = runner.talking
	var before: String = runner.step_id
	runner.step(delta, _world)
	if _panel and not runner.talking:
		_end_talk()
	if runner.step_id != before or not was and runner.talking:
		_show_talk()
	_since_talk += delta
	_turn_to_crate(delta)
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
	_lay(_first_spot())
	_lift = 0.0


func _fill_world(walker: Walker) -> void:
	_world.position = walker.global_position
	_world.speed = walker.gait_now()
	_world.down = walker.swimming or walker.held or session.holder != null or session.vitals.is_down()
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
	var meets: Vector3 = Handing.between(walker, mama)
	if act_ == &"eat":
		Handing.give(mama, &"tilapia", meets)
		Snack.eat(walker, &"tilapia", meets)
	else:
		Handing.give(walker, &"note", meets)
		Snack.eat(mama, &"note", meets)


## Somebody who has only just been speaking goes on without being asked again.
func _resume_talk() -> void:
	var step: Dictionary = runner.current()
	if step.get("kind") == "talk" and not runner.talking and step["who"] == _last_talk and _since_talk < RESUMES \
			and not offer().is_empty() and session.walker.wish == Vector3.ZERO and session.walker.gait_now() < 0.1:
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
	_move_crate(delta)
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
	else:
		hud.arrow.visible = false


## Where the step wants the player, in the world, or INF.
func _target() -> Vector3:
	var step: Dictionary = runner.current()
	if step.is_empty():
		return Vector3.INF
	if step["kind"] == "talk":
		return _person_at(step["who"]) if people.has(step["who"]) else Vector3.INF
	var place: String = ""
	if step["kind"] == "go":
		place = step["at"]
	elif step["kind"] == "carry":
		if runner.holding.is_empty():
			return _lies.origin
		place = step["at"]
	if place == "":
		return Vector3.INF
	var spot: Vector2 = data.spot(place)
	var at := Vector3(spot.x, 0.0, spot.y)
	at.y = _map.height_at(_map.to_global(at))
	return at


## The story's people look at the player who comes close, and the player at who speaks.
func _watch() -> void:
	var head: Vector3 = session.walker.global_position + Vector3.UP * 1.6
	for one: NamedPerson in people.values():
		one.watched = head if one.person.global_position.distance_to(session.walker.global_position) < 3.5 else Vector3.INF
	if runner.talking and people.has(runner.speaker):
		session.walker.person.motion.watch = (people[runner.speaker] as NamedPerson).person.global_position + Vector3.UP * 1.55
	elif session.mode == LakeSession.Mode.WALK:
		session.walker.person.motion.watch = Vector3.INF


# The crate.

## Where the crate waits: on the ground beside the counter, or on the pier once it is brought there.
func _first_spot() -> Transform3D:
	if _map == null:
		return Transform3D.IDENTITY
	var at: Vector3 = _stall * (MarketStall.COUNTER + Vector3(-0.75, 0.0, -0.05))
	var turn: Basis = _stall.basis
	if save.is_won("eat_first"):
		var head: Vector2 = data.spot("pier_head")
		at = Vector3(head.x - 0.2, 0.0, head.y - 0.9)
		turn = Basis(Vector3.UP, 0.3)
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
		# Down where one stands, in front of the feet.
		var at: Vector3 = session.walker.global_transform * DROPPED
		at.y = _map.height_at(_map.to_global(at))
		_lies = Transform3D(session.walker.global_basis.orthonormalized(), at)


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


## Who picks it up faces it and steps to where the hands reach it.
func _turn_to_crate(delta: float) -> void:
	if runner.holding != "crate" or _lift >= 0.5:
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
	runner.give_up()
	if _panel:
		_end_talk()
	hud.line.text = ""
