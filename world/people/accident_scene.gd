class_name AccidentScene
extends Node3D
## What gathers where somebody lies hurt: people who come from the pavements, look and film, the traffic
## that slows down and queues, and after a while a reporter with a camera. All of them make way for the
## medics, and go when there is nothing more to see.

signal tells(words: String)

const LOOKS_EVERY: float = 0.5 ## s
const SEEN: float = 60.0 ## m from the player
const LIES: float = 2.5 ## s after which it is no stumble
const COMES: float = 1.3 ## s from one onlooker to the next
const MOST: int = 18
const STAYS: float = 12.0 ## s that they go on standing there after the last one hurt has gone
const LONGEST: float = 200.0 ## s; then even the curious have seen enough
const NEWS: float = 26.0 ## s until a reporter comes
const LANE: float = 1.7 ## m each side of the way of the medics that is kept free

var town: TownLife
var passers: Passers
var medics: Medics
var player: Walker
var streets: Callable ## () -> Traffic or null
var unsafe: Callable ## () -> bool: shots or a fight, nobody stands and looks

var place: String = "town" ## what the reporter calls it
var news: NewsTeam
var by_vehicle: bool = false ## what happened, as far as people can tell

var at := Vector3.INF ## where it is
var time: float = 0.0
var count: int = 0 ## who came

var _next: float = 0.0
var _comes: float = 0.0
var _over: float = 0.0
var _hurt: Dictionary = {} # Reaction -> s that it lies there
var _done: Dictionary = {} # places that were looked at long enough: Reaction -> true


func is_on() -> bool:
	return at != Vector3.INF


func _process(delta: float) -> void:
	if news != null and news.is_gone():
		news.queue_free()
		news = null
	_next -= delta
	if is_on():
		time += delta
		_comes -= delta
	if _next > 0.0 or not is_instance_valid(player):
		return
	_next = LOOKS_EVERY
	var worst: Reaction = _worst()
	if unsafe.is_valid() and unsafe.call() or is_on() and player.global_position.distance_to(at) > SEEN * 1.6:
		end()
		return
	if not is_on():
		if worst != null:
			_begin(worst)
		return
	_over = 0.0 if worst != null and worst.person.global_position.distance_to(at) < 12.0 else _over + LOOKS_EVERY
	if _over > STAYS or time > LONGEST:
		for one: Reaction in _hurt:
			_done[one] = true
		end()
		return
	if _comes <= 0.0 and count < MOST and _over <= 0.0:
		_comes = COMES * (1.0 + count * 0.12)
		if passers.come_to_look(at, count, LONGEST - time):
			count += 1
	if news == null and time > NEWS and _over <= 0.0 and count >= 5:
		_send_news()
	_make_way()
	_mark_the_road()


## They come along a pavement from where the player does not see them appear.
func _send_news() -> void:
	var from: Vector3 = passers.way_in(at, NewsTeam.FROM, player.get_viewport().get_camera_3d())
	if from == Vector3.INF:
		return
	news = NewsTeam.new()
	add_child(news)
	news.says.connect(func(words: String) -> void:
		if player.global_position.distance_to(at) < 25.0:
			tells.emit(words))
	news.words = PackedStringArray([
		"Ziwa News: \"We are in %s, where somebody has been %s.\"" % [place, "hit by a vehicle" if by_vehicle else "badly hurt"],
		"Ziwa News: \"Many people have come to see. The traffic is standing.\"",
		"Ziwa News: \"Please leave the road free for the ambulance.\""])
	news.begin(at, from, town.height_of, town.dry, passers.is_standing_room)


## Who lies there hurt, the nearest, or null.
func _worst() -> Reaction:
	var best: Reaction = null
	var least: float = SEEN
	for one: Reaction in medics._everybody():
		var hurt: bool = one.dead or one.broken != "" or one.wounded != null or one.mood == Reaction.Mood.DOWN
		if not hurt or not one.person.visible:
			_hurt.erase(one)
			_done.erase(one)
			continue
		_hurt[one] = float(_hurt.get(one, 0.0)) + LOOKS_EVERY
		var far: float = one.person.global_position.distance_to(player.global_position)
		if float(_hurt[one]) > LIES and far < least and not _done.has(one):
			least = far
			best = one
	return best


func _begin(one: Reaction) -> void:
	at = one.person.global_position
	time = 0.0
	count = 0
	_comes = 0.0
	_over = 0.0


func end() -> void:
	if not is_on():
		return
	at = Vector3.INF
	if news != null:
		news.leave()
	passers.stop_looking()
	var traffic: Traffic = streets.call() if streets.is_valid() else null
	if is_instance_valid(traffic):
		traffic.standing.clear()


## The medics' way from the car to whoever lies there stays free.
func _make_way() -> void:
	if medics.car == null or not is_instance_valid(medics.car.vehicle):
		return
	passers.make_way(medics.car.vehicle.position, at, LANE)


## Vehicles stop before whoever lies or stands in the road, and queue.
func _mark_the_road() -> void:
	var traffic: Traffic = streets.call() if streets.is_valid() else null
	if traffic == null:
		return
	traffic.standing = [at]
	traffic.standing.append_array(passers.onlookers_in_road())
