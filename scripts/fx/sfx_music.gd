class_name SfxMusic
extends RefCounted
## Composes the music loops. Notes are rendered once each and mixed into a circular
## buffer, so tails that pass the end land at the start and the loop has no seam.

const TRACKS: Array[StringName] = [&"calm", &"battle", &"battle_alt"]
const B := SfxSynth.Filter.BAND
const H := SfxSynth.Filter.HIGH
const L := SfxSynth.Filter.LOW

## Set from another thread to abandon a render.
var cancelled := false

var _left := PackedFloat32Array()
var _right := PackedFloat32Array()
## Everything the kick pushes down: pads, bass, guitars.
var _duck_left := PackedFloat32Array()
var _duck_right := PackedFloat32Array()
var _step := 0.0
var _notes: Dictionary[String, PackedFloat32Array] = {}
var _kicks: Array[float] = []


## 16-bit stereo samples, or empty if cancelled.
func render(id: StringName) -> PackedByteArray:
	match id:
		&"calm":
			_calm()
		&"battle":
			_battle()
		&"battle_alt":
			_battle_alt()
	return PackedByteArray() if cancelled else SfxSynth.encode(_left, _right, true)


static func load_or_render(id: StringName, composer: SfxMusic) -> AudioStreamWAV:
	var key := StringName("music_" + id)
	var pcm := SfxBank.cache_read(key)
	if pcm.is_empty():
		pcm = composer.render(id)
		if pcm.is_empty():
			return null
		SfxBank.cache_write(key, pcm)
	return SfxSynth.stream(pcm, true, true)


func _begin(bpm: float, bars: int) -> void:
	_step = 60.0 / bpm / 4.0 * SfxSynth.RATE
	var size := int(round(_step * bars * 16))
	for buf: PackedFloat32Array in [_left, _right, _duck_left, _duck_right]:
		buf.resize(size)


## pan -1..1. Step counts sixteenths from the start and may be fractional.
func _put(note: PackedFloat32Array, step: float, gain: float, pan := 0.0, ducked := false) -> void:
	if cancelled:
		return
	var a := _duck_left if ducked else _left
	var b := _duck_right if ducked else _right
	var gl := gain * cos((pan + 1.0) * PI / 4.0)
	var gr := gain * sin((pan + 1.0) * PI / 4.0)
	var size := a.size()
	var at := posmod(int(step * _step), size)
	for x in note:
		a[at] += x * gl
		b[at] += x * gr
		at += 1
		if at == size:
			at = 0


func _put_echo(note: PackedFloat32Array, step: float, gain: float, pan: float, every: float, level: float) -> void:
	_put(note, step, gain, pan)
	_put(note, step + every, gain * level, -0.6)
	_put(note, step + every * 2.0, gain * level * level, 0.6)


## Mixes the ducked group in, then levels the whole to `rms` through soft saturation.
func _master(duck: float, rms: float) -> void:
	if cancelled:
		return
	var size := _left.size()
	var env := PackedFloat32Array()
	env.resize(size)
	env.fill(1.0)
	var span := int(_step * 3.2)
	for kick in _kicks:
		var at := posmod(int(kick * _step), size)
		for i in span:
			var t := float(i) / span
			env[at] = minf(env[at], 1.0 - duck * (1.0 - t) * (1.0 - t))
			at += 1
			if at == size:
				at = 0
	var power := 0.0
	for i in size:
		var e := env[i]
		var l := _left[i] + _duck_left[i] * e
		var r := _right[i] + _duck_right[i] * e
		_left[i] = l
		_right[i] = r
		power += l * l + r * r
	var scale := rms / sqrt(power / (2.0 * size))
	var left := _left
	var right := _right
	for i in size:
		left[i] = tanh(left[i] * scale) * 0.9
		right[i] = tanh(right[i] * scale) * 0.9


## "note/length" tokens in sixteenths; "-" rests.
static func _parse(text: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var at := 0.0
	for token in text.split(" ", false):
		var length := token.get_slice("/", 1).to_float()
		if not token.begins_with("-"):
			out.append(Vector3(at, length, token.to_float()))
		at += length
	return out


func _note(kind: String, midi: float, steps := 1.0) -> PackedFloat32Array:
	var key := "%s %s %s" % [kind, midi, steps]
	if _notes.has(key):
		return _notes[key]
	if cancelled:
		return PackedFloat32Array()
	var f := SfxSynth.midi(midi)
	var t := steps * _step / SfxSynth.RATE
	var s: SfxSynth
	match kind:
		"kick":
			s = SfxSynth.new(0.36, 1).tone(0, 0.32, 1.3, 190, 47, 0.06).noise(0, 0.012, 0.6, B, 3500, 1800).drive(1.7).finish(1.0)
		"soft_kick":
			s = SfxSynth.new(0.4, 1).tone(0, 0.36, 1.0, 110, 45, 0.05, 0.002).noise(0, 0.01, 0.1, B, 1800, 900).finish(1.0)
		"snare":
			s = SfxSynth.new(0.34, 2).noise(0, 0.2, 1.0, B, 2600, 1700, 0.6).noise(0, 0.24, 0.5, H, 4500, 3500) \
				.tone(0, 0.11, 1.1, 290, 178, 0.03).drive(1.8).finish(1.0)
		"clap":
			s = SfxSynth.new(0.3, 3)
			for k in 4:
				s.noise(k * 0.011, 0.02 if k < 3 else 0.2, 0.9, B, 1700, 1400, 1.1)
			s.drive(1.4).finish(1.0)
		"rim":
			s = SfxSynth.new(0.12, 4).tone(0, 0.05, 0.8, 820, 780, 0.02).tone(0, 0.035, 0.5, 1730, 1700, 0.02).noise(0, 0.05, 0.4, B, 3000, 2200).finish(1.0)
		"hat":
			s = SfxSynth.new(0.08, 5).noise(0, 0.055, 1.0, H, 7200, 7800).finish(1.0)
		"open_hat":
			s = SfxSynth.new(0.3, 6).noise(0, 0.26, 1.0, H, 6500, 7000).finish(1.0)
		"shaker":
			s = SfxSynth.new(0.12, 7).noise(0, 0.08, 1.0, B, 6500, 5800, 1.0, 0.018).finish(1.0)
		"crash":
			s = SfxSynth.new(2.0, 8).noise(0, 1.7, 1.0, H, 5200, 4200).noise(0, 1.0, 0.5, B, 3300, 2700, 1.4) \
				.metal(0, 0.9, 0.12, [3127, 4211, 5333, 6787]).finish(1.0, 0.3)
		"tom":
			s = SfxSynth.new(0.4, 9).tone(0, 0.34, 1.2, f * 1.8, f, 0.05).noise(0, 0.04, 0.4, B, 1800, 900).drive(1.5).finish(1.0)
		"riser":
			s = SfxSynth.new(t, 10)
			var parts := 24
			for k in parts:
				var x := float(k) / parts
				s.noise(x * t, t / parts * 2.4, 0.08 + x * x, B, 500.0 + 5000.0 * x * x, 600.0 + 5400.0 * x * x, 1.4, t / parts)
			s.finish(1.0)
		"bass":
			s = SfxSynth.new(t + 0.03).saw(0, t, 0.55, f, 1900, 260, 0.16, 0.003, 0.02, 0.0, 0.0, 1.1) \
				.saw(0, t, 0.35, f, 1200, 220, 0.12, 0.003, 0.02, 0.5, 0.004).tone(0, t * 2.5, 0.75, f, f).drive(1.5).finish(0.9)
		"reese":
			s = SfxSynth.new(t + 0.03)
			for d: float in [-0.007, 0.006, 0.0]:
				s.saw(0, t, 0.4, f, 2600, 420, 0.22, 0.003, 0.025, 0.0, d, 1.3)
			s.tone(0, t * 3.0, 0.7, f * 0.5, f * 0.5).drive(1.8).finish(0.9)
		"round_bass":
			s = SfxSynth.new(t + 0.1).tone(0, maxf(t * 1.6, 0.4), 1.0, f, f, 0.1, 0.006, 1.0, 0.9, 0.25).tone(0, 0.5, 0.18, f * 2.0, f * 2.0).high_pass(25).finish(0.9, 0.08)
		"chug":
			s = SfxSynth.new(minf(t, 0.17), 11 + int(midi))
			for n: Array in [[0.0, 1.0], [7.02, 0.8], [12.0, 0.6]]:
				s.string(0, 1.0, n[1], SfxSynth.midi(midi + n[0]), 0.72, 0.962)
			s.drive(7.0).high_pass(95).low_pass(5200).finish(0.8, 0.03)
		"power":
			s = SfxSynth.new(t + 0.06, 21 + int(midi))
			for n: Array in [[0.0, 1.0], [7.02, 0.9], [12.0, 0.7], [0.07, 0.6]]:
				s.string(0, t + 0.06, n[1], SfxSynth.midi(midi + n[0]), 0.4, 0.9992)
			s.drive(9.0).high_pass(95).low_pass(4600).finish(0.8, 0.06)
		"lead":
			s = SfxSynth.new(t + 0.05)
			for d: float in [-0.004, 0.004]:
				s.saw(0, t + 0.04, 0.5, f, 6800, 3600, 0.3, 0.006, 0.05, 0.0, d, 1.0, 0.006)
			s.saw(0, t + 0.04, 0.35, f * 0.5, 3000, 1500, 0.3, 0.006, 0.05, 0.35).drive(1.5).finish(0.8)
		"arp":
			s = SfxSynth.new(0.34).saw(0, 0.3, 0.8, f, 6000, 420, 0.13, 0.002, 0.06, 0.5, 0.0, 1.8).saw(0, 0.3, 0.5, f, 3800, 420, 0.13, 0.002, 0.06, 0.0, 0.006, 1.4).finish(0.8)
		"bell":
			s = SfxSynth.new(1.7).tone(0, 1.5, 0.7, f, f, 0.1, 0.003, 3.0, 1.1, 0.35).tone(0, 1.1, 0.25, f * 2.0, f * 2.0, 0.1, 0.004).finish(0.8, 0.2)
		"pluck":
			s = SfxSynth.new(1.5, int(midi)).string(0, 1.5, 1.0, f, 0.5, 0.9975).low_pass(3800).finish(0.8, 0.2)
		"pad":
			s = SfxSynth.new(t + 0.9)
			for d: float in [-0.005, 0.0045]:
				s.saw(0, t + 0.9, 0.5, f, 450, 1150, 1.4, 0.7, 0.9, 0.0, d, 0.7, 0.001)
			s.finish(0.7)
	_notes[key] = s.out
	return s.out


func _chord(kind: String, step: float, steps: float, notes: Array, gain: float, ducked := true) -> void:
	for i in notes.size():
		_put(_note(kind, notes[i], steps), step, gain, (i / maxf(notes.size() - 1.0, 1.0) - 0.5) * 1.1, ducked)


## Drum pattern: one character per sixteenth, digits 1..9 give loudness.
func _drums(kind: String, bar: int, pattern: String, gain: float, pan := 0.0) -> void:
	for i in pattern.length():
		var level := pattern.unicode_at(i) - 48
		if level > 0 and level < 10:
			_put(_note(kind, 0), bar * 16 + i, gain * level / 9.0, pan)
			if kind.ends_with("kick"):
				_kicks.append(bar * 16.0 + i)


## Calm: 84 bpm, B minor leaning to D. Pads, plucked strings, bells over a slow beat.
func _calm() -> void:
	_begin(84.0, 16)
	var chords: Array[Array] = [[47, 54, 57, 62, 66], [43, 50, 59, 62, 66], [50, 57, 62, 64, 66], [49, 57, 59, 64, 69],
		[52, 55, 59, 62, 66], [43, 55, 59, 62, 69], [45, 52, 59, 62, 64], [45, 52, 57, 61, 64]]
	var arp := [1, 3, 2, 4, 3, 2, 4, 3]
	for bar in 16:
		if cancelled:
			return
		var c := chords[bar % 8]
		_chord("pad", bar * 16.0, 16.0, c.slice(1), 0.16)
		var root: float = c[0] - 12.0
		_put(_note("round_bass", root, 6), bar * 16.0, 0.42, 0.0, true)
		_put(_note("round_bass", root, 3), bar * 16.0 + 7, 0.27, 0.0, true)
		_put(_note("round_bass", root + (7.0 if bar % 2 == 0 else 12.0), 4), bar * 16.0 + 10, 0.32, 0.0, true)
		for k in 8:
			var note: float = c[arp[(k + bar % 2) % 8]] + 12.0
			var swing := 0.35 if k % 2 == 1 else 0.0
			_put_echo(_note("pluck", note), bar * 16.0 + k * 2 + swing, 0.2 if k % 4 == 0 else 0.13, -0.35 + 0.1 * k, 3.0, 0.4)
		_drums("soft_kick", bar, "9......5..7....." if bar % 4 != 3 else "9......5..7..4..", 0.42)
		if bar >= 2:
			_drums("rim", bar, "....8.......8..3" if bar % 2 == 1 else "....8.......8...", 0.15, 0.2)
			_drums("shaker", bar, "5.3.7.3.5.3.7.35", 0.11, -0.35)
	for n in _parse("-/64 78/6 76/2 74/8 71/6 74/2 76/8 78/6 81/2 78/8 76/16 "
			+ "-/8 78/4 81/4 83/10 81/2 78/4 76/6 74/2 71/8 73/6 76/2 69/8 71/12 74/4 74/6 71/2 69/8 71/8 76/8 73/16"):
		_put_echo(_note("bell", n.z), n.x, 0.2, 0.15, 6.0, 0.42)
	_master(0.22, 0.17)


## Battle: 150 bpm, E minor. Galloping muted guitars, sixteenth bass, a soaring lead.
func _battle() -> void:
	_begin(150.0, 32)
	var verse := [40, 40, 36, 38, 40, 40, 43, 38]
	var chorus := [36, 38, 40, 40, 36, 38, 35, 35]
	for bar in 32:
		if cancelled:
			return
		var at := bar * 16.0
		var section := bar >> 3
		var root: float = chorus[bar % 8] if section == 3 or section == 1 else verse[bar % 8]
		if section == 2:
			# Half-time break that climbs back into the chorus.
			root = [40, 40, 36, 36, 43, 43, 38, 35][bar % 8]
			if bar % 2 == 0 or bar >= 22:
				_put(_note("power", root, 28.0 if bar < 22 else 14.0), at, 0.2, -0.65, true)
				_put(_note("power", root + 12.0, 28.0 if bar < 22 else 14.0), at, 0.12, 0.65, true)
			_chord("pad", at, 16.0, [root + 24.0, root + 31.0, root + 36.0], 0.12)
			for k in 16:
				_put(_note("arp", root + 24.0 + [0, 7, 12, 14, 15, 14, 12, 7][k % 8]), at + k, 0.09 + 0.004 * (bar - 16), sin(k * 0.8) * 0.6)
			_drums("kick", bar, "9.....7..7......" if bar < 22 else "9.9.9.9.9.9.9.9.", 0.55)
			_drums("snare", bar, "........9......." if bar < 22 else ("5.5.6.6.7.7.8.8." if bar == 22 else "6666777788889999"), 0.36)
			_drums("hat", bar, "7.3.5.3.7.3.5.3.", 0.1, 0.3)
			for k in 4:
				_put(_note("bass", root, 3.5), at + k * 4, 0.34, 0.0, true)
			if bar == 22:
				_put(_note("riser", 0, 32), at, 0.13)
			continue
		var gallop := "x.xxx.xxx.xxx.xx" if section == 0 else "x.xxx.x.x.xxx.x."
		for k in 16:
			if gallop[k] == "x":
				var accent := k % 8 == 0
				var lift := 0.0 if k < 14 or bar % 4 != 3 else 3.0
				_put(_note("chug", root + lift, 1.0), at + k, 0.24 if accent else 0.17, -0.7, true)
				_put(_note("chug", root + lift + 0.04, 1.0), at + k + 0.05, 0.24 if accent else 0.17, 0.7, true)
			_put(_note("bass", root + (12.0 if k % 8 == 6 else 0.0), 0.9), at + k, 0.29 if k % 4 == 0 else 0.21, 0.0, true)
		if section != 0 or bar % 4 >= 2:
			_put(_note("power", root + 12.0, 14.0), at, 0.09, -0.4 if bar % 2 == 0 else 0.4, true)
		if section == 3 or section == 1:
			_chord("pad", at, 16.0, [root + 24.0, root + 31.0, root + 36.0], 0.1)
		_drums("kick", bar, "9...9...9...9..." if section != 3 else "9..69...9..69.6.", 0.58)
		_drums("snare", bar, "....9.......9..." if bar % 8 != 7 else "....9..5..9.9999", 0.42)
		_drums("clap", bar, "....9.......9...", 0.16, 0.1)
		_drums("hat", bar, "8353835383538353", 0.17, 0.35)
		_drums("open_hat", bar, "..7...7...7...7." if section > 0 else "......7.......7.", 0.12, -0.3)
		if bar % 8 == 7:
			for k in 4:
				_put(_note("tom", [50, 47, 43, 40][k]), at + 8 + k * 2, 0.3, 0.6 - k * 0.4)
	for bar: int in [0, 8, 16, 24]:
		_put(_note("crash", 0), bar * 16.0, 0.17, -0.2)
	for n in _parse("76/3 79/3 83/6 81/2 79/2 78/3 81/3 86/6 83/4 83/12 79/4 76/16 "
			+ "76/3 79/3 84/6 83/2 79/2 78/3 81/3 78/6 74/4 75/12 78/4 83/12 -/4"):
		_put_echo(_note("lead", n.z, n.y), 128 + n.x, 0.18, 0.1, 3.0, 0.35)
	for n in _parse("88/6 86/2 84/4 79/4 86/6 84/2 81/4 78/4 83/8 79/4 83/4 88/12 86/2 83/2 "
			+ "84/6 83/2 79/4 84/4 86/6 84/2 81/4 86/4 87/8 83/8 90/4 87/4 83/4 78/4"):
		_put_echo(_note("lead", n.z, n.y), 384 + n.x, 0.18, 0.1, 3.0, 0.35)
		_put(_note("lead", n.z - 12.0, n.y), 384 + n.x, 0.07, -0.5)
	_master(0.5, 0.24)


## Battle, second set: 128 bpm electro in D minor with a syncopated growling bass.
func _battle_alt() -> void:
	_begin(128.0, 24)
	var roots := [38, 38, 34, 36, 38, 38, 41, 33]
	var tones: Array[Array] = [[0, 3, 7, 10], [0, 3, 7, 12], [0, 4, 7, 11], [0, 4, 7, 9], [0, 3, 7, 10], [0, 3, 7, 14], [0, 4, 7, 9], [0, 4, 7, 10]]
	for bar in 24:
		if cancelled:
			return
		var at := bar * 16.0
		var section := bar >> 3
		var root: float = roots[bar % 8]
		var chord := tones[bar % 8]
		var line := "0/2 0/1 12/1 0/2 0/3 10/1 12/2 0/2 7/2" if bar % 2 == 0 else "0/3 0/3 12/2 0/1 0/1 3/2 0/2 -2/2"
		var pos := 0.0
		for token in line.split(" "):
			var length := token.get_slice("/", 1).to_float()
			var offset := token.get_slice("/", 0).to_float()
			if section != 1 or bar < 12 or pos < 8.0:
				_put(_note("reese", root + offset, length * 0.92), at + pos, 0.34, 0.0, true)
			pos += length
		for k in 16:
			var note: float = root + 24.0 + chord[[0, 2, 1, 3, 2, 0, 3, 1][k % 8]] + (12.0 if k % 16 >= 8 and k % 2 == 0 else 0.0)
			if section > 0 or bar >= 4 or k % 4 == 2:
				_put(_note("arp", note), at + k, (0.19 if k % 3 == 0 else 0.125) * (0.75 if section == 2 else 1.0), sin(at + k * 1.3) * 0.7)
		if section > 0:
			_chord("pad", at, 16.0, [root + 24.0, root + 24.0 + chord[1], root + 31.0, root + 36.0], 0.13)
		if section == 1 and bar >= 14:
			_drums("kick", bar, "9...9...9...9..." if bar == 14 else "9.9.9.9.99999999", 0.6)
			_drums("snare", bar, "5...6...7...8..." if bar == 14 else "5.6.6.7.77888999", 0.34)
			if bar == 14:
				_put(_note("riser", 0, 32), at, 0.13)
		else:
			_drums("kick", bar, "9...9...9...9..." if bar % 4 != 3 else "9...9...9..79.7.", 0.62)
			_drums("snare", bar, "....9..3....9..." if bar % 2 == 0 else "....9....3..9..4", 0.34)
			_drums("clap", bar, "....9.......9...", 0.2)
		_drums("hat", bar, "7.367.3.7.367.36", 0.17, 0.3)
		_drums("open_hat", bar, "..8...8...8...8.", 0.11, -0.2)
		if bar % 4 == 1:
			_put_echo(_note("chug", root + 12.0, 1.0), at + 6, 0.2, 0.5, 3.0, 0.5)
			_put_echo(_note("chug", root + 15.0, 1.0), at + 14, 0.2, -0.5, 3.0, 0.5)
	for bar: int in [0, 8, 16]:
		_put(_note("crash", 0), bar * 16.0, 0.17, 0.2)
	for n in _parse("74/6 77/6 81/4 79/6 77/6 76/4 74/8 70/8 72/6 76/6 79/4 "
			+ "74/6 77/6 81/4 86/6 84/6 81/4 84/4 81/4 77/8 76/4 73/4 76/4 81/4"):
		_put_echo(_note("lead", n.z, n.y), 256 + n.x, 0.19, -0.1, 3.0, 0.38)
	for n in _parse("-/16 69/12 74/4 -/16 72/12 67/4 -/16 69/12 77/4 72/16 -/16"):
		_put_echo(_note("bell", n.z), 128 + n.x, 0.15, 0.2, 3.0, 0.45)
	_master(0.6, 0.23)
