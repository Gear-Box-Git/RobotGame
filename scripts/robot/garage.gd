class_name Garage
## Saved designs in user://robots, plus the built-in presets.

const DIR := "user://robots"


static func _path(robot_name: String) -> String:
	return DIR.path_join(robot_name.uri_encode() + ".json")


static func list() -> Array[RobotBlueprint]:
	var out: Array[RobotBlueprint] = []
	if not DirAccess.dir_exists_absolute(DIR):
		return out
	for file in DirAccess.get_files_at(DIR):
		if file.ends_with(".json"):
			var bp := RobotBlueprint.from_dict(JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(file))))
			if bp != null:
				out.append(bp)
	return out


static func save(bp: RobotBlueprint) -> Error:
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := FileAccess.open(_path(bp.name), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(bp.to_dict(), "\t"))
	return OK


static func remove(robot_name: String) -> void:
	DirAccess.remove_absolute(_path(robot_name))


## Finds a saved robot first, then a preset. Null when there is none.
static func find(robot_name: String) -> RobotBlueprint:
	for bp in list() + Presets.all():
		if bp.name == robot_name:
			return bp
	return null


## The robot the player last picked, or the first preset.
static func selected() -> RobotBlueprint:
	var bp := find(Settings.value("robot"))
	return bp if bp != null and bp.validate().is_empty() else Presets.all()[0]
