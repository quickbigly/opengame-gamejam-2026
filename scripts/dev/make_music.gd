extends "res://scripts/dev/make_sounds.gd"
## Writes the five gameplay music tracks, the three boss tracks, Endless's track and the tension stems to res://audio/music_<track>.wav, in the same format as
## the menu loop: 16-bit mono WAV at 22050 Hz with a smpl loop point. Built from the synth blocks
## in make_sounds.gd, plus a few more instruments and a loop-wrapped reverb. Seeded, and always
## renders every track in the same order, so a rerun writes the same files. Audio rotates through
## them in play; Settings can pin one. `dev -Sounds` runs this after make_sounds.gd.

## The buffer the current track is drawn into (melody callbacks write here).
var cur := PackedFloat32Array()


func _initialize() -> void:
	rng.seed = 20261202
	var tracks := {
		"snowfall_waltz": _snowfall_waltz,
		"waddle_parade": _waddle_parade,
		"aurora": _aurora,
		"fishing_hole": _fishing_hole,
		"last_mitten": _last_mitten,
		# Phase 3, after the rest so they keep their notes: one for each boss.
		"boss_bull": _boss_bull,
		"boss_leopard": _boss_leopard,
		"boss_storm": _boss_storm,
		# Phase 6, after the rest so they keep their notes: Endless's own track, then a tension
		# stem for each track that plays in a stage (Audio fades one in when a creature nears a
		# growing wall). A stem is two bars of unpitched pulse at its track's tempo, so it sits
		# in any key and loops in step with the track (which is a whole number of its bars).
		"deep_floe": _deep_floe,
		"waddle_parade_tension": _tension.bind(60.0 / 112.0, 4, 2),
		"aurora_tension": _tension.bind(1.0, 6, 1, 0.5, true),
		"fishing_hole_tension": _tension.bind(60.0 / 84.0, 4, 2, 0.64),
		"snowfall_waltz_tension": _tension.bind(60.0 / 90.0, 3, 2),
		"last_mitten_tension": _tension.bind(60.0 / 138.0, 4, 2),
		"boss_bull_tension": _tension.bind(60.0 / 96.0, 4, 2),
		"boss_leopard_tension": _tension.bind(60.0 / 120.0, 4, 2),
		"boss_storm_tension": _tension.bind(60.0 / 150.0, 4, 2),
		"deep_floe_tension": _tension.bind(60.0 / 104.0, 4, 2),
	}
	print("file                         length    peak dBFS   RMS dBFS")
	for track_name in tracks:
		var started := Time.get_ticks_msec()
		var b: PackedFloat32Array = tracks[track_name].call()
		_finish_music(b)
		_normalize(b, MUSIC_PEAK_DB)
		print(_write("music_" + track_name, b, true) + "   (%.1f s to render)" % ((Time.get_ticks_msec() - started) / 1000.0))
	quit()


# --- Building blocks --------------------------------------------------------------------------


## Maps a beat position through swing (0.5 = straight, ~0.64 = triplet feel) on the 8th notes.
static func _swing(pos: float, swing: float) -> float:
	var whole := floorf(pos)
	var f := pos - whole
	if f < 0.5:
		return whole + f * 2.0 * swing
	return whole + swing + (f - 0.5) * 2.0 * (1.0 - swing)


## Plays bars of [midi, beats] pairs (midi < 0 is a rest) from time `at`, calling
## play(time, freq, seconds) for each note. Complains if a bar doesn't add up.
func _play_bars(bars: Array, at: float, beat: float, play: Callable, beats_per_bar := 4.0, swing := 0.5, transpose := 0) -> void:
	for bi in bars.size():
		var pos := 0.0
		for nd in bars[bi]:
			if nd[0] >= 0:
				var t0 := _swing(pos, swing)
				var t1 := _swing(pos + nd[1], swing)
				play.call(at + (bi * beats_per_bar + t0) * beat, _midi(nd[0] + transpose), (t1 - t0) * beat)
			pos += nd[1]
		if absf(pos - beats_per_bar) > 0.001:
			push_error("bar %d has %.2f beats" % [bi + 1, pos])


# --- Instruments (all wrap round the loop) ----------------------------------------------------


func _kick(b: PackedFloat32Array, t: float, amp: float) -> void:
	_tone(b, t, 0.3, 125.0, 44.0, amp, "sine", 0.002, 11.0, 0.03, true)
	_tone(b, t, 0.05, 250.0, 120.0, amp * 0.25, "tri", 0.001, 40.0, 0.01, true)  # click, so it reads on small speakers


func _snare(b: PackedFloat32Array, t: float, amp: float) -> void:
	_noise(b, t, 0.2, amp, 6500.0, 3000.0, 800.0, 0.001, 16.0, 0.02, true)
	_tone(b, t, 0.1, 230.0, 170.0, amp * 0.45, "sine", 0.001, 25.0, 0.02, true)


func _hat(b: PackedFloat32Array, t: float, amp: float, open := false) -> void:
	_noise(b, t, 0.3 if open else 0.05, amp, 10000.0, 9000.0, 6500.0, 0.001, 7.0 if open else 60.0, 0.02, true)


func _shaker(b: PackedFloat32Array, t: float, amp: float) -> void:
	_noise(b, t, 0.08, amp, 9000.0, 7000.0, 4500.0, 0.025, 30.0, 0.02, true)


## A brush on a snare: a soft swish of mid noise.
func _brush(b: PackedFloat32Array, t: float, amp: float, length := 0.25) -> void:
	_noise(b, t, length, amp, 4500.0, 2500.0, 1200.0, 0.015, 8.0, 0.05, true)


func _ride(b: PackedFloat32Array, t: float, amp: float) -> void:
	_noise(b, t, 0.4, amp * 0.6, 10000.0, 8000.0, 5500.0, 0.001, 9.0, 0.05, true)
	_tone(b, t, 0.4, 3150.0, 3150.0, amp * 0.18, "sine", 0.001, 9.0, 0.05, true)
	_tone(b, t, 0.4, 4720.0, 4720.0, amp * 0.1, "sine", 0.001, 12.0, 0.05, true)


func _marimba(b: PackedFloat32Array, t: float, f: float, amp: float) -> void:
	_tone(b, t, 0.9, f, f, amp, "sine", 0.002, 6.0, 0.05, true)
	_tone(b, t, 0.25, f * 4.0, f * 4.0, amp * 0.18, "sine", 0.001, 30.0, 0.03, true)
	_tone(b, t, 0.08, f * 9.9, f * 9.9, amp * 0.05, "sine", 0.001, 60.0, 0.02, true)


## Music box: a soft bell with a little pluck at its start (the bright bell and high tine ping it
## had were heard as piercing).
func _music_box(b: PackedFloat32Array, t: float, f: float, amp: float) -> void:
	_soft_bell(b, t, f, amp, 1.2, true)
	_tone(b, t, 0.12, f * 2.0, f * 2.0, amp * 0.1, "tri", 0.003, 25.0, 0.02, true)


## Electric piano: sine tine with tremolo, a quick 2nd harmonic and a soft bark.
func _ep(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_voice(b, t, length + 0.3, f, amp, "sine", 0.004, 1.1, 0.25, 0.0, 0.0, 0.0, 4.2, 0.22)
	_tone(b, t, length * 0.6 + 0.2, f * 2.0, f * 2.0, amp * 0.22, "sine", 0.003, 5.0, 0.1, true)
	_tone(b, t, 0.12, f * 7.0, f * 7.0, amp * 0.04, "sine", 0.001, 45.0, 0.02, true)


func _vibes(b: PackedFloat32Array, t: float, f: float, amp: float) -> void:
	_voice(b, t, 2.4, f, amp, "sine", 0.002, 1.3, 0.3, 0.0, 0.0, 0.0, 5.5, 0.35)
	_tone(b, t, 0.4, f * 4.0, f * 4.0, amp * 0.09, "sine", 0.001, 12.0, 0.05, true)


func _pizz(b: PackedFloat32Array, t: float, f: float, amp: float) -> void:
	_tone(b, t, 0.7, f, f, amp, "tri", 0.003, 5.0, 0.08, true)
	_tone(b, t, 0.4, f * 2.0, f * 2.0, amp * 0.3, "sine", 0.003, 9.0, 0.05, true)


## Upright bass: round low note with a pluck on top so it reads on laptop speakers.
func _upright(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_tone(b, t, length, f, f, amp, "warm", 0.008, 2.2, 0.06, true)
	_tone(b, t, length * 0.5, f * 2.0, f * 2.0, amp * 0.3, "tri", 0.004, 6.0, 0.05, true)
	_noise(b, t, 0.04, amp * 0.25, 1500.0, 600.0, 100.0, 0.001, 50.0, 0.01, true)


## Tuba-ish oom: short reed note, low.
func _tuba(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_voice(b, t, length, f, amp, "reed", 0.015, 2.5, 0.06)


## Flute / whistle: sine with delayed vibrato and a breath of noise.
func _flute(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_voice(b, t, length, f, amp, "sine", 0.06, 0.15, 0.12, 5.2, 0.22, 0.25)
	_voice(b, t, length, f * 2.0, amp * 0.12, "sine", 0.08, 0.3, 0.12)
	_noise(b, t, minf(length, 0.25), amp * 0.12, f * 3.0, f * 2.0, f * 0.8, 0.03, 6.0, 0.08, true)


## Glass lead: very pure, slow attack, wide slow vibrato.
func _glass(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_voice(b, t, length + 0.6, f, amp, "sine", 0.35, 0.12, 0.6, 4.0, 0.18, 0.6)
	_voice(b, t, length + 0.6, f * 2.0, amp * 0.05, "sine", 0.5, 0.4, 0.6)


## Chase lead: reed with vibrato, plus a quiet detuned double.
func _lead(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_voice(b, t, length, f, amp, "reed", 0.02, 0.4, 0.06, 5.8, 0.2, 0.15)
	_voice(b, t, length, f * 1.004, amp * 0.4, "string", 0.03, 0.6, 0.06)


func _string_pad(b: PackedFloat32Array, t: float, f: float, amp: float, length: float) -> void:
	_voice(b, t, length, f, amp, "string", 0.5, 0.0, 0.8, 4.5, 0.08, 0.5)
	_voice(b, t, length, f * 1.005, amp * 0.6, "string", 0.6, 0.0, 0.8)


# --- 1. Snowfall Waltz --------------------------------------------------------------------------
## A gameplay track. 3/4 at 90 BPM, C major. Music box over an oom-pah-pah of pizzicato bass and
## soft chord plucks; the second pass adds a pad and a flute an octave under the music box. The music
## box plays an octave under the tune as written and its snowflakes two under: up where they were
## they were heard as piercing. 32 bars, 64 s.

func _snowfall_waltz() -> PackedFloat32Array:
	var beat := 60.0 / 90.0
	var bar := beat * 3.0
	# [bass, chord notes...]
	var chords := [
		[48, 60, 64, 67], [45, 60, 64, 69], [41, 60, 65, 69], [43, 59, 62, 67],
		[48, 60, 64, 67], [40, 59, 64, 67], [41, 60, 65, 69], [43, 59, 62, 65],
		[45, 60, 64, 69], [41, 60, 65, 69], [40, 60, 64, 67], [43, 59, 62, 67],
		[41, 60, 65, 69], [43, 59, 62, 65], [48, 60, 64, 67], [48, 60, 64, 67],
	]
	var tune := [
		[[76, 2], [79, 1]], [[81, 2], [79, 1]], [[77, 1], [76, 1], [74, 1]], [[74, 3]],
		[[76, 2], [79, 1]], [[83, 2], [81, 1]], [[81, 1], [79, 1], [77, 1]], [[79, 3]],
		[[84, 2], [83, 1]], [[81, 2], [77, 1]], [[79, 1], [76, 1], [72, 1]], [[74, 3]],
		[[81, 1], [79, 1], [77, 1]], [[76, 1], [74, 1], [71, 1]], [[72, 3]], [[-1, 1.5], [67, 0.5], [72, 0.5], [74, 0.5]],
	]
	cur = _buffer(bar * 32)
	for i in 32:
		var c: Array = chords[i % 16]
		var at := i * bar
		var second := i >= 16
		_pizz(cur, at, _midi(c[0]), 0.34)
		for k in [1, 2]:
			for n in range(1, 4):
				_pizz(cur, at + k * beat, _midi(c[n]), 0.07 if not second else 0.05)
		if second:
			for n in range(1, 4):
				_tone(cur, at, bar + 0.8, _midi(c[n]), _midi(c[n]), 0.06, "pad", 0.7, 0.0, 0.8, true)
	_play_bars(tune, 0.0, beat, func(t, f, d): _music_box(cur, t, f * 0.5, 0.2), 3.0)
	_play_bars(tune, 16 * bar, beat, func(t, f, d): _music_box(cur, t, f * 0.5, 0.13), 3.0)
	_play_bars(tune, 16 * bar, beat, func(t, f, d): _flute(cur, t, f * 0.5, 0.11, d), 3.0)
	# A few high snowflake twinkles.
	for i in 32:
		if rng.randf() < 0.35:
			var note: int = [91, 88, 96, 93][rng.randi_range(0, 3)] - 24
			_soft_bell(cur, i * bar + beat * 2.5, _midi(note), 0.03, 1.0, true)
	_reverb(cur, 0.4, 1.0, 0.8)
	return cur


# --- 2. Waddle Parade --------------------------------------------------------------------------
## Bouncy main play loop. 112 BPM, F major. Marimba tune over a tuba oom-pah, off-beat chord stabs,
## kick, clap and shaker; an 8-bar B section with a whistled tune. 24 bars, 51 s.

func _waddle_parade() -> PackedFloat32Array:
	var beat := 60.0 / 112.0
	var bar := beat * 4.0
	# [bass root, bass fifth, stab notes...]
	var F := [41, 36, 57, 60, 65]
	var Dm := [38, 45, 57, 62, 65]
	var Bb := [46, 41, 58, 62, 65]
	var C := [36, 43, 55, 60, 64]
	var C7 := [36, 43, 55, 58, 64]
	var Gm := [43, 38, 55, 58, 62]
	var Am := [45, 40, 57, 60, 64]
	var chords := [F, Dm, Bb, C, F, Dm, Gm, C7, Bb, C, Am, Dm, Gm, C7, F, C7, Bb, C, Am, Dm, Gm, C, F, C7]
	var tune := [
		[[77, .5], [-1, .5], [72, .5], [69, .5], [72, 1], [-1, 1]],
		[[74, .5], [-1, .5], [69, .5], [65, .5], [69, 1], [-1, 1]],
		[[70, .5], [72, .5], [74, .5], [77, .5], [76, .5], [74, .5], [72, 1]],
		[[67, .5], [69, .5], [70, .5], [72, .5], [76, 1], [-1, 1]],
		[[77, .5], [-1, .5], [72, .5], [69, .5], [72, 1], [-1, 1]],
		[[74, .5], [-1, .5], [77, .5], [76, .5], [74, 1], [-1, 1]],
		[[70, .5], [74, .5], [79, .5], [77, .5], [76, .5], [74, .5], [76, .5], [79, .5]],
		[[79, 1.5], [76, .5], [72, 1], [-1, 1]],
		[[74, 1], [77, .5], [74, .5], [70, 1], [-1, 1]],
		[[76, 1], [79, .5], [76, .5], [72, 1], [-1, 1]],
		[[72, .5], [76, .5], [81, .5], [79, .5], [76, 1], [72, 1]],
		[[74, .5], [77, .5], [81, .5], [79, .5], [77, 1], [74, 1]],
		[[82, 1], [81, .5], [79, .5], [77, .5], [79, .5], [74, 1]],
		[[76, .5], [77, .5], [79, .5], [81, .5], [82, 1], [79, 1]],
		[[81, 1], [77, .5], [72, .5], [69, 1], [72, 1]],
		[[77, 1], [-1, 1], [72, .5], [74, .5], [76, 1]],
	]
	var whistle := [
		[[74, 4]], [[76, 4]], [[72, 2], [76, 2]], [[77, 4]],
		[[74, 2], [70, 2]], [[72, 2], [76, 2]], [[77, 2], [81, 2]], [[79, 3], [76, 1]],
	]
	cur = _buffer(bar * 24)
	for i in 24:
		var c: Array = chords[i]
		var at := i * bar
		var b_section := i >= 16
		_tuba(cur, at, _midi(c[0]), 0.36, beat * 0.45)
		_tuba(cur, at + 2.0 * beat, _midi(c[1]), 0.32, beat * 0.45)
		for k in [1, 3]:
			for n in range(2, 5):
				_pizz(cur, at + k * beat, _midi(c[n]), 0.06)
		_kick(cur, at, 0.4)
		_kick(cur, at + 2.0 * beat, 0.32)
		if not b_section:
			for k in [1, 3]:
				_snare(cur, at + k * beat, 0.14)
		for e in 8:
			_shaker(cur, at + e * beat * 0.5, 0.05 if e % 2 == 0 else 0.035)
		if b_section:
			# Marimba broken chords under the whistle.
			var order := [2, 3, 4, 3, 2, 3, 4, 3]
			for e in 8:
				_marimba(cur, at + e * beat * 0.5, _midi(c[order[e]] + 12), 0.08)
	_play_bars(tune, 0.0, beat, func(t, f, d): _marimba(cur, t, f, 0.26))
	_play_bars(whistle, 16 * bar, beat, func(t, f, d): _flute(cur, t, f, 0.2, d))
	_reverb(cur, 0.3, 0.9, 0.8)
	return cur


# --- 3. Aurora -------------------------------------------------------------------------------
## Calm, open play loop (the game has no timer). D major with a Lydian lift; 6 s per chord, no
## drums. Pads, a shimmer, sparse soft bells and wind; a slow glass melody on the second pass. The
## shimmer, bells and melody sit an octave under where they were (heard as piercing). 16 chords, 96 s.

func _aurora() -> PackedFloat32Array:
	var span := 6.0
	# [bass, pad notes...]
	var chords := [
		[38, 57, 61, 64, 66],  # Dmaj9
		[47, 57, 62, 64, 66],  # Bm11
		[43, 59, 61, 62, 66],  # Gmaj7#11
		[45, 57, 59, 64, 66],  # A6sus2
		[42, 57, 61, 64, 69],  # D/F#
		[40, 55, 59, 62, 66],  # Em9
		[43, 59, 62, 66, 69],  # Gmaj9
		[45, 57, 62, 64, 66],  # A6sus4
	]
	var melody := [
		[[78, 3], [76, 3]], [[74, 4], [-1, 2]], [[73, 3], [74, 1.5], [76, 1.5]], [[76, 6]],
		[[81, 3], [78, 3]], [[79, 2], [78, 2], [74, 2]], [[78, 4], [76, 2]], [[-1, 2], [69, 2], [71, 2]],
	]
	var pent := [74, 76, 78, 81, 83, 86, 88, 90]
	cur = _buffer(span * 16)
	for i in 16:
		var c: Array = chords[i % 8]
		var at := i * span
		_tone(cur, at, span + 2.0, _midi(c[0]), _midi(c[0]), 0.2, "warm", 1.5, 0.0, 2.0, true)
		for n in range(1, 5):
			_tone(cur, at, span + 2.5, _midi(c[n]), _midi(c[n]), 0.1, "pad", 2.0, 0.0, 2.5, true)
		_voice(cur, at + 0.5, span + 2.0, _midi(c[4] + 12), 0.02, "sine", 2.5, 0.0, 2.5, 0.0, 0.0, 0.0, 0.3, 0.6)
		for k in 2:
			var note: int = pent[rng.randi_range(0, pent.size() - 1)] - 12
			_soft_bell(cur, at + rng.randf_range(0.5, span - 0.5), _midi(note), 0.06, 1.6, true)
		# Wind: a swell up then down.
		_noise(cur, at, span * 0.5, 0.05, 300.0, 900.0, 150.0, span * 0.5, 0.0, 0.01, true)
		_noise(cur, at + span * 0.5, span * 0.5, 0.05, 900.0, 300.0, 150.0, 0.01, 0.0, span * 0.5, true)
	_play_bars(melody, 8 * span, 1.0, func(t, f, d): _glass(cur, t, f * 0.5, 0.15, d), span)
	_reverb(cur, 0.55, 1.2, 0.84, 0.5)
	return cur


# --- 4. Fishing Hole ---------------------------------------------------------------------------
## Cosy lo-fi jazz shuffle. 84 BPM swung, Bb major: electric piano comping, walking upright bass,
## brushes and ride, vibraphone tune with an answer on the second pass. 16 bars, 46 s.

func _fishing_hole() -> PackedFloat32Array:
	var beat := 60.0 / 84.0
	var bar := beat * 4.0
	var swing := 0.64
	# [bass root, third (semitones), ep voicing...]
	var chords := [
		[46, 4, 62, 65, 69, 72],  # Bbmaj9
		[43, 3, 58, 62, 65, 69],  # Gm9
		[48, 3, 63, 67, 70, 74],  # Cm9
		[41, 4, 63, 67, 69, 74],  # F13
		[38, 3, 60, 64, 65, 69],  # Dm7(9)
		[43, 3, 58, 62, 65, 69],  # Gm9
		[48, 3, 63, 67, 70, 74],  # Cm9
		[41, 4, 63, 67, 69, 74],  # F13
	]
	var tune := [
		[[-1, 1], [74, .5], [77, .5], [81, 1.5], [-1, .5]],
		[[79, .5], [77, .5], [74, 1], [70, 1], [-1, 1]],
		[[-1, .5], [75, .5], [79, .5], [82, .5], [81, 1], [79, 1]],
		[[77, 1.5], [74, .5], [75, 1], [-1, 1]],
		[[-1, 1], [77, .5], [81, .5], [84, 1], [81, 1]],
		[[82, .5], [81, .5], [77, .5], [74, .5], [77, 2]],
		[[75, .5], [74, .5], [72, .5], [70, .5], [67, 1], [70, 1]],
		[[69, 1], [72, .5], [75, .5], [74, 2]],
		[[-1, 2], [77, .5], [74, .5], [70, 1]],
		[[-1, 1], [74, .5], [77, .5], [81, .5], [79, .5], [77, 1]],
		[[79, 2], [75, 1], [-1, 1]],
		[[-1, 1], [72, .5], [74, .5], [75, .5], [77, .5], [81, 1]],
		[[84, 2], [81, 1], [77, 1]],
		[[79, 1.5], [77, .5], [74, 2]],
		[[-1, .5], [67, .5], [70, .5], [74, .5], [75, 1], [74, .5], [72, .5]],
		[[69, 2], [-1, 2]],
	]
	# EP rhythms: [beat, length in beats].
	var comps := [
		[[0.0, 1.4], [1.5, 0.9]],
		[[0.0, 0.9], [2.5, 1.3]],
		[[0.5, 1.0], [2.0, 0.9], [3.5, 0.4]],
		[[0.0, 1.8], [3.0, 0.8]],
	]
	cur = _buffer(bar * 16)
	var sb := func(p: float) -> float: return _swing(p, swing) * beat
	for i in 16:
		var c: Array = chords[i % 8]
		var nxt: Array = chords[(i + 1) % 8]
		var at := i * bar
		# Walking bass: root, third, fifth, approach to the next root.
		var root: int = c[0]
		var walk := [root, root + c[1], root + 7, nxt[0] + (1 if rng.randf() < 0.5 else -1)]
		if rng.randf() < 0.4:
			walk[2] = root + 12 if root < 44 else root - 5
		for k in 4:
			_upright(cur, at + k * beat, _midi(walk[k]), 0.32, beat * 0.95)
		for hit in comps[i % 4]:
			for n in range(2, 6):
				_ep(cur, at + sb.call(hit[0]), _midi(c[n]), 0.06, hit[1] * beat)
		# Drums.
		_kick(cur, at, 0.26)
		_kick(cur, at + sb.call(2.5), 0.2)
		for k in [1, 3]:
			_brush(cur, at + k * beat, 0.09)
		for k in 4:
			_brush(cur, at + k * beat, 0.03, 0.4)
		for p in [0.0, 1.0, 1.5, 2.0, 3.0, 3.5]:
			_ride(cur, at + sb.call(p), 0.05 if fmod(p, 1.0) == 0.0 else 0.035)
	_play_bars(tune, 0.0, beat, func(t, f, d): _vibes(cur, t, f, 0.17), 4.0, swing)
	# Vinyl crackle, very quiet.
	for k in int(cur.size() / float(RATE) * 6.0):
		_noise(cur, rng.randf() * cur.size() / RATE, 0.003, rng.randf_range(0.02, 0.06), 6000.0, 4000.0, 1500.0, 0.0005, 0.0, 0.002, true)
	_reverb(cur, 0.35, 1.0, 0.82, 0.45)
	return cur


# --- 5. Last Mitten ----------------------------------------------------------------------------
## Tense but friendly chase for late levels or the last life. 138 BPM, D minor: pulsing bass,
## 16th-note arpeggio, kick, snare and hats; a reed lead from bar 9, doubled an octave down from
## bar 17 with strings (an octave up was heard as piercing). 24 bars, 42 s.

func _last_mitten() -> PackedFloat32Array:
	var beat := 60.0 / 138.0
	var bar := beat * 4.0
	var step := beat / 4.0
	# [bass, arp notes...]
	var Dm := [38, 62, 65, 69, 74]
	var Bb := [34, 62, 65, 70, 74]
	var F := [41, 60, 65, 69, 72]
	var C := [36, 60, 64, 67, 72]
	var Gm := [43, 62, 67, 70, 74]
	var A := [45, 61, 64, 69, 73]
	var chords := [Dm, Bb, F, C, Dm, Bb, Gm, A]
	var tune := [
		[[74, .5], [77, .5], [81, 1], [79, .5], [77, .5], [76, .5], [77, .5]],
		[[74, 1.5], [70, .5], [74, 1], [77, 1]],
		[[72, .5], [77, .5], [81, 1], [84, 1], [81, 1]],
		[[79, 2], [76, 1], [72, 1]],
		[[74, .5], [77, .5], [81, 1], [82, .5], [81, .5], [79, .5], [77, .5]],
		[[77, 1], [74, 1], [70, 1], [74, 1]],
		[[79, 1], [82, 1], [81, .5], [79, .5], [77, .5], [76, .5]],
		[[76, 2], [73, 1], [69, 1]],
	]
	var arp_order := [1, 2, 3, 4, 3, 2, 3, 4, 1, 2, 3, 4, 3, 2, 1, 2]
	var bass_oct := [0, 0, 12, 0, 0, 12, 0, 7]
	cur = _buffer(bar * 24)
	for i in 24:
		var c: Array = chords[i % 8]
		var at := i * bar
		var section := i / 8
		for e in 8:
			_voice(cur, at + e * beat * 0.5, beat * 0.42, _midi(c[0] + bass_oct[e]), 0.24 if e % 2 == 0 else 0.18, "reed", 0.005, 4.0, 0.03)
		for s in 16:
			_pluck(cur, at + s * step, _midi(c[arp_order[s]] + (12 if section == 2 else 0)), 0.07 if s % 4 == 0 else 0.045, 0.3, true)
		_kick(cur, at, 0.45)
		_kick(cur, at + 2.0 * beat, 0.45)
		if section > 0:
			_kick(cur, at + 2.5 * beat, 0.3)
		for k in [1, 3]:
			_snare(cur, at + k * beat, 0.2)
		for e in 8:
			_hat(cur, at + e * beat * 0.5, 0.06 if e % 2 == 1 else 0.035, e == 7 and section > 0)
		if i % 8 == 7:
			for s in [12, 13, 14, 15]:
				_snare(cur, at + s * step, 0.08 + 0.03 * (s - 12))
		if section > 0:
			for n in range(1, 4):
				_string_pad(cur, at, _midi(c[n] - 12), 0.045, bar + 0.4)
	_play_bars(tune, 8 * bar, beat, func(t, f, d): _lead(cur, t, f, 0.15, d))
	_play_bars(tune, 16 * bar, beat, func(t, f, d): _lead(cur, t, f, 0.12, d))
	_play_bars(tune, 16 * bar, beat, func(t, f, d): _lead(cur, t, f * 0.5, 0.06, d))
	_reverb(cur, 0.28, 0.9, 0.8)
	return cur


# --- 6. The Old Bull ----------------------------------------------------------------------------
## Stage 4's boss. A heavy galumphing march in D minor at 96 BPM: tuba on every beat, a kick and
## a floor tom stomping with him, a reed lead with a brass-like double, and a string pad on the
## second pass. 16 bars, 40 s.

func _boss_bull() -> PackedFloat32Array:
	var beat := 60.0 / 96.0
	var bar := beat * 4.0
	# [bass, chord notes...]
	var Dm := [38, 57, 62, 65]
	var Bb := [34, 58, 62, 65]
	var Gm := [43, 58, 62, 67]
	var A := [45, 57, 61, 64]
	var chords := [Dm, Dm, Bb, A, Dm, Gm, Bb, A]
	var tune := [
		[[62, 1], [62, .5], [65, .5], [69, 1.5], [67, .5]],
		[[65, 1], [64, 1], [62, 2]],
		[[70, 1.5], [69, .5], [67, 1], [65, 1]],
		[[64, 1], [61, 1], [57, 2]],
		[[62, 1], [65, 1], [69, 1], [74, 1]],
		[[72, 1.5], [70, .5], [67, 2]],
		[[70, 1], [69, 1], [67, .5], [65, .5], [62, 1]],
		[[61, 2], [64, 1], [57, 1]],
	]
	cur = _buffer(bar * 16)
	for i in 16:
		var c: Array = chords[i % 8]
		var at := i * bar
		var second := i >= 8
		for k in 4:
			_tuba(cur, at + k * beat, _midi(c[0] + (12 if k == 2 else 0)), 0.34 if k % 2 == 0 else 0.26, beat * 0.5)
			_kick(cur, at + k * beat, 0.42 if k % 2 == 0 else 0.3)
		for k in [1, 3]:
			_tone(cur, at + k * beat, 0.35, 140.0, 80.0, 0.3, "sine", 0.002, 9.0, 0.04, true)  # floor tom
			for n in range(1, 4):
				_pizz(cur, at + (k + 0.5) * beat, _midi(c[n] - 12), 0.05)
		for e in 8:
			_shaker(cur, at + e * beat * 0.5, 0.03)
		if second:
			for n in range(1, 4):
				_string_pad(cur, at, _midi(c[n] - 12), 0.05, bar + 0.4)
	_play_bars(tune, 0.0, beat, func(t, f, d): _lead(cur, t, f * 0.5, 0.2, d))
	_play_bars(tune, 8 * bar, beat, func(t, f, d): _lead(cur, t, f * 0.5, 0.18, d))
	_play_bars(tune, 8 * bar, beat, func(t, f, d): _lead(cur, t, f, 0.08, d))
	_reverb(cur, 0.22, 0.9, 0.78)
	return cur


# --- 7. The Leopard Seal ------------------------------------------------------------------------
## Stage 8's boss. Something hunting under the ice: E minor with a flat second (Phrygian) at
## 120 BPM. A low drone, a pizzicato ostinato in eighths, ticking hats, marimba stabs, and a glass
## lead (an octave under the tune as written) that leans on the flat second. 16 bars, 32 s.

func _boss_leopard() -> PackedFloat32Array:
	var beat := 60.0 / 120.0
	var bar := beat * 4.0
	var roots := [40, 40, 41, 40, 40, 43, 41, 40]
	var ostinato := [52, 55, 53, 55, 52, 59, 53, 55]
	var tune := [
		[[-1, 2], [76, 1], [77, 1]],
		[[76, 3], [-1, 1]],
		[[-1, 1], [79, .5], [77, .5], [76, 1], [74, 1]],
		[[71, 3], [-1, 1]],
		[[-1, 2], [83, 1], [84, 1]],
		[[83, 1.5], [79, .5], [77, 2]],
		[[76, 1], [77, 1], [79, 1], [77, 1]],
		[[76, 4]],
	]
	cur = _buffer(bar * 16)
	for i in 16:
		var at := i * bar
		var root: int = roots[i % 8]
		var second := i >= 8
		_tone(cur, at, bar + 0.6, _midi(root - 12), _midi(root - 12), 0.22, "warm", 0.3, 0.0, 0.6, true)
		for e in 8:
			_pizz(cur, at + e * beat * 0.5, _midi(ostinato[e] + (root - 40)), 0.09 if e % 2 == 0 else 0.06)
			_hat(cur, at + e * beat * 0.5, 0.04 if e % 2 == 1 else 0.025)
		_kick(cur, at, 0.35)
		if i % 2 == 1:
			_kick(cur, at + 2.5 * beat, 0.28)
		if second:
			_snare(cur, at + 3.0 * beat, 0.12)
			_marimba(cur, at + 1.5 * beat, _midi(root + 24), 0.1)
			_marimba(cur, at + 1.5 * beat, _midi(root + 25), 0.06)
	_play_bars(tune, 4 * bar, beat, func(t, f, d): _glass(cur, t, f * 0.5, 0.14, d))
	_play_bars(tune, 12 * bar, beat, func(t, f, d): _glass(cur, t, f * 0.5, 0.15, d))
	_reverb(cur, 0.3, 1.0, 0.82)
	return cur


# --- 8. The Storm --------------------------------------------------------------------------------
## Stage 12's boss, the finale. C minor at 150 BPM, driving: sixteenth plucks, a kick on every beat,
## snare on two and four with fills, a reed bass in eighths, a wind of filtered noise rising over
## each four bars, and a lead with a low double on the second pass. 24 bars, 38 s.

func _boss_storm() -> PackedFloat32Array:
	var beat := 60.0 / 150.0
	var bar := beat * 4.0
	var step := beat / 4.0
	var Cm := [36, 60, 63, 67, 72]
	var Ab := [32, 60, 63, 68, 72]
	var Eb := [39, 58, 63, 67, 70]
	var Bb := [34, 58, 62, 65, 70]
	var G := [43, 59, 62, 67, 71]
	var chords := [Cm, Ab, Eb, Bb, Cm, Ab, Bb, G]
	var tune := [
		[[72, 1], [75, 1], [79, 1.5], [77, .5]],
		[[75, 1], [72, 1], [68, 2]],
		[[70, 1], [75, 1], [79, 1], [82, 1]],
		[[79, 2], [77, 1], [74, 1]],
		[[72, .5], [75, .5], [79, 1], [84, 1.5], [82, .5]],
		[[80, 1], [79, 1], [75, 2]],
		[[77, 1], [79, 1], [80, .5], [79, .5], [77, 1]],
		[[74, 2], [71, 1], [67, 1]],
	]
	var arp := [1, 2, 3, 4, 3, 2, 3, 4, 1, 2, 3, 4, 3, 4, 3, 2]
	cur = _buffer(bar * 24)
	for i in 24:
		var c: Array = chords[i % 8]
		var at := i * bar
		var section := i / 8
		for e in 8:
			_voice(cur, at + e * beat * 0.5, beat * 0.4, _midi(c[0] + (12 if e % 4 == 2 else 0)), 0.22, "reed", 0.005, 4.0, 0.03)
		for s in 16:
			_pluck(cur, at + s * step, _midi(c[arp[s]]), 0.06 if s % 4 == 0 else 0.04, 0.25, true)
		for k in 4:
			_kick(cur, at + k * beat, 0.42)
		for k in [1, 3]:
			_snare(cur, at + k * beat, 0.2)
		for e in 8:
			_hat(cur, at + e * beat * 0.5, 0.05 if e % 2 == 1 else 0.03)
		if i % 4 == 3:
			for s in [12, 13, 14, 15]:
				_snare(cur, at + s * step, 0.07 + 0.03 * (s - 12))
		if i % 4 == 0:
			_noise(cur, at, bar * 4.0, 0.06, 400.0, 3000.0, 200.0, bar * 3.0, 0.0, bar * 0.8, true)
		if section > 0:
			for n in range(1, 4):
				_string_pad(cur, at, _midi(c[n] - 12), 0.04, bar + 0.3)
	_play_bars(tune, 8 * bar, beat, func(t, f, d): _lead(cur, t, f, 0.15, d))
	_play_bars(tune, 16 * bar, beat, func(t, f, d): _lead(cur, t, f, 0.13, d))
	_play_bars(tune, 16 * bar, beat, func(t, f, d): _lead(cur, t, f * 0.5, 0.05, d))
	_reverb(cur, 0.25, 0.85, 0.78)
	return cur


# --- 9. Deep Floe ------------------------------------------------------------------------------
## Endless's own track: a long drift out on the pack. A minor at 104 BPM: a marimba arpeggio in
## eighths over an upright bass and a soft kick, brush and shaker; a music box takes the tune on
## the second eight bars, and a flute a new one over strings on the last eight. 24 bars, 55 s.

func _deep_floe() -> PackedFloat32Array:
	var beat := 60.0 / 104.0
	var bar := beat * 4.0
	# [bass, chord notes...]
	var Am := [45, 57, 60, 64]
	var F := [41, 57, 60, 65]
	var C := [48, 55, 60, 64]
	var G := [43, 55, 59, 62]
	var E := [40, 56, 59, 64]
	var chords := [Am, F, C, G, Am, F, G, E, Am, F, C, G, Am, F, G, E, F, G, Am, Am, F, G, C, E]
	var tune := [
		[[76, 1], [72, .5], [69, .5], [72, 1], [76, 1]],
		[[77, 1.5], [76, .5], [72, 2]],
		[[67, 1], [72, 1], [76, 1], [79, 1]],
		[[79, 1.5], [77, .5], [74, 2]],
		[[76, 1], [72, .5], [69, .5], [72, 1], [76, .5], [77, .5]],
		[[81, 2], [77, 1], [72, 1]],
		[[79, 1], [77, 1], [74, 1], [71, 1]],
		[[68, 2], [71, 1], [-1, 1]],
	]
	var flute := [
		[[72, 2], [77, 2]], [[79, 3], [74, 1]], [[76, 4]], [[72, 2], [69, 2]],
		[[77, 2], [81, 2]], [[79, 2], [83, 2]], [[84, 3], [79, 1]], [[80, 2], [76, 2]],
	]
	var order := [1, 2, 3, 2, 1, 2, 3, 2]
	cur = _buffer(bar * 24)
	for i in 24:
		var c: Array = chords[i]
		var at := i * bar
		var last := i >= 16
		_upright(cur, at, _midi(c[0]), 0.34, beat * 1.8)
		_upright(cur, at + 2.0 * beat, _midi(c[0] + 7), 0.28, beat * 1.6)
		for e in 8:
			_marimba(cur, at + e * beat * 0.5, _midi(c[order[e]] + 12), 0.1 if e % 2 == 0 else 0.07)
			_shaker(cur, at + e * beat * 0.5, 0.04 if e % 2 == 0 else 0.028)
		_kick(cur, at, 0.34)
		_kick(cur, at + 2.5 * beat, 0.24)
		for k in [1, 3]:
			_brush(cur, at + k * beat, 0.1)
		if last:
			for n in range(1, 4):
				_string_pad(cur, at, _midi(c[n] - 12), 0.045, bar + 0.4)
	_play_bars(tune, 8 * bar, beat, func(t, f, d): _music_box(cur, t, f, 0.14))
	_play_bars(flute, 16 * bar, beat, func(t, f, d): _flute(cur, t, f, 0.16, d))
	_reverb(cur, 0.35, 1.0, 0.82)
	return cur


# --- Tension stems -----------------------------------------------------------------------------
## `bars` bars of `per_bar` beats at `beat` seconds: a low tom pulsing in eighths (accented on the
## beat), ticking sixteenth hats and a breath of noise rising over the stem. `heart` makes it a
## slow heartbeat instead (two thumps a beat, no hats), for the Aurora, which has no drums.
func _tension(beat: float, per_bar: int, bars: int, swing := 0.5, heart := false) -> PackedFloat32Array:
	var beats := per_bar * bars
	var length := beat * beats
	cur = _buffer(length)
	for k in beats:
		var at := k * beat
		if heart:
			_tone(cur, at, 0.3, 90.0, 50.0, 0.5, "sine", 0.004, 10.0, 0.04, true)
			_tone(cur, at + 0.22, 0.3, 80.0, 45.0, 0.35, "sine", 0.004, 10.0, 0.04, true)
			continue
		var down := k % per_bar == 0
		for half in 2:
			var t := at + (_swing(k + half * 0.5, swing) - k) * beat
			_tone(cur, t, 0.25, 120.0, 60.0, (0.42 if down else 0.32) if half == 0 else 0.2, "sine", 0.002, 12.0, 0.03, true)
		for q in 4:
			_hat(cur, at + (_swing(k + q * 0.25, swing) - k) * beat, 0.05 if q == 2 else 0.03)
	_noise(cur, 0.0, length, 0.06, 300.0, 1800.0, 150.0, length * 0.8, 0.0, length * 0.15, true)
	_reverb(cur, 0.15, 0.8, 0.75)
	return cur
