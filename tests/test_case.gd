class_name TestCase
extends RefCounted
## Base for tests. Add tests/unit/test_<name>.gd with methods named test_*. Methods may await.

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
