class_name HudBanner
extends HudWidget
## Countdown numbers, FIGHT, and the round and match results.

const FIGHT_TIME := 1.1
const OPEN_TIME := 0.25
## Within each second of the countdown.
const COUNT_POP := 0.2
const COUNT_FADE := 0.75

## Seconds since the state began.
var age := 0.0

var _state := -1
var _title := ""
var _subtitle := ""
var _color := UiTheme.TEXT


func show_state(state: int, restart: bool) -> void:
	_state = state
	if restart:
		age = 0.0
	if state != Match.State.ROUND_END and state != Match.State.MATCH_END:
		return
	var winners := hud.winners()
	var ids: Array[int] = winners.ids
	var me := hud.local_id()
	var playing := Net.players.has(me)
	var match_over := state == Match.State.MATCH_END
	var who := ""
	if ids.size() > 0:
		who = "Team %d" % (int(winners.team) + 1) if int(winners.team) >= 0 else hud.name_of(ids[0])
	elif str(hud.info().get("winner_name", "")) != "":
		who = hud.info()["winner_name"]
	if who == "":
		_title = "DRAW"
		_subtitle = "Nobody takes the match" if match_over else "Nobody takes the round"
		_color = UiTheme.MUTED
	elif ids.has(me):
		_title = "VICTORY" if match_over else "ROUND WON"
		_subtitle = "Your team wins the match" if match_over and ids.size() > 1 else \
			("You win the match" if match_over else ("Your team takes round %d" if ids.size() > 1 else "You take round %d") % _round())
		_color = UiTheme.GOOD
	else:
		_title = ("DEFEAT" if match_over else "ROUND LOST") if playing else ("MATCH OVER" if match_over else "ROUND OVER")
		_subtitle = "%s wins the match" % who if match_over else "%s takes round %d" % [who, _round()]
		_color = UiTheme.BAD if playing else UiTheme.ACCENT


func _round() -> int:
	return maxi(hud.game.round_number, 1) if hud.has_game() else 1


func _advance(delta: float) -> void:
	if not get_tree().paused:
		age += delta


func _refresh() -> void:
	if not hud.has_game():
		redraw_for([])
		return
	match _state:
		Match.State.LOADING:
			redraw_for([_state])
		Match.State.COUNTDOWN:
			var left := hud.game.time_left
			var since := float(ceili(left)) - left
			# The number stands still between popping up and fading out.
			redraw_for([_state, _round(), Net.config.get("rounds", 1), ceili(left),
				since if since < COUNT_POP or since > COUNT_FADE else COUNT_POP])
		Match.State.FIGHT:
			redraw_for([_state, age] if age < FIGHT_TIME else [])
		Match.State.ROUND_END, Match.State.MATCH_END:
			redraw_for([_state, minf(age, OPEN_TIME), _title, _subtitle, _color])
		_:
			redraw_for([])


func _draw() -> void:
	if look.is_empty():
		return
	match _state:
		Match.State.LOADING:
			draw_rect(Rect2(Vector2.ZERO, size), Color(UiTheme.BG, 0.85))
			label(size * 0.5, "GET READY", &"title", 60, UiTheme.TEXT, 0)
			label(size * 0.5 + Vector2(0, 40), "Waiting for all players to load", &"body", 20, UiTheme.MUTED, 0)
		Match.State.COUNTDOWN:
			_draw_countdown()
		Match.State.FIGHT:
			var fade := clampf((FIGHT_TIME - age) / 0.45, 0.0, 1.0)
			var grow := 1.0 + 0.7 * pow(1.0 - clampf(age / 0.14, 0.0, 1.0), 2.0) + age * 0.08
			_big("FIGHT!", size * Vector2(0.5, 0.36), 130.0, grow, Color(UiTheme.ACCENT, fade))
		Match.State.ROUND_END, Match.State.MATCH_END:
			_draw_result()


func _draw_countdown() -> void:
	var left := hud.game.time_left
	var target := int(Net.config.get("rounds", 1))
	label(Vector2(size.x * 0.5, size.y * 0.2), "ROUND %d" % _round(), &"title", 54, UiTheme.TEXT, 0, 12)
	label(Vector2(size.x * 0.5, size.y * 0.2 + 34), "First to %d" % target if target > 1 else "Winner takes all",
		&"bold", 20, UiTheme.MUTED, 0, 6)
	if left <= 0.0:
		return
	var number := ceili(left)
	var since := float(number) - left
	var grow := 1.0 + 0.8 * pow(1.0 - clampf(since / COUNT_POP, 0.0, 1.0), 2.0)
	var fade := 1.0 - clampf((since - COUNT_FADE) / (1.0 - COUNT_FADE), 0.0, 0.6)
	_big(str(number), size * Vector2(0.5, 0.42), 170.0, grow, Color(UiTheme.TEXT if number > 1 else UiTheme.ACCENT, fade))


## Drawn at one font size and scaled, so growing text does not fill the glyph cache.
func _big(text: String, center: Vector2, font_size: float, grow: float, color: Color) -> void:
	draw_set_transform(center, 0.0, Vector2.ONE * grow)
	label(Vector2(0, font_size * 0.36), text, &"title", roundi(font_size), color, 0, 22)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_result() -> void:
	var open := 1.0 - pow(1.0 - clampf(age / OPEN_TIME, 0.0, 1.0), 3.0)
	var middle := size.y * 0.17
	var half := 74.0 * open
	if _state == Match.State.MATCH_END:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.035, 0.05, 0.62 * open))
	draw_rect(Rect2(0, middle - half, size.x, half * 2.0), Color(0.045, 0.055, 0.075, 0.88))
	draw_rect(Rect2(0, middle - half, size.x, 3), _color)
	draw_rect(Rect2(0, middle + half - 3, size.x, 3), _color)
	if open < 0.6:
		return
	label(Vector2(size.x * 0.5, middle + 20), _title, &"title", 82, _color, 0)
	label(Vector2(size.x * 0.5, middle + 54), _subtitle, &"bold", 22, UiTheme.TEXT, 0, 0, size.x * 0.8)
