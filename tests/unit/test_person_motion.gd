extends TestCase
## How people walk, run, turn and swim: feet that stay where they are put, nothing that jumps, heads
## over the water.

const STEP: float = 1.0 / 60.0


func _person(who: String = "man") -> Person:
	var person := Person.new()
	Engine.get_main_loop().root.add_child(person)
	person.set_process(false)
	# Moved by hand here, not in physics steps.
	person.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	person.setup_as(who)
	return person


## Where a bone is in the world.
func _at(person: Person, bone: String) -> Vector3:
	return person.transform * person.joint(bone)


func test_planted_feet_do_not_slide() -> void:
	for who: String in ["man", "woman"]:
		var person: Person = _person(who)
		for pace: float in [0.6, 1.0, 1.6, 2.6, 3.6, 4.8]:
			person.gait = pace
			var stood: Array[bool] = [false, false]
			var last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
			var slid: float = 0.0
			var steps: int = 0
			var deepest: float = 0.0
			for i: int in 300:
				person.position.z -= pace * STEP
				person.pose(STEP)
				for side: int in 2:
					var toes: Vector3 = _at(person, "LeftToes" if side == 0 else "RightToes")
					deepest = minf(deepest, toes.y)
					var stands: bool = person.motion.stands_on(side)
					if i > 60 and stands and stood[side]:
						slid = maxf(slid, Vector2(toes.x - last[side].x, toes.z - last[side].z).length())
					if i > 60 and stands and not stood[side]:
						steps += 1
					stood[side] = stands
					last[side] = toes
			print("     %s at %.1f m/s: %.1f mm a frame, %d steps in 4 s" % [who, pace, slid * 1000.0, steps])
			check(slid < 0.004, "%s slides at %.1f m/s: %.4f" % [who, pace, slid])
			check_between(steps, 4, 17, "steps in 4 s at %.1f m/s" % pace)
			check(deepest > -0.02, "no foot in the ground: %.3f" % deepest)
		person.free()


## Somebody who stops keeps one foot where it is, sets the other beside it, and is still soon after.
func test_stopping_takes_a_last_step() -> void:
	var person: Person = _person()
	for run: bool in [false, true]:
		var worst: float = 0.0
		for early: int in 6:
			var pace: float = 4.8 if run else 1.6
			person.motion.life.setup(early + (50 if run else 10))
			person.push = 0.0
			person.gait = pace
			for i: int in 120 + early * 7:
				person.position.z -= pace * STEP
				person.pose(STEP)
			var last: Array[Vector3] = [_at(person, "LeftToes"), _at(person, "RightToes")]
			var stood: Array[bool] = [false, false]
			var slid: float = 0.0
			var both: bool = false
			for i: int in 150:
				var brake: float = lerpf(Walker.SLOWS.x, Walker.SLOWS.y, clampf(inverse_lerp(Walker.WALK, Walker.RUN, pace), 0.0, 1.0))
				var before: float = pace
				pace = move_toward(pace, 0.0, brake * STEP)
				person.gait = pace
				person.push = (pace - before) / STEP
				person.position.z -= pace * STEP
				person.pose(STEP)
				for side: int in 2:
					var toes: Vector3 = _at(person, "LeftToes" if side == 0 else "RightToes")
					var stands: bool = person.motion.stands_on(side)
					if stands and stood[side]:
						slid += Vector2(toes.x - last[side].x, toes.z - last[side].z).length()
					stood[side] = stands
					last[side] = toes
				both = both or i > 90 and stood[0] and stood[1]
			worst = maxf(worst, slid)
			check(both, "stands on both feet in the end")
			var apart: float = absf(last[0].z - last[1].z)
			check(apart < 0.2, "feet beside each other: %.2f m" % apart)
		print("     stopping from a %s: standing feet slide %.0f mm in all" % ["run" if run else "walk", worst * 1000.0])
		check(worst < 0.06, "a standing foot slides: %.3f m" % worst)
	person.free()


## Somebody who stands is never frozen: weight shifts, the head turns, a foot is set down anew, and
## the foot that stays does not slide.
func test_standing_people_live() -> void:
	for who: int in 4:
		var person: Person = _person()
		person.motion.life.setup(who)
		var low := Vector3.INF
		var high := -Vector3.INF
		var turned: float = 0.0
		var slid: float = 0.0
		var last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		var stood: Array[bool] = [false, false]
		for i: int in 1500:
			person.pose(STEP)
			var hips: Vector3 = person.joint("Hips")
			low = low.min(hips)
			high = high.max(hips)
			turned = maxf(turned, absf(person.motion.life.glance.x))
			for side: int in 2:
				var toes: Vector3 = person.joint("LeftToes" if side == 0 else "RightToes")
				var stands: bool = person.motion.stands_on(side)
				if stands and stood[side] and i > 60:
					slid = maxf(slid, Vector2(toes.x - last[side].x, toes.z - last[side].z).length())
				stood[side] = stands
				last[side] = toes
		check_between(high.x - low.x, 0.02, 0.16, "the weight shifts")
		check(high.y - low.y < 0.06, "without bobbing: %.3f" % (high.y - low.y))
		check(turned > 0.1, "the head turns: %.2f" % turned)
		check(slid < 0.003, "a standing foot slides: %.4f" % slid)
		person.free()


## After a hard run the arms and the trunk swing on once and come to rest; the breath stays heavy.
func test_the_body_swings_on_and_breathes() -> void:
	var life := BodyLife.new()
	life.setup(3)
	for i: int in 1500:
		life.step(STEP, 4.8, 0.0, 0.0, Vector2.ZERO, false)
	check(life.effort > 0.9, "out of breath after 25 s: %.2f" % life.effort)
	var ahead: float = 0.0
	var behind: float = 0.0
	for i: int in 240:
		var brakes: bool = i < 34
		life.step(STEP, 4.8 * maxf(1.0 - i / 34.0, 0.0), -8.5 if brakes else 0.0, 0.0, Vector2(-0.1 if brakes else 0.0, 0.0), false)
		ahead = maxf(ahead, life.arms.x)
		if i > 34:
			behind = minf(behind, life.arms.x)
	check_between(ahead, 0.3, 0.9, "the arms swing forwards")
	check_between(behind, -0.5, -0.05, "and back again")
	check(absf(life.arms.x) < 0.08 and absf(life.lean.x) < 0.01, "then they rest: %.3f %.3f" % [life.arms.x, life.lean.x])
	check(life.effort > 0.6, "still breathing hard: %.2f" % life.effort)
	for i: int in 2400:
		life.step(STEP, 0.0, 0.0, 0.0, Vector2.ZERO, false)
	check(life.effort < 0.05, "rested after 40 s: %.2f" % life.effort)


## Starting, stopping, turning round, running: no bone may jump between two frames.
func test_nothing_jumps() -> void:
	var person: Person = _person()
	var pace: float = 0.0
	var most: float = 0.0
	var where: String = ""
	var last: Dictionary = {}
	for i: int in 900:
		var t: float = i * STEP
		var goal: float = 0.0
		if t > 1.0 and t < 4.0: goal = 1.6
		elif t > 5.0 and t < 9.0: goal = 4.8
		elif t > 9.0 and t < 11.0: goal = 1.6
		var before: float = pace
		pace = move_toward(pace, goal, (5.5 if goal > pace else 8.0) * STEP)
		person.turning = 3.0 if (t > 2.5 and t < 3.5) or (t > 12.0 and t < 13.0) else 0.0
		person.push = (pace - before) / STEP
		person.rotation.y += person.turning * STEP
		person.position -= person.basis.z * pace * STEP
		person.gait = pace
		person.pose(STEP)
		for bone: String in ["LeftHand", "RightHand", "Head", "Hips", "LeftFoot", "RightFoot"]:
			var now: Vector3 = person.joint(bone)
			if last.has(bone) and i > 5:
				var gone: float = now.distance_to(last[bone]) / STEP
				if gone > most:
					most = gone
					where = "%s at %.2f s" % [bone, t]
			last[bone] = now
	print("     quickest: %s, %.1f m/s" % [where, most])
	check(most < 11.0, "nothing jumps: %s, %.1f m/s" % [where, most])
	person.free()


func test_feet_find_the_kerb() -> void:
	var person: Person = _person()
	person.ground = func(at: Vector3) -> float: return 0.12 if at.x > 0.0 else 0.0
	for i: int in 60:
		person.pose(STEP)
	var left: float = _at(person, "LeftToes").y
	var right: float = _at(person, "RightToes").y
	check_near(right - left, 0.12, 0.02, "one foot on the kerb")
	person.free()


func test_swimmers_stay_at_the_surface() -> void:
	var person: Person = _person()
	person.swimming = true
	person.position.y = Walker.FLOAT
	for pace: float in [0.0, 1.0, 2.1]:
		person.gait = pace
		var highest: float = -INF
		var feet: float = -INF
		var turned: float = 0.0
		var flat: float = 0.0
		for i: int in 600:
			person.position.z -= pace * STEP
			person.pose(STEP)
			if i < 90:
				continue
			highest = maxf(highest, _at(person, "Head").y)
			feet = maxf(feet, maxf(_at(person, "LeftFoot").y, _at(person, "RightFoot").y))
			var way: Vector3 = _at(person, "Head") - _at(person, "Hips")
			flat = maxf(flat, way.normalized().y)
			var across: Vector3 = _at(person, "RightUpperArm") - _at(person, "LeftUpperArm")
			turned = maxf(turned, absf(across.normalized().y))
		print("     %.1f m/s: head to %.2f m, feet to %.2f m, back at %.0f degrees, rolls %.0f" % [pace, highest, feet, rad_to_deg(asin(flat)), rad_to_deg(asin(turned))])
		check_between(highest, 0.0, 0.35, "the head comes up at %.1f m/s" % pace)
		check(feet < 0.08, "the feet stay in the water at %.1f m/s" % pace)
		if pace > 2.0:
			check(turned > 0.45, "the body rolls in the crawl")
	person.free()


func test_many_people_are_cheap() -> void:
	var crowd: Array[Person] = []
	for i: int in 30:
		var person: Person = _person("man" if i % 2 == 0 else "woman")
		person.gait = 1.0 + (i % 5) * 0.2
		person.motion.starts(i * 1.7)
		person.motion.close = i < 8
		crowd.append(person)
	for i: int in 120:
		for person: Person in crowd:
			person.pose(STEP)
	var from: int = Time.get_ticks_usec()
	for i: int in 120:
		for person: Person in crowd:
			person.position.z -= person.gait * STEP
			person.pose(STEP)
	var each: float = (Time.get_ticks_usec() - from) / 120.0 / crowd.size() / 1000.0
	print("     %.3f ms for each pose, 8 of 30 close by" % each)
	check(each < 1.0, "cost")
	for person: Person in crowd:
		person.free()


## Half a turn on the spot: a planted foot neither slides nor spins, the head goes first, the hips last,
## and the feet end where they belong.
func test_turning_on_the_spot() -> void:
	# Everybody shifts their weight at their own moments: some of these do it during the turn.
	for one: int in 8:
		var quick: float = [2.2, 4.8][one % 2]
		var person: Person = _person()
		person.motion.life.setup(one)
		for i: int in 120:
			person._process(STEP)
		var rate: float = 0.0
		var turned: float = 0.0
		var spun: float = 0.0
		var slid: float = 0.0
		var steps: int = 0
		var ahead: float = 0.0
		var was: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		var way: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		var stood: Array[bool] = [false, false]
		for i: int in 240:
			rate = move_toward(rate, clampf((PI - turned) * 9.0, -quick, quick), 22.0 * STEP)
			turned += rate * STEP
			person.turning = rate
			person.rotation.y += rate * STEP
			person._process(STEP)
			for side: int in 2:
				var name: String = "Left" if side == 0 else "Right"
				var ball: Vector3 = _at(person, name + "Toes")
				var point: Vector3 = ball - _at(person, name + "Foot")
				point.y = 0.0
				var stands: bool = person.motion.stands_on(side)
				if stands and stood[side]:
					slid = maxf(slid, Vector2(ball.x - was[side].x, ball.z - was[side].z).length())
					spun += way[side].angle_to(point)
				steps += int(stands and not stood[side])
				stood[side] = stands
				was[side] = ball
				way[side] = point
			if turned > 0.3 and turned < 2.4:
				var hips: Vector3 = _at(person, "RightUpperLeg") - _at(person, "LeftUpperLeg")
				var shoulders: Vector3 = _at(person, "RightUpperArm") - _at(person, "LeftUpperArm")
				ahead = maxf(ahead, Vector2(hips.x, -hips.z).angle_to(Vector2(shoulders.x, -shoulders.z)))
		var last: float = 0.0
		for side: int in 2:
			last = maxf(last, absf(way[side].angle_to(-person.global_basis.z)))
		print("     half a turn at %.1f rad/s: %d steps, planted feet spin %.0f degrees in all and slide %.1f mm a frame, shoulders %.0f degrees ahead, toes %.0f degrees out at the end" % [
				quick, steps, rad_to_deg(spun), slid * 1000.0, rad_to_deg(ahead), rad_to_deg(last)])
		check_between(float(steps), 3.0, 12.0, "small steps")
		# With the body it would be over 3 rad.
		check(spun < (0.3 if quick < 3.0 else 0.45), "a planted foot does not spin: %.2f rad" % spun)
		check(slid < 0.005, "nor slide: %.4f m" % slid)
		check(ahead > 0.08, "the shoulders go before the hips: %.2f rad" % ahead)
		check(last < 0.45, "both feet point to the front in the end: %.2f rad" % last)
		person.free()


## Two people in the same clothes do not walk alike, and each walks the same way every time.
func test_everybody_walks_in_a_way_of_their_own() -> void:
	var reach: Array[float] = []
	for who: int in [0, 28, 56, 84, 112, 28]: # all of them in the first one's clothes
		var person := Person.new()
		tree.root.add_child(person)
		person.setup(who)
		person.gait = 1.3
		person.motion.near = true
		var low: float = INF
		var high: float = -INF
		for step: int in 240:
			person.position.z -= 1.3 / 60.0
			person.pose(1.0 / 60.0)
			if step > 100:
				low = minf(low, person.joint("LeftHand").z)
				high = maxf(high, person.joint("LeftHand").z)
		reach.append(high - low)
		person.free()
	print("     the left hand swings %s m" % [reach])
	check_near(reach[1], reach[5], 0.001, "the same person walks the same way")
	var sorted: Array[float] = reach.slice(0, 5)
	sorted.sort()
	check(sorted[4] - sorted[0] > 0.08, "arms swing alike: %s" % [reach])
	check(sorted[0] > 0.08 and sorted[4] < 0.95, "nobody marches or walks with stiff arms: %s" % [reach])
