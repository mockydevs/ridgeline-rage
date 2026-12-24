extends SceneTree
## Headless runner. Use tests/run_tests.sh, which also fails on script errors.
## Optional filters: -- <part of file name>... runs the files that match any of them, in one process.
## --part=1/2 runs every second file of those, and --part=2/2 the others, for two processes side by side.

const TEST_DIR: String = "res://tests/unit"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = []
	var part: int = 0
	var parts: int = 1
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			var numbers: PackedStringArray = arg.trim_prefix("--part=").split("/")
			part = int(numbers[0]) - 1
			parts = int(numbers[1])
		else:
			args.append(arg)
	var at: int = -1
	var total: int = 0
	var failed: int = 0
	for file: String in DirAccess.get_files_at(TEST_DIR):
		if not (file.begins_with("test_") and file.ends_with(".gd")) or not _wanted(file, args):
			continue
		at += 1
		if at % parts != part:
			continue
		var script: GDScript = load(TEST_DIR.path_join(file))
		if script == null or not script.can_instantiate():
			print("FAIL %s: does not compile" % file)
			total += 1
			failed += 1
			continue
		var left: Array[Node] = root.get_children()
		var last: TestCase = null
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var case: TestCase = script.new()
			case.tree = self
			last = case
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
		if last != null:
			await last.after_file()
			await physics_frame
			await process_frame
			# Whatever stays in the world can change the tests of the next files.
			for node: Node in root.get_children():
				if node not in left:
					failed += 1
					print("FAIL %s leaves %s (%s) behind" % [file.get_basename(), node.name, node.get_class()])
	print("TESTS %d run, %d failed" % [total, failed])
	quit(1 if failed > 0 or total == 0 else 0)


func _wanted(file: String, filters: PackedStringArray) -> bool:
	for filter: String in filters:
		if file.contains(filter):
			return true
	return filters.is_empty()
