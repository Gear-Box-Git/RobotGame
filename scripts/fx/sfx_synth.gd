class_name SfxSynth
extends RefCounted
## A small offline synthesiser. Every method mixes into `out` and returns self, so a
## sound is a chain of layers followed by finishing steps. Runs on a worker thread:
## it must not touch the scene tree.

enum Filter { LOW, BAND, HIGH }

const RATE := 32000

var out := PackedFloat32Array()
var _noise := 1


func _init(seconds: float, noise_seed := 1) -> void:
	out.resize(int(seconds * RATE))
	_noise = noise_seed * 7919 + 17


static func midi(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


## Per-sample factor that falls to 1/1000 after `seconds`.
static func _decay(seconds: float) -> float:
	return exp(-6.9078 / maxf(seconds * RATE, 1.0))


## Filtered noise. Cutoff glides from f0 to f1 (Hz); the level dies away over `decay` seconds.
func noise(start: float, decay: float, gain: float, type: Filter, f0: float, f1: float, q := 0.7,
		attack := 0.0005) -> SfxSynth:
	var buf := out
	var i := int(start * RATE)
	var end := mini(buf.size(), i + int((decay * 1.15 + attack) * RATE))
	var s := _noise
	var env := gain
	var fall := _decay(decay)
	var rise := 0.0
	var rise_step := 1.0 / maxf(attack * RATE, 1.0)
	var glide := 1.0
	var glide_fall := pow(_decay(decay * 0.8), 32.0)
	var damp := 1.0 / q
	var z1 := 0.0
	var z2 := 0.0
	while i < end:
		var stop := mini(end, i + 32)
		var g := tan(PI * minf(f1 + (f0 - f1) * glide, RATE * 0.46) / RATE)
		glide *= glide_fall
		var a1 := 1.0 / (1.0 + g * (g + damp))
		var a2 := g * a1
		var a3 := g * a2
		while i < stop:
			s = (s * 1103515245 + 12345) & 0x7fffffff
			var x := s * 9.313e-10 - 1.0
			var v3 := x - z2
			var band := a1 * z1 + a2 * v3
			var low := z2 + a2 * z1 + a3 * v3
			z1 = 2.0 * band - z1
			z2 = 2.0 * low - z2
			if rise < 1.0:
				rise += rise_step
			else:
				env *= fall
			if type == Filter.LOW:
				buf[i] += low * env * rise
			elif type == Filter.BAND:
				buf[i] += band * damp * env * rise
			else:
				buf[i] += (x - damp * band - low) * env * rise
			i += 1
	_noise = s
	return self


## Sine whose pitch falls from f0 to f1 over `sweep` seconds, with optional phase
## modulation at `ratio` times its frequency for metallic or electric colours.
func tone(start: float, decay: float, gain: float, f0: float, f1: float, sweep := 0.1, attack := 0.001,
		ratio := 0.0, index := 0.0, index_decay := 0.1) -> SfxSynth:
	var buf := out
	var i := int(start * RATE)
	var end := mini(buf.size(), i + int((decay * 1.15 + attack) * RATE))
	var env := gain
	var fall := _decay(decay)
	var rise := 0.0
	var rise_step := 1.0 / maxf(attack * RATE, 1.0)
	var glide := (f0 - f1) * TAU / RATE
	var base := f1 * TAU / RATE
	var glide_fall := _decay(sweep)
	var phase := 0.0
	if index == 0.0:
		while i < end:
			phase += base + glide
			glide *= glide_fall
			if rise < 1.0:
				rise += rise_step
			else:
				env *= fall
			buf[i] += sin(phase) * env * rise
			i += 1
		return self
	var depth := index
	var depth_fall := _decay(index_decay)
	while i < end:
		phase += base + glide
		glide *= glide_fall
		depth *= depth_fall
		if rise < 1.0:
			rise += rise_step
		else:
			env *= fall
		buf[i] += sin(phase + depth * sin(phase * ratio)) * env * rise
		i += 1
	return self


## Struck metal: decaying partials at the given frequencies.
func metal(start: float, decay: float, gain: float, partials: PackedFloat32Array) -> SfxSynth:
	var count := partials.size()
	for n in count:
		var level := gain / (1.0 + n * 0.55)
		tone(start, decay / (1.0 + n * 0.28), level, partials[n] * 1.006, partials[n], 0.05, 0.0004)
	return self


## Band-limited sawtooth, or a pulse when width > 0. Low-passed, cutoff f0 to f1.
func saw(start: float, length: float, gain: float, freq: float, f0: float, f1: float, glide_time: float,
		attack := 0.004, release := 0.03, width := 0.0, detune := 0.0, q := 0.8, vibrato := 0.0) -> SfxSynth:
	var buf := out
	var first := int(start * RATE)
	var i := first
	var total := int(length * RATE)
	var end := mini(buf.size(), i + total)
	var attack_n := maxf(attack * RATE, 1.0)
	var release_n := maxf(release * RATE, 1.0)
	var step := freq * (1.0 + detune) / RATE
	var phase := fposmod(first * 0.37 + detune * 971.0 + 0.13, 1.0)
	var glide := 1.0
	var glide_fall := pow(_decay(glide_time), 32.0)
	var damp := 1.0 / q
	var z1 := 0.0
	var z2 := 0.0
	var pulse := width > 0.0
	while i < end:
		var stop := mini(end, i + 32)
		var g := tan(PI * minf(f1 + (f0 - f1) * glide, RATE * 0.46) / RATE)
		glide *= glide_fall
		var a1 := 1.0 / (1.0 + g * (g + damp))
		var a2 := g * a1
		var a3 := g * a2
		var n := i - first
		var level := gain * minf(minf(n / attack_n, (total - n) / release_n), 1.0)
		var level_step := (gain * minf(minf((n + 32) / attack_n, maxf(total - n - 32, 0.0) / release_n), 1.0) - level) / 32.0
		var dt := step
		if vibrato > 0.0:
			dt *= 1.0 + vibrato * sin(n * 34.0 / RATE) * minf(n / (0.25 * RATE), 1.0)
		while i < stop:
			phase += dt
			if phase >= 1.0:
				phase -= 1.0
			var x := 2.0 * phase - 1.0
			if phase < dt:
				var t := phase / dt
				x -= t + t - t * t - 1.0
			elif phase > 1.0 - dt:
				var t := (phase - 1.0) / dt
				x -= t * t + t + t + 1.0
			if pulse:
				var p2 := phase + width
				if p2 >= 1.0:
					p2 -= 1.0
				x -= 2.0 * p2 - 1.0
				if p2 < dt:
					var t := p2 / dt
					x += t + t - t * t - 1.0
				elif p2 > 1.0 - dt:
					var t := (p2 - 1.0) / dt
					x += t * t + t + t + 1.0
			var v3 := x - z2
			var band := a1 * z1 + a2 * v3
			var low := z2 + a2 * z1 + a3 * v3
			z1 = 2.0 * band - z1
			z2 = 2.0 * low - z2
			level += level_step
			buf[i] += low * level
			i += 1
	return self


## Karplus-Strong plucked string.
func string(start: float, length: float, gain: float, freq: float, damping := 0.5, sustain := 0.996) -> SfxSynth:
	var buf := out
	var i := int(start * RATE)
	var end := mini(buf.size(), i + int(length * RATE))
	# The averaging filter delays by `damping` samples; the remainder tunes the string.
	var period := RATE / freq - damping
	var size := int(period)
	var frac := period - size
	var line := PackedFloat32Array()
	line.resize(size + 1)
	var s := _noise
	var soft := 0.0
	var mean := 0.0
	for k in size + 1:
		s = (s * 1103515245 + 12345) & 0x7fffffff
		soft += 0.55 * (s * 9.313e-10 - 1.0 - soft)
		line[k] = soft
		mean += soft / (size + 1)
	_noise = s
	# The loop barely loses energy at 0 Hz, so any offset would ring on as DC.
	for k in size + 1:
		line[k] -= mean
	var pos := 0
	var last := 0.0
	var count := size + 1
	var release := maxf(0.02 * RATE, 1.0)
	while i < end:
		var next := pos + 1
		if next == count:
			next = 0
		# Oldest sample is line[pos]; a fractional read between it and its successor.
		var value := line[next] * (1.0 - frac) + line[pos] * frac
		var filtered := (value * (1.0 - damping) + last * damping) * sustain
		last = value
		line[pos] = filtered
		pos = next
		buf[i] += filtered * gain * minf((end - i) / release, 1.0)
		i += 1
	return self


## Soft saturation: raises loudness and rounds off peaks.
func drive(amount: float) -> SfxSynth:
	var buf := out
	for i in buf.size():
		buf[i] = tanh(buf[i] * amount)
	return self


func low_pass(freq: float) -> SfxSynth:
	var buf := out
	var k := 1.0 - exp(-TAU * freq / RATE)
	var a := 0.0
	var b := 0.0
	for i in buf.size():
		a += k * (buf[i] - a)
		b += k * (a - b)
		buf[i] = b
	return self


func high_pass(freq: float) -> SfxSynth:
	var buf := out
	var k := 1.0 - exp(-TAU * freq / RATE)
	var a := 0.0
	for i in buf.size():
		a += k * (buf[i] - a)
		buf[i] -= a
	return self


## A few darkened early reflections at uneven spacing: the slap of an arena wall
## without the flutter of a feedback delay. The buses add the reverb tail.
func echo(time: float, level: float, darken := 0.35) -> SfxSynth:
	var buf := out
	var dry := out.duplicate()
	var d1 := int(time * RATE)
	var d2 := int(time * 1.63 * RATE)
	var d3 := int(time * 2.41 * RATE)
	var soft := 0.0
	for i in range(d1, buf.size()):
		var x := dry[i - d1]
		if i >= d2:
			x += dry[i - d2] * 0.6
		if i >= d3:
			x += dry[i - d3] * 0.4
		soft += darken * (x - soft)
		buf[i] += soft * level
	return self


## Amplitude wobble with a whole number of cycles in the buffer, so loops stay seamless.
func tremolo(cycles: int, depth: float) -> SfxSynth:
	var buf := out
	var step := TAU * cycles / buf.size()
	for i in buf.size():
		buf[i] *= 1.0 - depth * (0.5 + 0.5 * sin(i * step))
	return self


## Shortens the buffer by `fade` seconds, blending the tail into the head. Add steady
## tones after this (see `drone`), since they already fit the loop.
func wrap(fade: float) -> SfxSynth:
	var n := int(fade * RATE)
	var size := out.size() - n
	for i in n:
		var t := (i + 0.5) / n * PI * 0.5
		out[i] = out[i] * sin(t) + out[size + i] * cos(t)
	out.resize(size)
	return self


## Steady partial with a whole number of cycles in the buffer.
func drone(freq: float, gain: float, wobble_cycles := 0, wobble := 0.0) -> SfxSynth:
	var buf := out
	var size := buf.size()
	var step := TAU * roundf(freq * size / RATE) / size
	var slow := TAU * wobble_cycles / size
	var offset := freq * 1.7
	for i in size:
		buf[i] += sin(i * step + offset + wobble * sin(i * slow)) * gain
	return self


func peak() -> float:
	var buf := out
	var top := 0.0
	for x in buf:
		top = maxf(top, absf(x))
	return top


## Scales to `level` and tapers both ends so one-shots never click.
func finish(level := 0.89, fade := 0.02) -> SfxSynth:
	var buf := out
	var size := buf.size()
	var top := peak()
	var scale := level / top if top > 0.0 else 0.0
	var tail := mini(int(fade * RATE), size)
	for i in size:
		buf[i] *= scale
	for i in tail:
		buf[size - 1 - i] *= float(i) / tail
	for i in mini(16, size):
		buf[i] *= i / 16.0
	return self


func finish_loop(level := 0.8) -> SfxSynth:
	var buf := out
	var top := peak()
	var scale := level / top if top > 0.0 else 0.0
	for i in buf.size():
		buf[i] *= scale
	return self


func to_pcm() -> PackedByteArray:
	return encode(out, out, false)


static func encode(left: PackedFloat32Array, right: PackedFloat32Array, stereo: bool) -> PackedByteArray:
	var size := left.size()
	var bytes := PackedByteArray()
	if stereo:
		bytes.resize(size * 4)
		for i in size:
			bytes.encode_s16(i * 4, int(clampf(left[i], -1.0, 1.0) * 32767.0))
			bytes.encode_s16(i * 4 + 2, int(clampf(right[i], -1.0, 1.0) * 32767.0))
	else:
		bytes.resize(size * 2)
		for i in size:
			bytes.encode_s16(i * 2, int(clampf(left[i], -1.0, 1.0) * 32767.0))
	return bytes


static func stream(pcm: PackedByteArray, stereo: bool, loop: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = stereo
	wav.data = pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = pcm.size() >> (2 if stereo else 1)
	return wav
