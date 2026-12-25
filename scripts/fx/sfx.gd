extends Node
## Autoload `Sfx`: turns GameEvents into sound. Samples are synthesised on threads at first
## start and cached; a sound that is not ready yet is simply skipped.

const VOICES := 28
const UI_VOICES := 6
const LOOP_VOICES := 18
const MAX_SOURCES := 96
const HEARING := 110.0
const MUSIC_DB := -9.0
const CROSSFADE := 1.6

## Per sound: volume in dB, most copies at once, random pitch range, importance.
const MIX := {
	&"bullet": [-9.0, 7, 0.06, 1], &"pellet": [-3.0, 4, 0.06, 2], &"laser": [-7.0, 5, 0.05, 2],
	&"shell": [0.0, 4, 0.05, 4], &"rocket": [-3.0, 5, 0.07, 3],
	&"impact_light": [-13.0, 6, 0.14, 0], &"impact_medium": [-7.0, 5, 0.1, 1], &"impact_heavy": [-1.0, 4, 0.07, 4],
	&"impact_energy": [-10.0, 4, 0.1, 1], &"scrape": [-11.0, 3, 0.15, 1], &"thud": [-6.0, 4, 0.12, 1],
	&"explosion_small": [0.0, 5, 0.08, 5], &"explosion_large": [3.0, 3, 0.06, 7], &"robot_death": [4.0, 3, 0.04, 9],
	&"part_break": [-3.0, 5, 0.12, 4], &"flip": [-3.0, 4, 0.06, 3], &"swing": [-7.0, 4, 0.08, 2],
	&"shield_on": [-8.0, 3, 0.03, 3], &"shield_off": [-5.0, 3, 0.03, 4], &"shield_hit": [-9.0, 4, 0.1, 1],
	&"repair": [-13.0, 3, 0.03, 0], &"self_right": [-6.0, 3, 0.05, 3], &"clank": [-5.0, 4, 0.1, 2],
	&"steam": [-10.0, 3, 0.1, 1], &"zap": [-7.0, 4, 0.1, 2],
	&"click": [-9.0, 3, 0.02, 1], &"hover": [-16.0, 2, 0.03, 0], &"place": [-6.0, 3, 0.05, 2],
	&"remove": [-8.0, 3, 0.04, 2], &"error": [-10.0, 1, 0.0, 3], &"ready": [-6.0, 1, 0.0, 4],
	&"countdown": [-5.0, 1, 0.0, 6], &"fight": [-2.0, 1, 0.0, 8], &"round_end": [-5.0, 1, 0.0, 7],
	&"victory": [-3.0, 1, 0.0, 9], &"defeat": [-3.0, 1, 0.0, 9],
}
const LOOP_DB := {
	&"engine_loop": -15.0, &"hover_loop": -13.0, &"thruster_loop": -8.0, &"flame_loop": -6.0,
	&"rocket_loop": -9.0, &"saw_loop": -17.0, &"drum_loop": -10.0,
}
const ARENA_SOUNDS := {
	"boom explo mine barrel": &"explosion_small", "zap electric shock tesla spark arc": &"zap",
	"fire flame lava burn steam vent": &"steam", "saw blade grind shred": &"scrape", "warn alarm siren beep": &"countdown",
	"launch jump bounce flip": &"flip", "pickup heal repair": &"repair", "land fall thud ice_break": &"thud",
}


class Voice:
	extends RefCounted
	var player: Node
	var sound: StringName
	var priority := 0
	var started := 0.0


class LoopSource:
	extends RefCounted
	var sound: StringName
	## Untyped so a freed node can be tested for.
	var node: Variant
	var position := Vector3.ZERO
	var gain := 0.0
	var target := 0.0
	var pitch := 1.0
	## Time after which an unrefreshed source fades out. INF for steady ones.
	var until := INF
	var dying := false
	var voice := -1


class Motor:
	extends RefCounted
	var robot: Variant
	var key := 0
	var tools: Array[Node3D] = []
	var angles := PackedFloat32Array()
	var tool_sound: StringName
	var spin := 0.0
	var speed := 0.0
	var velocity := Vector3.ZERO
	var last_position := Vector3.INF


## False in headless runs, where rendering samples would be wasted work.
var enabled := DisplayServer.get_name() != "headless"

var _streams: Dictionary[StringName, AudioStreamWAV] = {}
var _world := Node.new()
var _voices: Array[Voice] = []
var _ui_voices: Array[Voice] = []
var _loop_players: Array[AudioStreamPlayer3D] = []
var _sources: Dictionary = {}
var _engines: Dictionary[int, Motor] = {}
var _last_played: Dictionary = {}
var _clock := 0.0
var _poll := 0.0
var _threads: Array[Thread] = []
var _composer := SfxMusic.new()
var _quitting := false
var _music: Array[AudioStreamPlayer] = []
var _music_level := PackedFloat32Array([0.0, 0.0])
var _music_active := 0
var _music_track: StringName
var _music_duck := 1.0
var _duck_until := 0.0
var _screen: StringName
var _battles := 0
var _match_state := -1
var _count := 0
var _local_robot: Variant
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_buses()
	_create_players()
	Settings.changed.connect(_apply_volumes)
	_apply_volumes()
	get_tree().node_added.connect(_on_node_added)
	GameEvents.shot.connect(_on_shot)
	GameEvents.projectile_spawned.connect(_on_projectile_spawned)
	GameEvents.projectile_ended.connect(_on_projectile_ended)
	GameEvents.weapon_action.connect(_on_weapon_action)
	GameEvents.hit.connect(_on_hit)
	GameEvents.parts_destroyed.connect(_on_parts_destroyed)
	GameEvents.robot_destroyed.connect(_on_robot_destroyed)
	GameEvents.explosion.connect(_on_explosion)
	GameEvents.arena_event.connect(_on_arena_event)
	GameEvents.match_state_changed.connect(_on_match_state_changed)
	GameEvents.local_robot_changed.connect(func(robot: Node3D) -> void: _local_robot = robot)
	GameEvents.ui_sound.connect(play_ui)
	if enabled:
		SfxBank.stamp()
		for job: Callable in [_load_sounds, _load_music]:
			var thread := Thread.new()
			thread.start(job, Thread.PRIORITY_LOW)
			_threads.append(thread)


func _exit_tree() -> void:
	_quitting = true
	_composer.cancelled = true
	for thread in _threads:
		thread.wait_to_finish()
	_threads.clear()
	silence()


## Stops every effect sound and loop, and the music until it is next updated.
func silence() -> void:
	for source: LoopSource in _sources.values():
		_release(source)
	_sources.clear()
	var players: Array[Node] = []
	players.append_array(_music)
	players.append_array(_loop_players)
	for voice in _voices + _ui_voices:
		players.append(voice.player)
	for player in players:
		player.call(&"stop")
		player.set(&"stream", null)


# Worker threads -------------------------------------------------------------

func _load_sounds() -> void:
	for id in SfxBank.NAMES:
		if _quitting:
			return
		_store.call_deferred(id, SfxBank.load_or_render(id))


func _load_music() -> void:
	for id in SfxMusic.TRACKS:
		var stream := SfxMusic.load_or_render(id, _composer)
		if _quitting or stream == null:
			return
		_store.call_deferred(id, stream)


func _store(id: StringName, stream: AudioStreamWAV) -> void:
	_streams[id] = stream


# Buses and players ------------------------------------------------------------

func _create_buses() -> void:
	for bus: Array in [[&"Sfx", &"Master"], [&"Music", &"Master"], [&"World", &"Sfx"]]:
		if AudioServer.get_bus_index(bus[0]) >= 0:
			continue
		var index := AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus[0])
		AudioServer.set_bus_send(index, bus[1])
		if bus[0] == &"World":
			var hall := AudioEffectReverb.new()
			hall.room_size = 0.55
			hall.damping = 0.6
			hall.hipass = 0.25
			hall.wet = 0.13
			AudioServer.add_bus_effect(index, hall)
		elif bus[0] == &"Music":
			# Combat pushes the music down a little instead of fighting it.
			var duck := AudioEffectCompressor.new()
			duck.sidechain = &"World"
			duck.threshold = -16.0
			duck.ratio = 2.5
			duck.attack_us = 2000.0
			duck.release_ms = 260.0
			AudioServer.add_bus_effect(index, duck)
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, limiter)


func _apply_volumes() -> void:
	for pair: Array in [[&"Master", "volume_master"], [&"Sfx", "volume_sfx"], [&"Music", "volume_music"]]:
		var level := clampf(Settings.value(pair[1]), 0.0, 1.0)
		var index := AudioServer.get_bus_index(pair[0])
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.0001)))
		AudioServer.set_bus_mute(index, level < 0.005)


func _create_players() -> void:
	_world.name = "World"
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	for i in VOICES:
		_voices.append(_make_voice(_make_player_3d()))
	for i in LOOP_VOICES:
		_loop_players.append(_make_player_3d())
	for i in UI_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = &"Sfx"
		add_child(player)
		_ui_voices.append(_make_voice(player))
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		add_child(player)
		_music.append(player)


func _make_player_3d() -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = &"World"
	player.unit_size = 14.0
	player.max_distance = HEARING
	player.max_db = 3.0
	player.panning_strength = 0.8
	player.attenuation_filter_cutoff_hz = 9000.0
	player.attenuation_filter_db = -14.0
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_world.add_child(player)
	return player


func _make_voice(player: Node) -> Voice:
	var voice := Voice.new()
	voice.player = player
	return voice


# Playing ----------------------------------------------------------------------

func play_ui(sound: StringName, db := 0.0, pitch := 1.0) -> void:
	var voice := _take_voice(_ui_voices, sound)
	if voice == null:
		return
	var player: AudioStreamPlayer = voice.player
	_start(player, sound, db, pitch)


func play_at(sound: StringName, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not pos.is_finite() or _listener().distance_squared_to(pos) > HEARING * HEARING:
		return
	var voice := _take_voice(_voices, sound)
	if voice == null:
		return
	var player: AudioStreamPlayer3D = voice.player
	player.position = pos
	_start(player, sound, db, pitch)


func _start(player: Node, sound: StringName, db: float, pitch: float) -> void:
	var mix: Array = MIX[sound]
	var spread: float = mix[2]
	player.set(&"stream", _streams[sound])
	player.set(&"volume_db", float(mix[0]) + db)
	player.set(&"pitch_scale", clampf(pitch * _rng.randf_range(1.0 - spread, 1.0 + spread), 0.25, 3.0))
	player.call(&"play")


## A free voice, or one stolen from the oldest copy of the same sound or from something
## no more important. Null if the sound is unknown, not ready or loses out.
func _take_voice(pool: Array[Voice], sound: StringName) -> Voice:
	if not _streams.has(sound) or not MIX.has(sound):
		return null
	var limit: int = MIX[sound][1]
	var priority: int = MIX[sound][3]
	var copies := 0
	var free: Voice = null
	var oldest_copy: Voice = null
	var weakest: Voice = null
	for voice in pool:
		if not voice.player.get(&"playing"):
			free = voice
			continue
		if voice.sound == sound:
			copies += 1
			if oldest_copy == null or voice.started < oldest_copy.started:
				oldest_copy = voice
		if voice.priority <= priority and (weakest == null or voice.priority < weakest.priority
				or (voice.priority == weakest.priority and voice.started < weakest.started)):
			weakest = voice
	var chosen := oldest_copy if copies >= limit else (free if free != null else weakest)
	if chosen != null:
		chosen.sound = sound
		chosen.priority = priority
		chosen.started = _clock
	return chosen


## True at most once per `gap` seconds for each key.
func _spaced(key: Variant, gap: float) -> bool:
	if _clock - float(_last_played.get(key, -INF)) < gap:
		return false
	if _last_played.size() > 512:
		_last_played.clear()
	_last_played[key] = _clock
	return true


func _listener() -> Vector3:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	return camera.global_position if camera != null else Vector3.ZERO


# Loops ------------------------------------------------------------------------

## Starts, updates or (level 0) fades a continuous sound. It follows `node` when given and
## ends by itself when that is freed, or `hold` seconds after the last call.
func set_loop(key: Variant, sound: StringName, node: Node3D, pos: Vector3, level: float, pitch := 1.0, hold := INF) -> void:
	var source: LoopSource = _sources.get(key)
	if source == null:
		if level <= 0.0 or _sources.size() >= MAX_SOURCES or not LOOP_DB.has(sound):
			return
		source = LoopSource.new()
		source.sound = sound
		_sources[key] = source
	if source.sound != sound:
		_release(source)
		source.sound = sound
	source.dying = false
	source.node = node
	source.position = pos
	source.target = level
	source.pitch = pitch
	source.until = _clock + hold


func stop_loop(key: Variant) -> void:
	var source: LoopSource = _sources.get(key)
	if source != null:
		source.dying = true


func active_loop_count() -> int:
	return _sources.size()


func playing_voice_count() -> int:
	var count := 0
	for voice in _voices:
		count += int(voice.player.get(&"playing"))
	for player in _loop_players:
		count += int(player.playing)
	return count


func _update_loops(delta: float, assign: bool) -> void:
	for key: Variant in _sources.keys():
		var source: LoopSource = _sources[key]
		if source.node != null:
			if is_instance_valid(source.node) and (source.node as Node3D).is_inside_tree():
				source.position = (source.node as Node3D).global_position
			else:
				source.node = null
				source.dying = true
		if source.dying or _clock > source.until:
			source.target = 0.0
			source.dying = true
		source.gain = move_toward(source.gain, source.target, delta * 6.0)
		if source.dying and source.gain <= 0.0:
			_release(source)
			_sources.erase(key)
	if assign:
		_assign_loops()
	for source: LoopSource in _sources.values():
		if source.voice < 0:
			continue
		var player := _loop_players[source.voice]
		player.position = source.position
		player.pitch_scale = clampf(source.pitch, 0.2, 3.0)
		player.volume_db = float(LOOP_DB[source.sound]) + linear_to_db(maxf(source.gain, 0.001))


## Gives the players to the sources that are loudest at the listener.
func _assign_loops() -> void:
	var ear := _listener()
	var wanted: Array[LoopSource] = []
	for source: LoopSource in _sources.values():
		if source.gain > 0.01 and _streams.has(source.sound) and ear.distance_to(source.position) < HEARING:
			wanted.append(source)
		else:
			_release(source)
	if wanted.size() > LOOP_VOICES:
		var loudness := func(s: LoopSource) -> float:
			return s.gain * db_to_linear(LOOP_DB[s.sound]) / (10.0 + ear.distance_to(s.position))
		wanted.sort_custom(func(a: LoopSource, b: LoopSource) -> bool: return loudness.call(a) > loudness.call(b))
		for i in range(LOOP_VOICES, wanted.size()):
			_release(wanted[i])
		wanted.resize(LOOP_VOICES)
	var used := PackedByteArray()
	used.resize(LOOP_VOICES)
	for source in wanted:
		if source.voice >= 0:
			used[source.voice] = 1
	for source in wanted:
		if source.voice >= 0:
			continue
		source.voice = used.find(0)
		used[source.voice] = 1
		var player := _loop_players[source.voice]
		player.stream = _streams[source.sound]
		player.position = source.position
		player.volume_db = -60.0
		# A random start keeps equal engines from droning in phase.
		player.play(_rng.randf() * player.stream.get_length())


func _release(source: LoopSource) -> void:
	if source.voice >= 0:
		_loop_players[source.voice].stop()
		source.voice = -1


# Engines ----------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is Robot:
		attach_engine(node as Robot)


## Gives a robot its motor, saw and drum sounds until it dies or is freed. Safe to repeat;
## robots entering the tree are attached automatically.
func attach_engine(robot: Robot) -> void:
	if robot == null or _engines.has(robot.get_instance_id()):
		return
	var engine := Motor.new()
	engine.robot = robot
	engine.key = robot.get_instance_id()
	for part in robot.parts:
		var kind := part.def.kind()
		if (kind == &"saw" or kind == &"drum") and part.visual != null:
			var spinner := part.visual.find_child("Spin", true, false) as Node3D
			engine.tools.append(spinner if spinner != null else part.visual)
			engine.angles.append(0.0)
			if engine.tool_sound != &"drum_loop":
				engine.tool_sound = StringName(kind + "_loop")
	_engines[engine.key] = engine


func _update_engines(delta: float) -> void:
	for key: int in _engines.keys():
		var engine := _engines[key]
		if not is_instance_valid(engine.robot):
			_engines.erase(key)
			continue
		var robot: Robot = engine.robot
		if not robot.is_inside_tree() or not robot.alive:
			stop_loop([key, 0])
			stop_loop([key, 1])
			continue
		var pos := robot.global_position
		var hover := 0
		var ground := 0
		for part in robot.parts:
			if part.alive and part.def.category == PartDef.Category.MOBILITY:
				if part.def.kind() == &"hover":
					hover += 1
				elif part.def.kind() != &"thruster":
					ground += 1
		# Puppets have no body velocity, so measure the movement as well.
		var velocity := robot.linear_velocity
		if engine.last_position.is_finite() and velocity.length_squared() < 0.01:
			velocity = (pos - engine.last_position) / delta
		var jumped := engine.last_position.distance_to(pos) > 8.0
		if not jumped and engine.last_position.is_finite():
			var jolt := (velocity - engine.velocity).length()
			if jolt > 5.5 and _spaced([key, &"thud"], 0.35):
				play_at(&"thud", pos, clampf(jolt - 14.0, -9.0, 3.0), 1.15 - minf(robot.mass / 2500.0, 0.4))
			engine.speed = lerpf(engine.speed, velocity.length(), 0.35)
		engine.velocity = Vector3.ZERO if jumped else velocity
		engine.last_position = pos
		if hover + ground > 0:
			var effort := maxf(absf(robot.input.throttle), absf(robot.input.steer) * 0.6)
			var level := 0.42 + minf(engine.speed / 14.0, 1.0) * 0.4 + effort * 0.25
			var size := clampf(robot.mass / 1000.0, 0.0, 1.0)
			var pitch := (1.12 - size * 0.35) * (0.72 + minf(engine.speed / 17.0, 1.3) * 0.85 + effort * 0.12)
			set_loop([key, 0], &"hover_loop" if hover > ground else &"engine_loop", robot, pos, level, pitch)
		else:
			stop_loop([key, 0])
		_update_tools(engine, delta)


## Saw and drum sound follows how fast the model really turns, which every machine sees.
func _update_tools(engine: Motor, delta: float) -> void:
	var fastest := 0.0
	var turning: Node3D = null
	for i in engine.tools.size():
		var tool: Variant = engine.tools[i]
		if not is_instance_valid(tool) or not (tool as Node3D).is_visible_in_tree():
			continue
		var node: Node3D = tool
		var angle := node.rotation.x + node.rotation.y
		var rate := absf(angle_difference(engine.angles[i], angle)) / delta
		engine.angles[i] = angle
		if rate > fastest or turning == null:
			fastest = rate
			turning = node
	if turning == null:
		stop_loop([engine.key, 1])
		return
	engine.spin = lerpf(engine.spin, 1.0 if fastest > 1.0 else 0.0, 0.12 if engine.tool_sound == &"drum_loop" else 0.4)
	if engine.spin > 0.05:
		set_loop([engine.key, 1], engine.tool_sound, turning, turning.global_position, engine.spin, 0.55 + engine.spin * 0.5)
	else:
		stop_loop([engine.key, 1])


# Frame ------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_poll += delta
	var tick := _poll >= 0.1
	if tick:
		if not get_tree().paused:
			_update_engines(_poll)
		_poll = 0.0
	_update_loops(delta, tick)
	_update_countdown()
	if App.current != _screen:
		_change_screen(App.current)
	_update_music(delta)


func _change_screen(screen: StringName) -> void:
	_screen = screen
	_match_state = -1
	_duck_until = 0.0
	for source: LoopSource in _sources.values():
		source.dying = true
	if screen == &"match":
		_music_track = &"battle" if _battles % 2 == 0 else &"battle_alt"
		_battles += 1
	else:
		_music_track = &"calm"


func _update_music(delta: float) -> void:
	var stream: AudioStreamWAV = _streams.get(_music_track)
	if stream != null and _music[_music_active].stream != stream:
		_music_active = 1 - _music_active
		_music[_music_active].stream = stream
		_music_level[_music_active] = 0.0
		_music[_music_active].play()
	_music_duck = move_toward(_music_duck, 0.3 if _clock < _duck_until else 1.0, delta * 1.5)
	for i in 2:
		_music_level[i] = move_toward(_music_level[i], 1.0 if i == _music_active and stream != null else 0.0, delta / CROSSFADE)
		var player := _music[i]
		if _music_level[i] <= 0.0 and i != _music_active:
			if player.playing:
				player.stop()
				player.stream = null
			continue
		# Sine law: the two tracks add up to steady power while they cross.
		player.volume_db = MUSIC_DB + linear_to_db(maxf(sin(_music_level[i] * PI / 2.0) * _music_duck, 0.0005))


func _update_countdown() -> void:
	if _match_state != Match.State.COUNTDOWN:
		return
	var game := get_tree().current_scene as Match
	if game == null:
		return
	var left := ceili(game.time_left)
	if left < _count and left >= 1 and left <= 3:
		play_ui(&"countdown")
	_count = left


# Events -----------------------------------------------------------------------

func _on_match_state_changed(state: int, info: Dictionary) -> void:
	var repeated := state == _match_state
	_match_state = state
	if repeated:
		return
	match state:
		Match.State.COUNTDOWN:
			_count = 99
		Match.State.FIGHT:
			play_ui(&"fight")
			_duck_until = _clock + 0.9
		Match.State.ROUND_END:
			play_ui(&"round_end")
			_duck_until = _clock + 1.6
		Match.State.MATCH_END:
			play_ui([&"defeat", &"victory", &"round_end"][local_result(info)])
			_duck_until = _clock + 4.5


## 1 if the match info says the local player won, 0 if not, 2 if it does not say.
func local_result(info: Dictionary) -> int:
	var id := Net.local_id() if Net.multiplayer.has_multiplayer_peer() else 1
	var team := -1
	if Net.players.has(id):
		team = Net.players[id].get("team", -1)
	if is_instance_valid(_local_robot):
		id = (_local_robot as Robot).robot_id
		team = (_local_robot as Robot).team
	for key: Variant in info:
		var text := str(key)
		var value: Variant = info[key]
		if text in ["won", "victory"] and value is bool:
			return int(value)
		if not (text.contains("winner") or text.contains("winning")):
			continue
		var mine := team if text.contains("team") or (Net.config.get("mode") == "teams" and not text.contains("id")) else id
		if value is int or value is float:
			return int(int(value) == mine)
		if value is Array or value is PackedInt32Array:
			return int(value.has(id))
	return 2


## Weapons that share the recording of another one: sound, volume in dB, pitch.
const BORROWED := {&"plasma": [&"laser", -3.0, 0.7], &"mortar": [&"shell", 0.0, 0.75], &"mine": [&"rocket", -5.0, 1.5],
	&"rail": [&"shell", 1.0, 1.45], &"arc": [&"zap", 0.0, 1.0]}


func _play_weapon(fx: StringName, fallback: StringName, pos: Vector3) -> void:
	if BORROWED.has(fx):
		play_at(BORROWED[fx][0], pos, BORROWED[fx][1], BORROWED[fx][2])
	else:
		play_at(fx if MIX.has(fx) else fallback, pos)


func _on_shot(robot_id: int, part_index: int, fx: StringName, from: Vector3, _to: Vector3) -> void:
	var key := [robot_id, part_index]
	if fx == &"flame":
		set_loop([robot_id, part_index, fx], &"flame_loop", null, from, 1.0, 1.0, 0.22)
	elif _spaced(key, 0.045):
		_play_weapon(fx, &"bullet", from)


func _on_projectile_spawned(proj_id: int, _owner_id: int, fx: StringName, pos: Vector3, _vel: Vector3) -> void:
	_play_weapon(fx, &"shell", pos)
	if fx == &"rocket":
		set_loop([proj_id, fx], &"rocket_loop", null, pos, 1.0, 1.0, 8.0)


## Fx follows projectiles anyway, and passes their position on for the rocket's hiss.
func move_projectile(proj_id: int, pos: Vector3) -> void:
	var source: LoopSource = _sources.get([proj_id, &"rocket"])
	if source != null:
		source.position = pos


func _on_projectile_ended(proj_id: int, _pos: Vector3, _normal: Vector3) -> void:
	stop_loop([proj_id, &"rocket"])


func set_thruster(key: int, node: Node3D, active: bool) -> void:
	if active:
		set_loop([key, &"thruster"], &"thruster_loop", node, node.global_position, 1.0)
	else:
		stop_loop([key, &"thruster"])


func _on_weapon_action(robot_id: int, part_index: int, action: StringName) -> void:
	var sound: StringName = {&"flip": &"flip", &"swing": &"swing", &"shield_on": &"shield_on",
		&"shield_off": &"shield_off", &"repair": &"repair", &"self_right": &"self_right"}.get(action, &"")
	if sound != &"" and _spaced([robot_id, action], 1.4 if action == &"repair" else 0.1):
		var pos := Fx.part_position(robot_id, part_index)
		if pos.is_finite():
			play_at(sound, pos)


func _on_hit(target_id: int, _part_index: int, amount: float, pos: Vector3, source_id: int) -> void:
	var robot := Fx.robot(target_id)
	var boost := 3.0 if robot != null and robot == _local_robot else 0.0
	if robot != null and robot.shield > 0.0:
		if _spaced([target_id, &"shield_hit"], 0.07):
			play_at(&"shield_hit", pos, boost + clampf(amount * 0.15 - 3.0, -3.0, 4.0))
	elif amount < 3.0:
		# Contact weapons and hazards do a little damage every tick.
		if _spaced([target_id, &"scrape"], 0.16):
			play_at(&"scrape", pos, boost)
	elif amount < 10.0:
		if not _flaming(source_id) and _spaced([target_id, &"light"], 0.045):
			play_at(&"impact_light", pos, boost)
	elif amount < 24.0:
		if _spaced([target_id, &"medium"], 0.05):
			play_at(&"impact_medium", pos, boost)
	elif _spaced([target_id, &"heavy"], 0.09):
		play_at(&"impact_heavy", pos, boost + clampf((amount - 60.0) * 0.06, -3.0, 3.0))


## Fire burns without the ping of metal being struck.
func _flaming(robot_id: int) -> bool:
	for key: Variant in _sources:
		if key is Array and (key as Array).size() == 3 and key[0] == robot_id and key[2] == &"flame":
			return true
	return false


func _on_parts_destroyed(robot_id: int, indices: PackedInt32Array, _source_id: int) -> void:
	if indices.is_empty() or not _spaced([robot_id, &"break"], 0.06):
		return
	var pos := Fx.part_position(robot_id, indices[0])
	if pos.is_finite():
		play_at(&"part_break", pos, minf(indices.size() * 0.8 - 1.0, 4.0), 1.1 - minf(indices.size() * 0.03, 0.25))


func _on_robot_destroyed(_robot_id: int, _killer_id: int, pos: Vector3) -> void:
	play_at(&"robot_death", pos)


func _on_explosion(pos: Vector3, radius: float, _fx: StringName) -> void:
	if radius >= 3.4:
		play_at(&"explosion_large", pos, 0.0, clampf(1.25 - radius * 0.05, 0.7, 1.1))
	else:
		play_at(&"explosion_small", pos, clampf(radius - 2.5, -4.0, 1.0), clampf(1.35 - radius * 0.14, 0.8, 1.3))


func _on_arena_event(event_name: StringName, pos: Vector3) -> void:
	if not _spaced(event_name, 0.05):
		return
	for words: String in ARENA_SOUNDS:
		for word in words.split(" "):
			if String(event_name).containsn(word):
				play_at(ARENA_SOUNDS[words], pos)
				return
	play_at(&"clank", pos)
