extends SceneTree
## Headless runner. Use tests/run_tests.sh, which also fails on script errors.
## Optional filter: -- <part of file name>

const TEST_DIR: String = "res://tests/unit"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var filter: String = args[0] if args.size() > 0 else ""
	var total: int = 0
	var failed: int = 0
	for file: String in DirAccess.get_files_at(TEST_DIR):
		if not (file.begins_with("test_") and file.ends_with(".gd")) or not (filter.is_empty() or file.contains(filter)):
			continue
		var script: GDScript = load(TEST_DIR.path_join(file))
		if script == null or not script.can_instantiate():
			print("FAIL %s: does not compile" % file)
			total += 1
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var case: TestCase = script.new()
			case.tree = self
			await case.call(name)
			total += 1
			if case.checks == 0:
				case.failures.append("made no checks")
			if case.failures.is_empty():
				print("ok   %s.%s" % [file.get_basename(), name])
			else:
				failed += 1
				for failure: String in case.failures:
					print("FAIL %s.%s: %s" % [file.get_basename(), name, failure])
	print("TESTS %d run, %d failed" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)
