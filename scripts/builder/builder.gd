extends Node3D
## The builder screen: joins the design logic (BuilderModel), the 3D view and the panels.
## App.args: {back: StringName} is the screen the Back button returns to.

enum Tool { BUILD, MOVE, PAINT, ERASE }

const FOV := 42.0
const START_VIEW := Vector3(PI - 0.62, 0.46, 7.0) ## Yaw, pitch, distance.
const START_PIVOT := Vector3(0, 0.7, -0.35)
const FARTHEST := 10.0
const CLICK_SLOP := 7.0
## "Tip" order for parts that join on every face: upright, on end, then the rest.
const TIPS: Array[Vector3i] = [Vector3i(0, 1, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 0),
	Vector3i(0, -1, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, -1)]
const SCHEMES: Array[Array] = [
	["d9472b", "2b2f36", "f2b632"], ["2f7dd1", "e6ebf2", "ff8a1f"], ["3f9b5a", "26302b", "e9e25a"],
	["8a4bd6", "1f1b2c", "4fe0d0"], ["e8e8e8", "3a3f48", "e02f44"], ["f2c11d", "23262b", "e8572a"],
	["1fb5a8", "17323a", "f4f0d8"], ["c2255c", "2a1a25", "ffd166"], ["6b7a3a", "2c2f22", "d98f3e"],
	["29303b", "9aa7b8", "39d0ff"],
]

static var draft_path := "user://builder_draft.json"

var model := BuilderModel.new()
var tool := Tool.MOVE
var part_id: StringName
var ui: BuilderUi

var _view: BuilderView
var _workshop: Workshop
var _camera: Camera3D
var _stats: BuilderStats
var _last_part: StringName = &"block"
var _spin := 0
var _tip := 0
var _slot := 0
## Yaw, pitch, distance. `_shown` follows it smoothly.
var _orbit := START_VIEW
var _pivot := START_PIVOT
var _shown := START_VIEW
var _shown_pivot := START_PIVOT
var _drag_button := MOUSE_BUTTON_NONE
var _drag_distance := 0.0
var _mouse := Vector2(-1, -1)
var _hit: BuilderModel.Hit
var _plan: BuilderModel.Plan
var _picked_at := Vector2.INF
var _stale := true
var _hover_stale := true
var _picking_color := false
var _color_wait := 0.0
## The open design is an untouched or edited preset.
var _from_preset := false
var _abandoned := false
var _leaving := false
var _back: StringName = &"menu"


func _ready() -> void:
	# Everything here moves in _process, not in physics ticks.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_back = App.args.get("back", &"menu")
	_workshop = Workshop.new()
	add_child(_workshop)
	_view = BuilderView.new()
	add_child(_view)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.near = 0.05
	_camera.far = 60.0
	add_child(_camera)
	ui = BuilderUi.new()
	add_child(ui)
	ui.command.connect(_on_command)
	ui.part_chosen.connect(func(id: StringName) -> void:
		# Clicking the chosen tile again puts the part away.
		if id == part_id:
			set_tool(Tool.MOVE)
		else:
			choose_part(id))
	ui.tool_chosen.connect(set_tool)
	ui.slot_chosen.connect(_choose_slot)
	ui.color_picked.connect(func(slot: int, color: Color) -> void:
		_picking_color = true
		model.set_color(slot, color))
	ui.name_edited.connect(func(text: String) -> void:
		model.bp.name = RobotBlueprint.clean_name(text)
		_show_state())
	ui.show_session(_back != &"lobby", "Lobby" if _back == &"lobby" else "Back")
	ui.show_part(&"")
	model.changed.connect(func() -> void: _stale = true)
	Net.session_ended.connect(_on_session_ended)
	if not _restore_draft():
		_open(Garage.selected())
	_refresh(false)
	_place_camera(1.0)


## Work that is not saved survives the lobby starting a match or the window closing.
func _exit_tree() -> void:
	model.cancel_hold()
	if _abandoned or not model.is_dirty():
		return
	var file := FileAccess.open(draft_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({design = model.bp.to_dict(), saved_name = model.saved_name}))


func _restore_draft() -> bool:
	if not FileAccess.file_exists(draft_path):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(draft_path))
	DirAccess.remove_absolute(draft_path)
	if not data is Dictionary:
		return false
	var design := RobotBlueprint.from_dict((data as Dictionary).get("design"))
	if design == null:
		return false
	model.open_draft(design, str((data as Dictionary).get("saved_name", "")))
	ui.show_name(design.name)
	ui.toast("Your unsaved work is back")
	return true


# --- Every frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	_color_wait -= delta
	# Dragging in a colour picker rebuilds every part, so give it a slower beat.
	if _stale and (not _picking_color or _color_wait <= 0.0):
		_color_wait = 0.1
		_refresh()
	_place_camera(1.0 - exp(-delta * 14.0))
	if _hover_stale and not _stale:
		_hover_stale = false
		_update_hover()


func _refresh(animate := true) -> void:
	_stale = false
	_hover_stale = true
	_stats = BuilderStats.of(model.bp)
	_view.show_design(model.bp, model.loose_parts(), animate)
	_workshop.support(model.bp)
	ui.show_stats(_stats)
	ui.show_colors(model.bp.colors)
	ui.show_history(model.can_undo(), model.can_redo())
	_show_state()
	_show_tool()


func _show_state() -> void:
	if model.is_dirty():
		ui.show_state("Not saved", Color("f2b632"))
	elif model.saved_name != "":
		ui.show_state("Saved", UiTheme.GOOD)
	else:
		ui.show_state("Preset. Saves a copy" if _from_preset else "New", UiTheme.MUTED)


func _show_tool() -> void:
	ui.show_tool(tool, model.mirror, _slot)
	_workshop.set_mirror(model.mirror)
	var spins := "Q / E turn"
	if part_id != &"" and PartCatalog.get_def(part_id).all_faces or model.held != null and model.held.def().all_faces:
		spins += "   T tip over"
	match tool:
		Tool.BUILD:
			ui.show_hint("Left click place   %s   Right click stop" % spins if part_id != &"" else "Choose a part on the left")
		Tool.MOVE:
			ui.show_hint("Click a part to pick it up   Right drag turn the view   Wheel zoom   Shift + drag pan" if model.held == null
				else "Click to put it down   %s   Esc put it back   Delete remove" % spins)
		Tool.PAINT:
			ui.show_hint("Click parts to paint them %s" % BuilderUi.SLOT_NAMES[_slot].to_lower())
		Tool.ERASE:
			ui.show_hint("Click a part to remove it   Ctrl+Z brings it back")


func _place_camera(blend: float) -> void:
	if not _shown.is_equal_approx(_orbit) or not _shown_pivot.is_equal_approx(_pivot):
		_shown = _shown.lerp(_orbit, blend)
		_shown_pivot = _shown_pivot.lerp(_pivot, blend)
		_hover_stale = true
	var out := Vector3(sin(_shown.x) * cos(_shown.y), sin(_shown.y), cos(_shown.x) * cos(_shown.y))
	_camera.position = _shown_pivot + out * _shown.z
	var up := Vector3.UP if absf(_shown.y) < 1.5 else Vector3(-sin(_shown.x), 0, -cos(_shown.x))
	_camera.basis = Basis.looking_at(-out, up)
	# The side panels differ in width; keep the robot in the middle of what is left.
	_camera.h_offset = -0.012 * _shown.z
	_camera.v_offset = -0.02 * _shown.z
	_workshop.face_camera(_shown.x, _camera.position.y)


func _update_hover() -> void:
	if _stale:
		_refresh()
	_hit = null
	_plan = null
	var reason := ""
	var bad := true
	if _mouse.x >= 0.0 and _drag_button == MOUSE_BUTTON_NONE and not ui.has_modal() and not _over_panel():
		_hit = _raycast()
	var none := PackedInt32Array()
	if _placing():
		if _hit != null:
			_plan = model.plan(_target(_hit))
			reason = _plan.error if _plan.error != "" else _plan.note
			bad = _plan.error != ""
		_view.highlight(model.bp, none, UiTheme.ACCENT)
	elif _hit != null and _hit.index >= 0:
		var color := UiTheme.ACCENT
		if tool == Tool.ERASE:
			color = UiTheme.BAD
			if model.bp.parts[_hit.index].id == &"core":
				reason = "The core cannot be removed"
		elif tool == Tool.PAINT:
			color = model.bp.colors[_slot]
		_view.highlight(model.bp, model.group_of(_hit.index), color)
	else:
		_view.highlight(model.bp, none, UiTheme.ACCENT)
	_view.show_ghost(_plan)
	ui.show_reason(reason, _mouse, bad)
	if part_id == &"" and model.held == null:
		ui.show_details(model.bp.parts[_hit.index].id if _hit != null and _hit.index >= 0 else &"")


func _over_panel() -> bool:
	return get_viewport().gui_get_hovered_control() != null


func _placing() -> bool:
	return model.held != null or tool == Tool.BUILD and part_id != &""


func _raycast() -> BuilderModel.Hit:
	var from := _camera.project_ray_origin(_mouse)
	var direction := _camera.project_ray_normal(_mouse)
	if not model.bp.parts.is_empty():
		return model.raycast(from, direction)
	# Only the core exists and it is in the hand: let it move freely on its layer.
	var height := model.held.cell.y * RobotBlueprint.CELL if model.held != null else 1.0
	var spot: Variant = Plane(Vector3.UP, height).intersects_ray(from, direction)
	if spot == null:
		return null
	var hit := BuilderModel.Hit.new()
	hit.cell = Vector3i(((spot as Vector3) / RobotBlueprint.CELL).round()) + Vector3i.DOWN
	return hit


func _target(hit: BuilderModel.Hit) -> RobotBlueprint.Placement:
	var id := model.held.id if model.held != null else part_id
	var part := BuilderModel.snap(id, hit, _spin, TIPS[_tip])
	part.paint = model.held.paint if model.held != null else _slot
	return part


# --- Input -----------------------------------------------------------------------------------

## Drags belong to the view until the button is released, even across the panels.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event as InputEventMouse).position
		_hover_stale = true
	if _drag_button == MOUSE_BUTTON_NONE:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_drag_distance += motion.relative.length()
		if motion.shift_pressed:
			var scale_factor := _orbit.z * 0.0011
			_pivot -= (_camera.basis.x * motion.relative.x - _camera.basis.y * motion.relative.y) * scale_factor
			_pivot = _pivot.clamp(Vector3(-2.5, 0, -3), Vector3(2.5, 3, 3))
		else:
			_orbit.x -= motion.relative.x * 0.007
			_orbit.y = clampf(_orbit.y + motion.relative.y * 0.006, -1.1, 1.55)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index == _drag_button and not click.pressed:
			_drag_button = MOUSE_BUTTON_NONE
			if click.button_index == MOUSE_BUTTON_RIGHT and _drag_distance < CLICK_SLOP:
				_step_back()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if ui.has_modal():
		if event.is_action_pressed(&"ui_cancel"):
			ui.close_modal()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventKey and event.is_pressed():
		if _on_key(event as InputEventKey):
			_hover_stale = true
			get_viewport().set_input_as_handled()


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if event.pressed:
		get_viewport().gui_release_focus()
	match event.button_index:
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if event.pressed and _drag_button == MOUSE_BUTTON_NONE:
				_drag_button = event.button_index
				_drag_distance = 0.0
		MOUSE_BUTTON_WHEEL_UP:
			_orbit.z = maxf(_orbit.z * 0.9, 2.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			_orbit.z = minf(_orbit.z * 1.11, FARTHEST)
		MOUSE_BUTTON_LEFT:
			# A click can arrive before the frame that would have updated the hover.
			_update_hover()
			if event.pressed:
				_press()
			elif model.held != null and _picked_at.distance_to(event.position) > CLICK_SLOP * 2.0 and _picked_at != Vector2.INF:
				_picked_at = Vector2.INF
				if _plan != null:
					_put()


func _press() -> void:
	if _placing():
		_picked_at = Vector2.INF
		if _plan != null:
			_put()
		return
	if _hit == null or _hit.index < 0:
		return
	match tool:
		Tool.MOVE:
			_picked_at = _mouse
			model.pick_up(_hit.index)
			_spin = model.held.rot & 3
			_tip = maxi(TIPS.find(RobotBlueprint.NORMALS[model.held.rot >> 2]), 0)
			ui.show_details(model.held.id)
			_sound(&"click")
		Tool.PAINT:
			_sound(&"place" if model.paint(_hit.index, _slot) else &"click")
		Tool.ERASE:
			_erase_hovered()


func _put() -> void:
	var error := model.place(_plan.main)
	_sound(&"error" if error != "" else &"place")
	if error == "":
		_plan = null


func _erase_hovered() -> void:
	var error := model.erase(_hit.index)
	_sound(&"error" if error != "" else &"remove")
	if error != "":
		ui.toast(error, true)
	_hit = null


func _on_key(event: InputEventKey) -> bool:
	var key := event.physical_keycode if event.keycode == KEY_NONE else event.keycode
	if event.is_command_or_control_pressed():
		match key:
			KEY_Z:
				_on_command(&"redo" if event.shift_pressed else &"undo")
			KEY_Y:
				_on_command(&"redo")
			KEY_S:
				_on_command(&"save_as" if event.shift_pressed else &"save")
			KEY_O:
				_on_command(&"load")
			KEY_N:
				_on_command(&"new")
			_:
				return false
		return true
	match key:
		KEY_Q:
			_turn(-1)
		KEY_E, KEY_R:
			_turn(1)
		KEY_T:
			_tip = (_tip + 1) % TIPS.size()
			_sound(&"hover")
		KEY_M:
			_on_command(&"mirror")
		KEY_1, KEY_2, KEY_3, KEY_4:
			set_tool(key - KEY_1)
		KEY_C:
			if _hit != null and _hit.index >= 0 and model.held == null:
				var copied := model.bp.parts[_hit.index]
				if copied.id == &"core":
					return true
				_spin = copied.rot & 3
				_tip = maxi(TIPS.find(RobotBlueprint.NORMALS[copied.rot >> 2]), 0)
				choose_part(copied.id)
		KEY_F, KEY_HOME:
			_on_command(&"view_reset")
		KEY_DELETE, KEY_BACKSPACE, KEY_X:
			_update_hover()
			if model.held != null:
				var error := model.drop_held()
				_sound(&"error" if error != "" else &"remove")
				if error != "":
					ui.toast(error, true)
			elif _hit != null and _hit.index >= 0:
				_erase_hovered()
		KEY_ESCAPE:
			_step_back()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN:
			_shift({KEY_LEFT: Vector3i.LEFT, KEY_RIGHT: Vector3i.RIGHT, KEY_UP: Vector3i.FORWARD,
				KEY_DOWN: Vector3i.BACK, KEY_PAGEUP: Vector3i.UP, KEY_PAGEDOWN: Vector3i.DOWN}[key])
		_:
			return false
	return true


func _turn(step: int) -> void:
	_spin = posmod(_spin + step, 4)
	_sound(&"hover")


func _shift(offset: Vector3i) -> void:
	if model.held != null:
		return
	var error := model.shift(offset)
	if error != "":
		_sound(&"error")
		ui.toast(error, true)


## Esc and right click: let go of what is in the hand, then of the tool.
func _step_back() -> void:
	if model.held != null:
		model.cancel_hold()
		_sound(&"click")
	elif tool != Tool.MOVE:
		set_tool(Tool.MOVE)
	_hover_stale = true


# --- Commands --------------------------------------------------------------------------------

func choose_part(id: StringName) -> void:
	model.cancel_hold()
	part_id = id
	_last_part = id
	tool = Tool.BUILD
	ui.show_part(id)
	_show_tool()
	_hover_stale = true


func set_tool(new_tool: int) -> void:
	model.cancel_hold()
	tool = new_tool as Tool
	part_id = _last_part if tool == Tool.BUILD else &""
	ui.show_part(part_id)
	_show_tool()
	_hover_stale = true


func _choose_slot(slot: int) -> void:
	_slot = slot
	if tool != Tool.BUILD:
		set_tool(Tool.PAINT)
	_show_tool()
	_hover_stale = true


func _on_command(what: StringName) -> void:
	match what:
		&"undo", &"redo":
			if not (model.undo() if what == &"undo" else model.redo()):
				_sound(&"error")
		&"mirror":
			model.mirror = not model.mirror
			_show_tool()
			_hover_stale = true
		&"shuffle":
			_shuffle()
		&"drop_color":
			_picking_color = false
			model.end_drag()
		&"view_front":
			_look(PI, 0.12)
		&"view_side":
			_look(PI / 2.0, 0.12)
		&"view_top":
			_look(0.0, 1.55)
		&"view_reset":
			_look(START_VIEW.x, START_VIEW.y)
		&"new":
			_guard(func() -> void:
				var blank := RobotBlueprint.create_default()
				blank.name = BuilderModel.unique_name(blank.name)
				_open(blank)
				# There is nothing to move yet, so start with a part in the hand.
				choose_part(&"block"))
		&"load":
			_show_list()
		&"save":
			_save(ui.current_name(), true)
		&"save_as":
			ui.ask_name("Save a copy as", BuilderModel.unique_name(RobotBlueprint.clean_name(ui.current_name())),
				func(text: String) -> void: _save(text, false))
		&"test":
			_test_drive()
		&"back":
			_guard(_leave)


## Turns to a direction and steps back far enough to see the whole robot.
func _look(yaw: float, pitch: float) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	for cell: Vector3i in model.bp.occupancy():
		low = low.min(Vector3(cell) * RobotBlueprint.CELL)
		high = high.max(Vector3(cell) * RobotBlueprint.CELL)
	_pivot = START_PIVOT
	var distance := START_VIEW.z
	if low.is_finite():
		var size := (high - low).length()
		# Small robots keep the FRONT marker in view, big ones are centred.
		_pivot = START_PIVOT.lerp((low + high) * 0.5, clampf(size / 2.5, 0.0, 1.0))
		distance = clampf(size * 1.7 + 2.8, START_VIEW.z, FARTHEST)
	# Take the short way round.
	_shown.x = yaw + wrapf(_shown.x - yaw, -PI, PI)
	_orbit = Vector3(yaw, pitch, distance)


func _shuffle() -> void:
	var scheme: Array = SCHEMES.pick_random()
	while Color(scheme[0]) == model.bp.colors[0]:
		scheme = SCHEMES.pick_random()
	var colors: Array[Color] = []
	for html: String in scheme:
		colors.append(Color(html))
	model.set_colors(colors)


func _open(design: RobotBlueprint) -> void:
	var saved := Garage.list().any(func(bp: RobotBlueprint) -> bool: return bp.name == design.name)
	_from_preset = not saved and BuilderModel.is_preset_name(design.name)
	model.open(design, design.name if saved else "")
	ui.show_name(design.name)
	_look(START_VIEW.x, START_VIEW.y)
	if (saved or _from_preset) and design.validate().is_empty():
		Settings.put("robot", design.name)


func _show_list() -> void:
	model.cancel_hold()
	ui.open_list(Garage.list(), Presets.all(), model.bp.name,
		func(bp: RobotBlueprint) -> void: _guard(func() -> void: _open(bp)),
		func(bp: RobotBlueprint) -> void:
			ui.ask("Delete %s?" % bp.name, "The saved robot is gone for good.", [["Delete", func() -> void:
				Garage.remove(bp.name)
				if model.saved_name == bp.name:
					model.forget_file()
					_show_state()
				_sound(&"remove")
				_show_list(), &"DangerButton"]]))


## Runs `action`, asking first when it would throw work away.
func _guard(action: Callable) -> void:
	model.cancel_hold()
	if not model.is_dirty():
		action.call()
		return
	ui.ask("Save %s first?" % model.bp.name, "This robot has changes that are not saved.", [
		["Discard", func() -> void:
			_abandoned = true
			action.call()
			# After New or Load the screen stays, and later edits count again.
			_abandoned = _leaving],
		["Save", func() -> void: _save(ui.current_name(), true, action), &"PrimaryButton"]])


func _save(robot_name: String, rename: bool, then := Callable()) -> void:
	var target := RobotBlueprint.clean_name(robot_name)
	var clash := BuilderModel.existing_save(target)
	if clash != "" and clash.to_lower() != model.saved_name.to_lower() and not BuilderModel.is_preset_name(target):
		ui.ask("Replace %s?" % clash, "Another saved robot already has this name.",
			[["Replace", func() -> void: _write(target, rename, then), &"DangerButton"]])
		return
	_write(target, rename, then)


func _write(target: String, rename: bool, then: Callable) -> void:
	var error := model.save(target, rename)
	if error != OK:
		_sound(&"error")
		ui.toast("Could not save: %s" % error_string(error), true)
		return
	_from_preset = false
	ui.show_name(model.bp.name)
	_show_state()
	_sound(&"ready")
	if model.bp.validate().is_empty():
		Settings.put("robot", model.bp.name)
		ui.toast("Saved as %s" % model.bp.name)
	else:
		ui.toast("Saved as %s, but it cannot fight yet" % model.bp.name)
	if then.is_valid():
		then.call()


func _test_drive() -> void:
	model.cancel_hold()
	var problems := model.bp.validate()
	if not problems.is_empty():
		_sound(&"error")
		ui.toast(problems[0], true)
		return
	if model.is_dirty() or model.saved_name == "" and not _from_preset:
		_save(ui.current_name(), true, _start_test)
	else:
		Settings.put("robot", model.bp.name)
		_start_test()


func _start_test() -> void:
	if Net.is_active():
		Net.leave()
	Net.start_solo()
	Net.add_bot(Presets.all()[0], 0)
	App.after_match = &"builder"
	Net.start_match()


func _leave() -> void:
	if not Net.is_active() or _back != &"lobby":
		_go_back()
		return
	var pick := Garage.selected()
	if model.bp.validate().is_empty() or _abandoned:
		Net.set_blueprint(pick)
		_go_back()
		return
	ui.ask("This robot cannot fight yet", "%s. You will take %s into the lobby instead." % [model.bp.validate()[0], pick.name],
		[["Leave", func() -> void:
			Net.set_blueprint(pick)
			_go_back(), &"PrimaryButton"]], "Keep building")


func _go_back() -> void:
	_leaving = true
	_sound(&"click")
	App.goto(_back)


func _on_session_ended(reason: String) -> void:
	if _back != &"lobby":
		return
	_back = &"menu"
	ui.show_session(true, "Back")
	ui.toast("The lobby closed: %s" % reason if reason != "" else "The lobby closed", true)


func _sound(sound: StringName) -> void:
	GameEvents.ui_sound.emit(sound)
