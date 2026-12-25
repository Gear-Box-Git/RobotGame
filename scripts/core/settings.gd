extends Node
## Autoload `Settings`: the player's local preferences and the input map.

signal changed

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"player_name": "",
	"robot": "",
	"volume_master": 0.8,
	"volume_sfx": 0.9,
	"volume_music": 0.5,
	"mouse_sensitivity": 1.0,
	"invert_y": false,
	"fullscreen": false,
	"shadows": true,
	## A level of Quality.
	"graphics": 1,
	"show_fps": false,
	## The controls were shown in a match and need no more introduction.
	"controls_seen": false,
	"last_ip": "",
}
## action -> list of keycodes (int) or "mouse:<button>".
const BINDINGS := {
	&"forward": [KEY_W, KEY_UP],
	&"back": [KEY_S, KEY_DOWN],
	&"left": [KEY_A, KEY_LEFT],
	&"right": [KEY_D, KEY_RIGHT],
	&"fire_primary": ["mouse:1"],
	&"fire_secondary": ["mouse:2", KEY_E],
	&"boost": [KEY_SHIFT],
	&"self_right": [KEY_R],
	&"scoreboard": [KEY_TAB],
	&"help": [KEY_H],
	&"pause": [KEY_ESCAPE],
}

var _values: Dictionary = DEFAULTS.duplicate()


func _enter_tree() -> void:
	for action: StringName in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for binding: Variant in BINDINGS[action]:
			if binding is String:
				var mouse := InputEventMouseButton.new()
				mouse.button_index = int((binding as String).get_slice(":", 1)) as MouseButton
				InputMap.action_add_event(action, mouse)
			else:
				var key := InputEventKey.new()
				key.physical_keycode = binding
				InputMap.action_add_event(action, key)
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key: String in DEFAULTS:
			var value: Variant = file.get_value("settings", key, DEFAULTS[key])
			if typeof(value) == typeof(DEFAULTS[key]):
				_values[key] = value
	if _values["player_name"] == "":
		_values["player_name"] = "Pilot%03d" % randi_range(1, 999)


func value(key: String) -> Variant:
	return _values[key]


func put(key: String, new_value: Variant) -> void:
	assert(DEFAULTS.has(key), "Unknown setting %s" % key)
	_values[key] = new_value
	var file := ConfigFile.new()
	for k: String in _values:
		file.set_value("settings", k, _values[k])
	file.save(PATH)
	changed.emit()
