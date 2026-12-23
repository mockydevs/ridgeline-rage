extends TestCase
## The buttons: a tap punches, holding kicks, block is held.

const DT: float = 1.0 / 120.0


## Presses an event for `held` steps and returns every attack that came out, as [step, kind, side].
func _press(events: Array[InputEvent], held: int) -> Array[Array]:
	var player := PlayerInput.new()
	tree.root.add_child(player)
	await physics_steps(1)
	player.sample(DT)
	var out: Array[Array] = []
	for event: InputEvent in events:
		event.set(&"pressed", true)
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	for i: int in held + 40:
		if i == held:
			for event: InputEvent in events:
				event.set(&"pressed", false)
				Input.parse_input_event(event)
			Input.flush_buffered_events()
		var input: RiderInput = player.sample(DT)
		if input.attack != RiderInput.Attack.NONE:
			out.append([i, input.attack, input.attack_side])
		await physics_steps(1)
	player.free()
	return out


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event


func test_a_tap_punches_on_release_on_that_side() -> void:
	for case_: Array in [[_key(KEY_Q), -1], [_key(KEY_E), 1], [_pad(JOY_BUTTON_LEFT_SHOULDER), -1],
			[_pad(JOY_BUTTON_RIGHT_SHOULDER), 1]]:
		var out: Array[Array] = await _press([case_[0]], 12)
		check(out.size() == 1 and out[0] == [12, RiderInput.Attack.PUNCH, case_[1]],
				"%s: %s" % [(case_[0] as InputEvent).as_text(), out])


func test_holding_kicks_at_once_and_only_once() -> void:
	var out: Array[Array] = await _press([_key(KEY_E)], 90)
	check(out.size() == 1, "one attack from one press: %s" % [out])
	if out.size() == 1:
		check(out[0][1] == RiderInput.Attack.KICK and out[0][2] == 1, "a right kick")
		check_near(out[0][0] * DT, 0.18, 0.02, "thrown as soon as held long enough")


func test_block_is_held_and_nothing_is_the_default() -> void:
	var blank := RiderInput.new()
	check(blank.attack == RiderInput.Attack.NONE and not blank.block and blank.attack_side == 0, "quiet by default")
	for event: InputEvent in [_key(KEY_F), _pad(JOY_BUTTON_B)]:
		var player := PlayerInput.new()
		tree.root.add_child(player)
		event.set(&"pressed", true)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await physics_steps(2)
		check(player.sample(DT).block and player.sample(DT).block, "%s held: block" % event.as_text())
		event.set(&"pressed", false)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await physics_steps(2)
		check(not player.sample(DT).block, "%s let go" % event.as_text())
		player.free()
