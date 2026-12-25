extends Node
## Plays one bot match with the HUD on screen and reports what each piece of the HUD costs a frame
## in microseconds: deciding what to show plus drawing it.
##
##   godot --headless --fixed-fps 60 --path . res://tools/hud/hud_cost.tscn -- [--name=value ...]
##
##   seconds  of fighting to measure (40)    robots   how many (8)
##   mode     ffa or teams (ffa)             robot    preset the player drives (0)

const DEFAULTS := {seconds = 40, robots = 8, mode = "ffa", robot = 0}

var _options: Dictionary = DEFAULTS.duplicate()
var _hud: Hud
var _spent: Dictionary[String, int] = {}
var _drawn: Dictionary[String, int] = {}
var _frames := 0
var _mark := 0


func _ready() -> void:
	set_process(false)
	process_priority = 2000
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		if pair.size() != 2 or not DEFAULTS.has(pair[0]):
			printerr("Unknown option ", arg)
			get_tree().quit(2)
			return
		_options[pair[0]] = type_convert(pair[1], typeof(DEFAULTS[pair[0]]))
	seed(1)
	reparent.call_deferred(get_tree().root)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = null
	await _play()
	_report()
	get_tree().quit()


func _play() -> void:
	var presets := Presets.all()
	Settings.put("robot", presets[int(_options.robot) % presets.size()].name)
	Net.start_solo()
	for pair: Array in [["arena", &"foundry"], ["mode", _options.mode], ["rounds", 3], ["time", 180]]:
		Net.set_config(pair[0], pair[1])
	for i in int(_options.robots) - 1:
		Net.add_bot(presets[(i + 1) % presets.size()], 2)
	Net.start_match()
	while not get_tree().current_scene is Match:
		await get_tree().process_frame
	var game := get_tree().current_scene as Match
	_hud = game.hud
	for widget in _widgets():
		widget.set_process(false)
		for item: CanvasItem in [widget] + widget.get_children():
			_count(widget, item)
		widget.child_entered_tree.connect(func(item: Node) -> void: _count(widget, item))
	set_process(true)
	while _frames < int(_options.seconds) * 60 and game.state != Match.State.MATCH_END:
		await get_tree().process_frame
		_drive(game.local_robot)
	set_process(false)


## Counts how often a widget or one of its layers is drawn.
func _count(widget: HudWidget, item: Node) -> void:
	(item as CanvasItem).draw.connect(func() -> void:
		_drawn[_name_of(widget)] = _drawn.get(_name_of(widget), 0) + 1)


## A brain in the player's seat, so that weapons, energy and speed all move.
func _drive(robot: Robot) -> void:
	if robot != null and robot.alive and not robot.has_node(^"Brain"):
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.difficulty = BotBrain.Difficulty.HARD
		brain.robot = robot
		robot.add_child(brain)


func _widgets() -> Array[HudWidget]:
	var out: Array[HudWidget] = []
	for child in _hud._root.get_children():
		if child is HudWidget:
			out.append(child)
	return out


static func _name_of(widget: HudWidget) -> String:
	return (widget.get_script() as Script).get_global_name()


## Redraws are deferred, so a deferred mark on either side of a widget's own encloses its drawing.
func _process(delta: float) -> void:
	if _hud.state() == Match.State.FIGHT:
		_frames += 1
	for widget in _widgets():
		_begin.call_deferred()
		var start := Time.get_ticks_usec()
		widget._process(delta)
		_add(widget, Time.get_ticks_usec() - start)
		_end.call_deferred(widget)


func _begin() -> void:
	_mark = Time.get_ticks_usec()


func _end(widget: HudWidget) -> void:
	_add(widget, Time.get_ticks_usec() - _mark)


func _add(widget: HudWidget, spent: int) -> void:
	if _hud.state() == Match.State.FIGHT:
		_spent[_name_of(widget)] = _spent.get(_name_of(widget), 0) + spent


func _report() -> void:
	var total := 0
	var names := _spent.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return _spent[a] > _spent[b])
	for title: String in names:
		total += _spent[title]
		print("%-14s %7.1f us, drawn %5d times" % [title, float(_spent[title]) / _frames, _drawn.get(title, 0)])
	print("%-14s %7.1f us a frame over %d frames of fighting" % ["Total", float(total) / _frames, _frames])
