class_name PadRumble
extends RefCounted
## The controller shakes a little for the player: lightly on landing a blow, harder on taking one.
## Only for the bike the person at this computer is riding.


static func watch(fighter: Fighter) -> void:
	fighter.landed.connect(func(_target: Fighter, _kind: RiderInput.Attack, _impulse: Vector3) -> void:
		_shake(0.35, 0.0, 0.12))
	fighter.was_hit.connect(func(_attacker: Fighter, _kind: RiderInput.Attack, impulse: Vector3, _blocked: bool) -> void:
		var strength: float = clampf(impulse.length() / 130.0, 0.25, 1.0)
		_shake(0.6 * strength, 0.8 * strength, 0.22))


static func _shake(weak: float, strong: float, seconds: float) -> void:
	for device: int in Input.get_connected_joypads():
		Input.start_joy_vibration(device, weak, strong, seconds)
