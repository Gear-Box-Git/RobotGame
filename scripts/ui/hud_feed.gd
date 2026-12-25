class_name HudFeed
extends HudWidget
## Top right: who destroyed whom.

const LIFE := 7.0
const SLIDE_TIME := 0.18
const FADE_TIME := 0.6
const MAX_LINES := 5
const ROW_HEIGHT := 34.0

## [{killer: String, victim: String, killer_color, victim_color, mine: bool, age: float}]
var lines: Array[Dictionary] = []

var _count := 0


func _ready() -> void:
	GameEvents.robot_destroyed.connect(_on_robot_destroyed)


func reset() -> void:
	lines.clear()


func _advance(delta: float) -> void:
	if lines.is_empty():
		return
	for line in lines:
		line.age += delta
	lines = lines.filter(func(line: Dictionary) -> bool: return line.age < LIFE)


func _on_robot_destroyed(robot_id: int, killer_id: int, _pos: Vector3) -> void:
	var by_someone := killer_id != 0 and killer_id != robot_id
	var me := hud.local_id()
	_count += 1
	# Names are stored now, because the player may leave while the line is on screen.
	lines.append({
		killer = hud.name_of(killer_id) if by_someone else "",
		victim = hud.name_of(robot_id),
		killer_color = hud.color_of(killer_id) if by_someone else UiTheme.MUTED,
		victim_color = hud.color_of(robot_id),
		mine = robot_id == me or killer_id == me,
		age = 0.0,
	})
	if lines.size() > MAX_LINES:
		lines.pop_front()


func _refresh() -> void:
	# The result banner covers this corner.
	if lines.is_empty() or hud.state() == Match.State.ROUND_END:
		redraw_for([])
		return
	var now := [_count]
	for line in lines:
		# Lines stand still between sliding in and fading out.
		now.append(line.age if line.age < SLIDE_TIME or line.age > LIFE - FADE_TIME else SLIDE_TIME)
	redraw_for(now)


func _draw() -> void:
	if look.is_empty():
		return
	var y := EDGE
	for line in lines:
		var fade := clampf((LIFE - line.age) / FADE_TIME, 0.0, 1.0)
		var slide := 40.0 * pow(1.0 - clampf(line.age / SLIDE_TIME, 0.0, 1.0), 2.0)
		var killer := fit(line.killer, &"bold", 17, 215.0)
		var victim := fit(line.victim, &"bold", 17, 215.0)
		var arena := killer == ""
		if arena:
			killer = "Wrecked:"
		var killer_width := text_width(killer, &"bold", 17)
		var victim_width := text_width(victim, &"bold", 17)
		var icon := 10.0 if arena else 46.0
		var width := killer_width + victim_width + icon + 28.0
		var left := size.x - EDGE - width + slide
		plate(Rect2(left, y, width, ROW_HEIGHT - 5.0), Color(BACKING, BACKING.a * fade), 8.0)
		if line.mine:
			draw_rect(Rect2(left + width - 3.0, y, 3.0, ROW_HEIGHT - 13.0), Color(UiTheme.ACCENT, fade))
		var base := y + 21.0
		label(Vector2(left + 14.0, base), killer, &"bold", 17, Color(line.killer_color, fade))
		if not arena:
			var x := left + 14.0 + killer_width + 11.0
			for i in 3:
				draw_polyline(PackedVector2Array([Vector2(x + i * 8, y + 9), Vector2(x + 5 + i * 8, y + 14.5),
					Vector2(x + i * 8, y + 20)]), Color(UiTheme.TEXT, fade * (0.4 + i * 0.3)), 2.5)
		label(Vector2(left + width - 14.0, base), victim, &"bold", 17, Color(line.victim_color, fade), 1)
		y += ROW_HEIGHT
