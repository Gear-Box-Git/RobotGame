class_name SfxBank
## Recipes for every sound effect, and the cache that keeps the rendered samples.

## Raise when a recipe changes. Editor runs also notice changed source by themselves.
const VERSION := 1
const CACHE_DIR := "user://audio_cache"
const LOOPS: Array[StringName] = [&"engine_loop", &"hover_loop", &"thruster_loop", &"flame_loop",
	&"rocket_loop", &"saw_loop", &"drum_loop"]
## In rendering order: whatever the menus need first.
const NAMES: Array[StringName] = [&"click", &"hover", &"place", &"remove", &"error", &"ready",
	&"bullet", &"pellet", &"laser", &"shell", &"rocket", &"impact_light", &"impact_medium", &"impact_heavy",
	&"impact_energy", &"explosion_small", &"explosion_large", &"engine_loop", &"hover_loop", &"thruster_loop",
	&"flame_loop", &"rocket_loop", &"saw_loop", &"drum_loop", &"part_break", &"robot_death", &"flip", &"swing",
	&"shield_on", &"shield_off", &"shield_hit", &"repair", &"self_right", &"thud", &"scrape", &"clank", &"steam", &"zap",
	&"countdown", &"fight", &"round_end", &"victory", &"defeat"]
const L := SfxSynth.Filter.LOW
const B := SfxSynth.Filter.BAND
const H := SfxSynth.Filter.HIGH

static var _stamp := ""


static func render(id: StringName) -> SfxSynth:
	match id:
		&"click":
			return SfxSynth.new(0.09, 1).noise(0, 0.012, 0.5, B, 3800, 2600, 1.2).tone(0, 0.05, 0.7, 1500, 1050, 0.02) \
				.tone(0.012, 0.05, 0.3, 2400, 2100, 0.02).finish(0.6)
		&"hover":
			return SfxSynth.new(0.06, 2).tone(0, 0.04, 0.6, 1250, 1450, 0.03, 0.003).noise(0, 0.008, 0.15, B, 5000, 4000).finish(0.35)
		&"place":
			return SfxSynth.new(0.32, 3).noise(0, 0.03, 0.8, B, 2600, 900, 0.9).tone(0, 0.12, 0.9, 260, 120, 0.05) \
				.metal(0.004, 0.24, 0.32, [880, 1407, 2231, 3390]).noise(0.045, 0.025, 0.35, B, 4200, 3000, 1.5) \
				.drive(1.6).finish(0.75)
		&"remove":
			return SfxSynth.new(0.28, 4).noise(0, 0.05, 0.5, B, 1200, 4200, 1.4).tone(0, 0.14, 0.7, 210, 420, 0.09, 0.004) \
				.metal(0.02, 0.18, 0.25, [1320, 2093, 3100]).drive(1.4).finish(0.65)
		&"error":
			return SfxSynth.new(0.3, 5).saw(0, 0.1, 0.6, 196, 1800, 700, 0.1, 0.003, 0.02, 0.5) \
				.saw(0.12, 0.14, 0.6, 147, 1800, 500, 0.12, 0.003, 0.04, 0.5).drive(1.5).finish(0.6)
		&"ready":
			var s := SfxSynth.new(0.9, 6)
			for n: Array in [[0.0, 67.0], [0.08, 71.0], [0.16, 74.0], [0.26, 79.0]]:
				s.tone(n[0], 0.5, 0.5, SfxSynth.midi(n[1]), SfxSynth.midi(n[1]), 0.1, 0.003, 2.0, 1.2, 0.25)
			return s.noise(0.0, 0.05, 0.2, B, 3000, 2000).echo(0.11, 0.3).drive(1.2).finish(0.7, 0.1)
		&"bullet":
			return SfxSynth.new(0.26, 10).noise(0, 0.02, 1.3, H, 2200, 1500).noise(0, 0.075, 1.5, B, 2300, 480, 0.8) \
				.tone(0, 0.07, 1.1, 360, 95, 0.03).noise(0.004, 0.17, 0.4, L, 1500, 260) \
				.metal(0.03, 0.05, 0.13, [2950, 4370]).drive(2.0).echo(0.057, 0.15).finish(0.85)
		&"pellet":
			return SfxSynth.new(0.75, 11).noise(0, 0.035, 1.6, H, 1500, 900).noise(0, 0.2, 1.8, L, 5200, 320, 0.9) \
				.tone(0, 0.18, 1.3, 230, 52, 0.05).noise(0, 0.16, 1.2, B, 1900, 500, 0.7).noise(0.02, 0.5, 0.5, L, 1300, 160) \
				.drive(2.6).noise(0.34, 0.025, 0.3, B, 2400, 1700, 1.6).noise(0.44, 0.03, 0.38, B, 1700, 1100, 1.6) \
				.metal(0.44, 0.09, 0.16, [1240, 2010, 3320]).echo(0.083, 0.22).finish()
		&"laser":
			return SfxSynth.new(0.42, 12).tone(0, 0.22, 0.9, 2700, 290, 0.13, 0.001, 1.51, 2.6, 0.18) \
				.tone(0, 0.26, 0.5, 1350, 145, 0.15, 0.002).tone(0, 0.05, 0.8, 520, 90, 0.03) \
				.noise(0, 0.05, 0.6, B, 6500, 3000, 1.2).drive(1.6).echo(0.071, 0.3).finish(0.8)
		&"shell":
			return SfxSynth.new(1.35, 13).noise(0, 0.03, 1.5, H, 1200, 700).noise(0, 0.32, 1.7, L, 3600, 150, 0.9) \
				.tone(0, 0.45, 1.5, 175, 40, 0.08).tone(0, 0.16, 1.2, 460, 85, 0.05).noise(0, 0.22, 1.5, B, 1500, 380, 0.7).noise(0.03, 0.95, 0.6, L, 700, 90) \
				.drive(2.6).noise(0.02, 0.4, 0.22, B, 2400, 700, 0.7, 0.01).metal(0.012, 0.5, 0.16, [311, 497, 742, 1130, 1693]).echo(0.121, 0.28).finish(0.89, 0.1)
		&"rocket":
			return SfxSynth.new(1.0, 14).noise(0, 0.05, 1.3, B, 1500, 500, 0.8).tone(0, 0.18, 1.2, 190, 55, 0.05) \
				.noise(0.015, 0.75, 1.5, B, 700, 2600, 0.9, 0.05).noise(0.015, 0.6, 0.8, L, 900, 260, 0.7, 0.03) \
				.drive(1.8).echo(0.097, 0.2).finish(0.85, 0.1)
		&"impact_light":
			return SfxSynth.new(0.2, 20).noise(0, 0.02, 1.0, B, 4200, 2400, 1.0).metal(0, 0.13, 0.5, [1870, 2963, 4410, 6120]) \
				.tone(0, 0.03, 0.5, 520, 240, 0.02).drive(1.5).finish(0.7)
		&"impact_medium":
			return SfxSynth.new(0.42, 21).noise(0, 0.05, 1.3, B, 2400, 800, 0.8).tone(0, 0.11, 1.4, 270, 78, 0.04) \
				.metal(0, 0.3, 0.6, [612, 1011, 1587, 2540, 3890]).drive(2.0).echo(0.061, 0.15).finish(0.8)
		&"impact_heavy":
			return SfxSynth.new(0.95, 22).noise(0, 0.06, 1.5, L, 6000, 700, 0.9).tone(0, 0.26, 2.2, 190, 42, 0.05) \
				.metal(0, 0.7, 0.75, [233, 391, 618, 977, 1511, 2380]).noise(0.02, 0.25, 0.5, B, 1300, 350, 0.8) \
				.drive(2.4).echo(0.089, 0.22).finish(0.89, 0.08)
		&"impact_energy":
			return SfxSynth.new(0.3, 23).noise(0, 0.12, 0.9, B, 5200, 1500, 1.8).tone(0, 0.14, 0.7, 1300, 330, 0.06, 0.001, 2.73, 2.0, 0.1) \
				.noise(0.03, 0.18, 0.4, H, 5000, 3500).drive(1.4).finish(0.65)
		&"explosion_small":
			return SfxSynth.new(1.4, 24).noise(0, 0.03, 1.5, H, 1500, 700).noise(0, 0.45, 2.0, L, 4200, 170, 0.8) \
				.tone(0, 0.38, 1.3, 160, 38, 0.08).noise(0, 0.3, 1.5, B, 1700, 420, 0.7).noise(0.05, 1.05, 0.8, L, 1100, 140) \
				.drive(2.4).noise(0.06, 0.8, 0.26, B, 2800, 900, 0.7, 0.05).echo(0.109, 0.3).finish(0.89, 0.15)
		&"explosion_large":
			return SfxSynth.new(2.4, 25).noise(0, 0.04, 1.6, H, 1200, 500).noise(0, 0.7, 2.2, L, 4600, 120, 0.8) \
				.tone(0, 0.75, 1.5, 135, 32, 0.12).noise(0, 0.5, 1.7, B, 1500, 320, 0.7).noise(0.07, 0.3, 1.0, L, 2600, 300).noise(0.1, 1.9, 0.9, L, 700, 80) \
				.drive(2.4).noise(0.1, 1.5, 0.3, B, 2300, 600, 0.7, 0.08).echo(0.137, 0.32).finish(0.89, 0.3)
		&"part_break":
			var s := SfxSynth.new(0.85, 26).noise(0, 0.07, 1.4, B, 3200, 900, 0.8).tone(0, 0.13, 1.3, 240, 62, 0.05) \
				.metal(0, 0.4, 0.55, [437, 733, 1181, 1913, 2877])
			for n: Array in [[0.09, 1540.0, 0.3], [0.17, 1130.0, 0.24], [0.29, 1720.0, 0.17], [0.42, 1390.0, 0.1]]:
				s.metal(n[0], 0.16, n[2], [n[1], n[1] * 1.63, n[1] * 2.41]).noise(n[0], 0.012, n[2], B, 3400, 2500)
			return s.drive(1.9).echo(0.073, 0.2).finish(0.85, 0.08)
		&"robot_death":
			var s := SfxSynth.new(3.0, 27).noise(0, 0.04, 1.6, H, 1000, 500).noise(0, 0.8, 2.3, L, 5200, 110, 0.8) \
				.tone(0, 0.9, 1.6, 145, 30, 0.14).noise(0, 0.6, 1.6, B, 1600, 300, 0.7).noise(0.32, 0.5, 1.5, L, 3000, 160).tone(0.32, 0.4, 1.5, 110, 34, 0.08) \
				.noise(0.1, 2.3, 0.8, L, 900, 90).drive(2.4).noise(0.1, 1.9, 0.26, B, 2100, 500, 0.7, 0.08)
			# Motors winding down under the blast.
			s.tone(0.12, 1.7, 0.3, 720, 55, 1.3, 0.05, 0.5, 2.2, 1.6)
			for n: Array in [[0.55, 510.0], [0.78, 820.0], [1.1, 640.0]]:
				s.metal(n[0], 0.4, 0.13, [n[1], n[1] * 1.59, n[1] * 2.71])
			return s.echo(0.149, 0.33).finish(0.89, 0.4)
		&"flip":
			return SfxSynth.new(0.75, 28).noise(0, 0.03, 1.3, B, 1800, 900, 0.8).tone(0, 0.16, 1.9, 85, 175, 0.05, 0.002) \
				.metal(0.0, 0.2, 0.35, [530, 870, 1420]).drive(2.0).noise(0.02, 0.55, 0.9, H, 1800, 4200, 0.7, 0.01) \
				.noise(0.02, 0.35, 0.5, B, 900, 2200, 0.8, 0.01).finish(0.85, 0.06)
		&"swing":
			return SfxSynth.new(0.55, 29).noise(0, 0.4, 1.6, B, 420, 1500, 1.3, 0.16).noise(0.05, 0.3, 0.5, B, 1400, 3200, 1.4, 0.13) \
				.tone(0, 0.09, 0.6, 130, 70, 0.04).metal(0, 0.09, 0.16, [720, 1190]).drive(1.3).finish(0.75, 0.05)
		&"shield_on":
			return SfxSynth.new(1.0, 30).tone(0, 0.7, 0.7, 170, 560, 0.35, 0.05, 1.0, 1.8, 0.7).tone(0.04, 0.7, 0.45, 255, 842, 0.35, 0.06, 2.0, 0.8, 0.5) \
				.noise(0, 0.5, 0.25, B, 1200, 5200, 2.0, 0.08).echo(0.061, 0.4).drive(1.2).finish(0.7, 0.15)
		&"shield_off":
			return SfxSynth.new(0.95, 31).noise(0, 0.1, 0.9, H, 3500, 2200).tone(0, 0.55, 0.9, 760, 85, 0.3, 0.001, 1.41, 3.0, 0.5) \
				.metal(0.01, 0.5, 0.35, [2210, 3170, 4480, 5630]).drive(1.5).echo(0.067, 0.3).finish(0.75, 0.12)
		&"shield_hit":
			return SfxSynth.new(0.36, 32).tone(0, 0.25, 0.9, 620, 390, 0.08, 0.001, 1.5, 2.4, 0.16).noise(0, 0.05, 0.4, B, 3600, 1800, 1.6) \
				.tone(0, 0.18, 0.35, 1250, 1170, 0.1).echo(0.043, 0.3).finish(0.65, 0.05)
		&"repair":
			var s := SfxSynth.new(0.75, 33)
			for n: Array in [[0.0, 76.0], [0.09, 81.0], [0.18, 85.0]]:
				s.tone(n[0], 0.4, 0.4, SfxSynth.midi(n[1]), SfxSynth.midi(n[1]), 0.1, 0.012, 3.0, 0.7, 0.1)
			for k in 5:
				s.noise(k * 0.045, 0.02, 0.22, B, 5200, 3800, 1.5)
			return s.echo(0.083, 0.35).finish(0.55, 0.12)
		&"self_right":
			return SfxSynth.new(0.85, 34).saw(0, 0.6, 0.5, 92, 500, 1700, 0.5, 0.05, 0.12, 0.35).tone(0, 0.65, 0.35, 230, 470, 0.4, 0.05, 1.0, 1.0, 0.6) \
				.noise(0, 0.6, 0.3, B, 1500, 2600, 1.2, 0.05).noise(0.6, 0.05, 0.8, B, 1200, 600).tone(0.6, 0.12, 1.0, 180, 70, 0.05) \
				.drive(1.6).finish(0.7, 0.08)
		&"thud":
			return SfxSynth.new(0.45, 35).tone(0, 0.2, 1.8, 135, 40, 0.06).noise(0, 0.09, 1.8, L, 2600, 400) \
				.metal(0.003, 0.2, 0.25, [287, 463, 791, 1270]).drive(1.9).finish(0.85, 0.05)
		&"scrape":
			return SfxSynth.new(0.5, 36).noise(0, 0.4, 1.0, B, 3100, 1900, 2.2, 0.02).noise(0, 0.35, 0.6, B, 5400, 4300, 3.0, 0.03) \
				.metal(0, 0.3, 0.2, [1660, 2740, 3910]).tremolo(23, 0.6).drive(1.5).finish(0.65, 0.05)
		&"clank":
			return SfxSynth.new(0.9, 37).noise(0, 0.04, 1.1, B, 1900, 700, 0.8).tone(0, 0.16, 1.2, 150, 58, 0.05) \
				.metal(0, 0.65, 0.7, [274, 446, 702, 1123, 1790, 2811]).drive(1.7).echo(0.093, 0.25).finish(0.8, 0.1)
		&"steam":
			return SfxSynth.new(0.9, 38).noise(0, 0.75, 1.0, H, 2600, 5200, 0.7, 0.02).noise(0, 0.6, 0.5, B, 1100, 2000, 0.8, 0.02).finish(0.6, 0.1)
		&"zap":
			var s := SfxSynth.new(0.55, 39)
			for k in 9:
				var at := k * 0.041 + (k * k % 5) * 0.006
				s.noise(at, 0.025, 1.0 - k * 0.08, H, 2600, 1800).tone(at, 0.03, 0.8, 900, 110, 0.015)
			return s.saw(0, 0.42, 0.5, 100, 4500, 1500, 0.3, 0.002, 0.1).drive(1.8).finish(0.75, 0.06)
		&"countdown":
			return SfxSynth.new(0.5, 40).tone(0, 0.3, 0.8, 587.3, 587.3, 0.1, 0.002, 1.0, 1.1, 0.15).tone(0, 0.3, 0.35, 1174.7, 1174.7, 0.1, 0.002) \
				.tone(0, 0.06, 1.0, 220, 70, 0.03).echo(0.09, 0.25).drive(1.4).finish(0.75, 0.08)
		&"fight":
			var s := SfxSynth.new(1.7, 41)
			for note: float in [50.0, 57.0, 62.0, 66.0]:
				for d: float in [-0.005, 0.004]:
					s.saw(0, 1.25, 0.32, SfxSynth.midi(note), 700, 3400, 0.25, 0.03, 0.4, 0.0, d, 0.8, 0.004)
			return s.tone(0, 0.5, 1.8, 150, 37, 0.08).noise(0, 0.5, 0.5, H, 3000, 5000).drive(1.7).echo(0.151, 0.35).finish(0.85, 0.3)
		&"round_end":
			var s := SfxSynth.new(1.5, 42)
			for n: Array in [[0.0, 62.0], [0.0, 69.0], [0.16, 67.0], [0.16, 74.0]]:
				_brass(s, n[0], 0.75 if n[0] > 0.0 else 0.2, n[1], 0.4)
			return s.tone(0, 0.3, 1.2, 130, 45, 0.06).drive(1.4).echo(0.15, 0.35).finish(0.75, 0.25)
		&"victory":
			var s := SfxSynth.new(3.6, 43)
			for n: Array in [[0.0, 0.13, 62.0], [0.15, 0.13, 62.0], [0.3, 0.13, 62.0], [0.45, 0.42, 66.0], [0.9, 0.28, 64.0], [1.2, 0.28, 66.0]]:
				_brass(s, n[0], n[1], n[2], 0.42)
				_brass(s, n[0], n[1], n[2] - 5.0, 0.3)
			for note: float in [50.0, 57.0, 62.0, 66.0, 69.0, 74.0]:
				_brass(s, 1.5, 1.45, note, 0.28)
			for at: float in [0.0, 0.45, 1.5]:
				s.tone(at, 0.35, 1.1, 130, 48, 0.07).noise(at, 0.2, 0.35, B, 1800, 900, 0.7)
			s.noise(1.5, 1.4, 0.3, H, 5000, 4000)
			for k in 8:
				var f := SfxSynth.midi([74.0, 78.0, 81.0, 86.0][k % 4] + 12.0 * int(k / 4.0))
				s.tone(1.55 + k * 0.08, 0.5, 0.11, f, f, 0.1, 0.002, 2.0, 0.8, 0.2)
			return s.drive(1.25).echo(0.19, 0.32).finish(0.85, 0.5)
		&"defeat":
			var s := SfxSynth.new(3.2, 44)
			for n: Array in [[0.0, 0.3, 62.0], [0.34, 0.3, 60.0], [0.68, 0.3, 58.0]]:
				_brass(s, n[0], n[1], n[2], 0.42)
				_brass(s, n[0], n[1], n[2] - 7.0, 0.32)
			for note: float in [38.0, 45.0, 53.0, 57.0]:
				_brass(s, 1.05, 1.5, note, 0.4)
			s.tone(1.05, 0.9, 1.4, 110, 32, 0.12).noise(1.05, 0.6, 0.35, L, 900, 150)
			return s.drive(1.2).echo(0.21, 0.32).finish(0.8, 0.5)
		&"engine_loop":
			var s := SfxSynth.new(2.2, 50)
			s.noise(0, 1000.0, 0.5, B, 520, 520, 1.2).noise(0, 1000.0, 0.12, H, 3000, 3000).wrap(0.2)
			for k in 9:
				s.drone(46.0 * (k + 1), 0.4 / (1.0 + k * 0.3), 1 + k % 3, 0.6)
			s.drone(23.0, 0.35).drone(371.0, 0.14, 3, 1.5).drone(742.0, 0.08, 2, 1.0)
			return s.tremolo(46, 0.4).drive(1.5).finish_loop(0.8)
		&"hover_loop":
			var s := SfxSynth.new(2.2, 51)
			s.noise(0, 1000.0, 0.7, B, 900, 900, 0.8).noise(0, 1000.0, 0.5, L, 260, 260).wrap(0.2)
			for f: float in [88.0, 132.0, 176.5, 264.0, 353.0]:
				s.drone(f, 0.22, 3, 0.9)
			return s.tremolo(26, 0.3).drive(1.2).finish_loop(0.7)
		&"thruster_loop":
			return SfxSynth.new(1.7, 52).noise(0, 1000.0, 1.0, L, 1100, 1100, 0.8).noise(0, 1000.0, 0.25, H, 2600, 2600) \
				.noise(0, 1000.0, 1.3, L, 170, 170, 1.4).wrap(0.2).tremolo(37, 0.25).drive(1.8).finish_loop(0.8)
		&"flame_loop":
			return SfxSynth.new(1.7, 53).noise(0, 1000.0, 1.1, L, 750, 750, 0.8).noise(0, 1000.0, 0.7, B, 2100, 2100, 0.7) \
				.noise(0, 1000.0, 1.2, L, 95, 95, 1.6).wrap(0.2).tremolo(19, 0.35).tremolo(7, 0.2).drive(1.6).finish_loop(0.8)
		&"rocket_loop":
			return SfxSynth.new(1.2, 54).noise(0, 1000.0, 1.0, B, 1700, 1700, 0.7).noise(0, 1000.0, 0.8, L, 420, 420) \
				.wrap(0.2).drone(210, 0.15).tremolo(31, 0.3).drive(1.4).finish_loop(0.75)
		&"saw_loop":
			var s := SfxSynth.new(1.2, 55).noise(0, 1000.0, 0.35, B, 3400, 3400, 1.5).noise(0, 1000.0, 0.2, H, 6000, 6000).wrap(0.2)
			for n: Array in [[180.0, 0.3], [360.0, 0.22], [540.0, 0.16], [1260.0, 0.2], [2520.0, 0.13], [2533.0, 0.12], [3781.0, 0.07]]:
				s.drone(n[0], n[1], 2, 0.7)
			return s.tremolo(60, 0.35).drive(1.3).finish_loop(0.7)
		&"drum_loop":
			var s := SfxSynth.new(1.2, 56).noise(0, 1000.0, 0.8, B, 640, 640, 1.0).noise(0, 1000.0, 0.7, L, 210, 210).wrap(0.2)
			for n: Array in [[62.0, 0.5], [124.0, 0.35], [186.0, 0.2], [496.0, 0.16], [992.0, 0.08]]:
				s.drone(n[0], n[1], 1, 0.5)
			return s.tremolo(24, 0.55).drive(1.6).finish_loop(0.8)
	return null


static func _brass(s: SfxSynth, at: float, length: float, note: float, gain: float) -> void:
	for d: float in [-0.004, 0.0035]:
		s.saw(at, length, gain * 0.6, SfxSynth.midi(note), 900, 2800, 0.12, 0.018, 0.09, 0.0, d, 0.8, 0.003)


## Cached sample, rendering it if needed. Safe on any thread. Null for unknown names.
static func load_or_render(id: StringName) -> AudioStreamWAV:
	var loop := LOOPS.has(id)
	var pcm := cache_read(id)
	if pcm.is_empty():
		var synth := render(id)
		if synth == null:
			return null
		pcm = synth.to_pcm()
		cache_write(id, pcm)
	return SfxSynth.stream(pcm, false, loop)


## Identifies the code that made the samples. Call once before starting threads.
static func stamp() -> String:
	if _stamp == "":
		var source := ""
		for path: String in ["sfx_bank", "sfx_synth", "sfx_music"]:
			source += (load("res://scripts/fx/%s.gd" % path) as GDScript).source_code
		_stamp = "%d.%d.%x" % [VERSION, SfxSynth.RATE, source.hash()]
	return _stamp


static func cache_read(id: StringName) -> PackedByteArray:
	var file := FileAccess.open("%s/%s.pcm" % [CACHE_DIR, id], FileAccess.READ)
	if file == null or file.get_pascal_string() != stamp():
		return PackedByteArray()
	var check := file.get_32()
	var pcm := file.get_buffer(file.get_length() - file.get_position())
	return pcm if hash(pcm) == check else PackedByteArray()


static func cache_write(id: StringName, pcm: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var path := "%s/%s.pcm" % [CACHE_DIR, id]
	# Two copies of the game may start together on one machine, so write aside and rename.
	var temp := "%s.%d" % [path, OS.get_process_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return
	file.store_pascal_string(stamp())
	file.store_32(hash(pcm))
	file.store_buffer(pcm)
	file.close()
	DirAccess.rename_absolute(temp, path)
