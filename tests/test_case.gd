class_name TestCase
extends RefCounted
## Base for tests. Add tests/unit/test_<name>.gd with methods named test_*. Methods may await.

const YARD: float = 45.0 ## us that yard() takes on a quiet machine

var tree: SceneTree
var checks: int = 0
var failures: PackedStringArray = []

static var _shared: Array = [] # may hold nodes that a test has freed already


## Keeps a node for all tests of a file; it is freed after the last one.
static func share(node: Node) -> void:
	_shared.append(node)


## Runs once after the last test of a file.
func after_file() -> void:
	for node: Variant in _shared:
		if is_instance_valid(node):
			node.free()
	_shared.clear()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance,
		"%s: got %.4f, expected %.4f +/- %.4f" % [message, actual, expected, tolerance])


func check_between(actual: float, low: float, high: float, message: String) -> void:
	check(actual >= low and actual <= high,
		"%s: got %.4f, expected %.4f to %.4f" % [message, actual, low, high])


## Advances the simulation by whole physics steps.
func physics_steps(count: int) -> void:
	for i: int in count:
		await tree.physics_frame


## How many times slower than a quiet machine this one is just now, at least 1. A fixed piece of work is
## the yardstick; limits on time are multiplied by it, so that other programs do not fail a test.
## Measure it right next to the work in question, and let the quickest of several count.
static func yard() -> float:
	var started: int = Time.get_ticks_usec()
	var bones: Array[Transform3D] = []
	var names: Dictionary = {}
	for i: int in 60:
		var turn := Basis(Vector3(0.6, 0.8, 0.0), i * 0.1)
		bones.append(Transform3D(turn, Vector3(i, 0.0, 1.0)) if i == 0 else bones[i - 1] * Transform3D(turn, Vector3.UP))
		names[i] = bones[i].basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, 0.5)
	for i: int in 60:
		names[i] = (names[i] as Quaternion) * bones[59 - i].origin
	return Time.get_ticks_usec() - started


static func slower(quickest_yard: float) -> float:
	return maxf(1.0, quickest_yard / YARD)
