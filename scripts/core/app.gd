extends Node
## Autoload `App`: screen switching. `App.args` carries parameters for the next screen.

const SCREENS := {
	&"menu": "res://scenes/menu.tscn",
	&"builder": "res://scenes/builder.tscn",
	&"lobby": "res://scenes/lobby.tscn",
	&"match": "res://scenes/match.tscn",
}

var args: Dictionary = {}
var current: StringName = &"menu"
## Where a solo match returns to instead of the lobby. Match clears it when leaving.
var after_match: StringName = &""


func goto(screen: StringName, new_args: Dictionary = {}) -> void:
	assert(SCREENS.has(screen), "Unknown screen %s" % screen)
	args = new_args
	current = screen
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(SCREENS[screen])
