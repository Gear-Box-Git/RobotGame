class_name SettingsApply
## Puts the display settings into effect. install() is enough: it applies them now, whenever
## they change, and to every light that enters the tree later, on any screen.

const WANTS_SHADOW := &"wants_shadow"

static var _installed := false


static func install(tree: SceneTree) -> void:
	if not _installed:
		_installed = true
		tree.node_added.connect(_on_node_added)
		Settings.changed.connect(_apply_all)
	_apply_all()


static func _apply_all() -> void:
	apply_fullscreen()
	apply_shadows(Settings.get_tree().root)


static func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.window_get_mode()
	var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var want_full: bool = Settings.value("fullscreen")
	if is_full != want_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_full else DisplayServer.WINDOW_MODE_WINDOWED)


static func apply_shadows(root: Node) -> void:
	for node in root.find_children("*", "Light3D", true, false):
		_apply_light(node as Light3D)


static func _on_node_added(node: Node) -> void:
	# Deferred, because code usually sets shadow_enabled after or around add_child().
	if node is Light3D and not Settings.value("shadows"):
		_apply_light_by_id.call_deferred(node.get_instance_id())


static func _apply_light_by_id(id: int) -> void:
	if is_instance_id_valid(id):
		_apply_light(instance_from_id(id) as Light3D)


static func _apply_light(light: Light3D) -> void:
	if Settings.value("shadows"):
		if light.has_meta(WANTS_SHADOW):
			light.shadow_enabled = true
			light.remove_meta(WANTS_SHADOW)
	elif light.shadow_enabled:
		light.set_meta(WANTS_SHADOW, true)
		light.shadow_enabled = false
