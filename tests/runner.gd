extends Node
## godot --headless --path . res://tests/runner.tscn [-- filter]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var filter := args[0] if args.size() > 0 else ""
	var failed := 0
	var ran := 0
	for file in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd" or (filter != "" and not file.contains(filter)):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("FAIL %s does not compile" % file)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var method_name: String = method.name
			if not method_name.begins_with("test_"):
				continue
			var test: TestCase = script.new()
			add_child(test)
			await test.call(method_name)
			ran += 1
			if test.failures.is_empty():
				print("ok   %s %s" % [file, method_name])
			else:
				failed += 1
				print("FAIL %s %s\n     %s" % [file, method_name, "\n     ".join(test.failures)])
			test.queue_free()
			await get_tree().process_frame
	print("%d tests, %d failed" % [ran, failed])
	get_tree().quit(1 if failed > 0 or ran == 0 else 0)
