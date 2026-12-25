class_name HudLoading
extends HudWidget
## Covers the screen until the match begins: which arena comes, how far this machine is, and then
## who everyone is still waiting for.

const MARGIN := 96.0
const FADE_TIME := 0.35
## Of the whole bar per second.
const FILL_SPEED := 2.5

var _shown := 0.0
var _bar: HudLayer
var _friends: HudLayer


func _ready() -> void:
	_bar = add_layer(_draw_bar)
	_friends = add_layer(_draw_friends)
	modulate.a = 0.0
	visible = false


func _advance(delta: float) -> void:
	if hud.state() == Match.State.LOADING:
		modulate.a = 1.0
		_shown = move_toward(_shown, _progress(), delta * FILL_SPEED)
	else:
		modulate.a = move_toward(modulate.a, 0.0, delta / FADE_TIME)
	visible = modulate.a > 0.0


func _refresh() -> void:
	if not hud.has_game() or hud.state() != Match.State.LOADING:
		# Fades out with the last picture.
		return
	redraw_for([size, Net.config.get("arena"), Net.config.get("mode"), Net.config.get("rounds")])
	_bar.redraw_for([size, snappedf(_shown, 0.002), status()])
	_friends.redraw_for([size, _friend_rows()])


func _progress() -> float:
	return hud.game.loader.progress if hud.has_game() and hud.game.loader != null else 0.0


## The line above the bar.
func status() -> String:
	var loader := hud.game.loader
	if loader == null or not loader.done:
		return loader.step if loader != null else ""
	var names := PackedStringArray()
	for id in hud.game.waiting_for():
		names.append(hud.name_of(id))
	if names.is_empty():
		return "Get ready"
	if names.size() > 2:
		return "Waiting for %d players to load" % names.size()
	return "Waiting for %s to load" % " and ".join(names)


## [[name, has loaded], ...] of the people in a LAN match. Only known once this machine has loaded.
func _friend_rows() -> Array:
	var loader := hud.game.loader
	if loader == null or not loader.done:
		return []
	var waiting := hud.game.waiting_for()
	var rows: Array = []
	for id: int in Net.players:
		if not Net.players[id].get("bot", false):
			rows.append([hud.name_of(id), not waiting.has(id)])
	return rows if rows.size() > 1 else []


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BG)
	# Two slanted bands, like the bars of the HUD.
	for band: Array in [[0.70, 0.20, UiTheme.PANEL], [0.68, 0.01, Color(UiTheme.ACCENT, 0.6)]]:
		var x: float = size.x * band[0]
		var width: float = size.x * band[1]
		var lean := size.y * 0.35
		draw_colored_polygon(PackedVector2Array([Vector2(x + lean * 0.5, 0), Vector2(x + lean * 0.5 + width, 0),
			Vector2(x - lean * 0.5 + width, size.y), Vector2(x - lean * 0.5, size.y)]), band[2])
	var arena := Arena.describe(StringName(str(Net.config.get("arena", ""))))
	var middle := size.y * 0.42
	var room := size.x - MARGIN * 2.0
	label(Vector2(MARGIN, middle - 92), "ENTERING", &"display", 22, UiTheme.ACCENT)
	label(Vector2(MARGIN, middle), str(arena.name).to_upper(), &"title", 92, UiTheme.TEXT, -1, 0, room)
	label(Vector2(MARGIN, middle + 48), arena.description, &"body", 24, UiTheme.TEXT, -1, 0, room)
	var rounds := int(Net.config.get("rounds", 1))
	label(Vector2(MARGIN, middle + 86), "%s  ·  %s" % ["Teams" if hud.is_teams() else "Free for all",
		"First to %d rounds" % rounds if rounds > 1 else "One round"], &"body", 20, UiTheme.MUTED)


func _draw_bar(on: HudLayer) -> void:
	var rect := Rect2(MARGIN, size.y - 104.0, size.x - MARGIN * 2.0, 14.0)
	on.label(rect.position - Vector2(0, 18), on.look[2], &"bold", 22, UiTheme.TEXT)
	on.label(Vector2(rect.end.x, rect.position.y - 18), "%d %%" % floori(float(on.look[1]) * 100.0 + 0.01),
		&"digits", 22, UiTheme.MUTED, 1)
	on.bar(rect, on.look[1], UiTheme.ACCENT)


func _draw_friends(on: HudLayer) -> void:
	var rows: Array = on.look[1]
	var at := Vector2(size.x - MARGIN, size.y - 170.0 - rows.size() * 34.0)
	for row: Array in rows:
		at.y += 34.0
		on.label(at, "READY" if row[1] else "LOADING", &"display", 18, UiTheme.GOOD if row[1] else UiTheme.MUTED, 1)
		on.label(at - Vector2(110, 0), row[0], &"bold", 22, UiTheme.TEXT, 1, 0, 420.0)
