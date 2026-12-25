class_name SettingsApply
## Puts the display settings into effect. install() is enough: it applies them now, whenever
## they change, and to every light, environment and particle node that enters the tree later,
## on any screen. What a node asked for is kept in its metadata, so quality can go back up.

const WANTS_SHADOW := &"wants_shadow"
const WANTS := &"wants_quality"
const MIN_WINDOW := Vector2i(960, 540)

static var _installed := false
static var _applied: Array = []


static func install(tree: SceneTree) -> void:
	if not _installed:
		_installed = true
		tree.node_added.connect(_on_node_added)
		Settings.changed.connect(_on_settings_changed)
		_fit_window()
		tree.root.add_child.call_deferred(FpsCounter.new())
	_apply_all()


## Dragging a volume slider also reports a change; that is no reason to touch every light.
static func _on_settings_changed() -> void:
	if _applied != _display_settings():
		_apply_all()


static func _display_settings() -> Array:
	return [Settings.value("graphics"), Settings.value("shadows"), Settings.value("fullscreen")]


static func _apply_all() -> void:
	_applied = _display_settings()
	apply_fullscreen()
	var root := Settings.get_tree().root
	apply_quality(root)
	apply_shadows(root)


static func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.window_get_mode()
	var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var want_full: bool = Settings.value("fullscreen")
	if is_full != want_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_full else DisplayServer.WINDOW_MODE_WINDOWED)
		if not want_full:
			_fit_window()


## The normal window is larger than the screen of a small laptop.
static func _fit_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_min_size(MIN_WINDOW)
	var free := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()).size
	var size := DisplayServer.window_get_size()
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED and free.x > 0 \
			and (size.x > free.x or size.y > free.y):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)


static func apply_quality(root: Window) -> void:
	root.msaa_3d = Quality.get_value("msaa")
	root.scaling_3d_scale = Quality.get_value("scale")
	root.positional_shadow_atlas_size = Quality.get_value("shadow_size")
	RenderingServer.directional_shadow_atlas_set_size(Quality.get_value("shadow_size"), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(Quality.get_value("shadow_filter"))
	RenderingServer.positional_soft_shadow_filter_set_quality(Quality.get_value("shadow_filter"))
	for type: String in ["WorldEnvironment", "GPUParticles3D", "SubViewport"]:
		for node in root.find_children("*", type, true, false):
			_apply_node(node)


static func apply_shadows(root: Node) -> void:
	for node in root.find_children("*", "Light3D", true, false):
		_apply_light(node as Light3D)


static func _on_node_added(node: Node) -> void:
	# Deferred, because code usually finishes setting a node up after or around add_child().
	if node is Light3D or node is WorldEnvironment or node is GPUParticles3D or node is SubViewport:
		_apply_by_id.call_deferred(node.get_instance_id())


static func _apply_by_id(id: int) -> void:
	if not is_instance_id_valid(id):
		return
	var node := instance_from_id(id) as Node
	if node is Light3D:
		_apply_light(node as Light3D)
	else:
		_apply_node(node)


## `current` the first time, later what the object had before quality changed it.
static func _wanted(object: Object, current: Variant) -> Variant:
	if not object.has_meta(WANTS):
		object.set_meta(WANTS, current)
	return object.get_meta(WANTS)


static func _apply_node(node: Node) -> void:
	if node is WorldEnvironment:
		var env := (node as WorldEnvironment).environment
		if env != null:
			var wanted: Array = _wanted(env, [env.ssao_enabled, env.glow_enabled])
			env.ssao_enabled = wanted[0] and Quality.get_value("ssao")
			env.glow_enabled = wanted[1] and Quality.get_value("glow")
	elif node is GPUParticles3D:
		var particles := node as GPUParticles3D
		particles.amount_ratio = float(_wanted(particles, particles.amount_ratio)) * float(Quality.get_value("particles"))
	elif node is SubViewport:
		var view := node as SubViewport
		# Pictures drawn once cost nothing later, so they keep their smooth edges.
		if view.render_target_update_mode != SubViewport.UPDATE_DISABLED and view.render_target_update_mode != SubViewport.UPDATE_ONCE:
			view.msaa_3d = mini(_wanted(view, view.msaa_3d), maxi(Quality.get_value("msaa"), Viewport.MSAA_2X)) as Viewport.MSAA


static func _apply_light(light: Light3D) -> void:
	var sun := light as DirectionalLight3D
	if sun != null:
		var wanted: Array = _wanted(sun, [sun.directional_shadow_mode, sun.directional_shadow_max_distance])
		sun.directional_shadow_max_distance = float(wanted[1]) * float(Quality.get_value("shadow_reach"))
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Quality.level() == Quality.LOW \
			else wanted[0] as DirectionalLight3D.ShadowMode
	if Settings.value("shadows") and (sun != null or Quality.get_value("lamp_shadows")):
		if light.has_meta(WANTS_SHADOW):
			light.shadow_enabled = true
			light.remove_meta(WANTS_SHADOW)
	elif light.shadow_enabled:
		light.set_meta(WANTS_SHADOW, true)
		light.shadow_enabled = false
