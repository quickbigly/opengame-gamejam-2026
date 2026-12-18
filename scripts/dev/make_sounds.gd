extends SceneTree
## Writes every sound effect and the menu music loop to res://audio/ as 16-bit mono WAV files, and prints
## each file's peak and RMS level. Everything is synthesised here from simple waves and filtered
## noise; nothing is sampled from anywhere else. Seeded, so a rerun writes the same files.
##   dev -Sounds
##
## Music loops carry a WAV "smpl" loop point, so Godot's importer ("Detect From WAV") loops them.
## Notes that ring past a loop's end wrap round to its start, so the seam is silent.

const RATE := 22050
const OUT_DIR := "res://audio"
## Peak level each file is normalised to, in dBFS. Playback levels are set in Audio.
const SFX_PEAK_DB := -3.0
const UI_PEAK_DB := -6.0
const MUSIC_PEAK_DB := -4.0
## The softening every effect gets before it's normalised (_soften): a dip where ears are most
## sensitive, a gentle shelf and roll-off over the top, and a slow-release compressor that looks a
## little ahead, so a transient is rounded rather than spiking. Picked by meter (SoundMeter); see
## the report `dev -Sounds` prints.
const PRESENCE_HZ := 3200.0
const PRESENCE_DB := -4.5
const SHELF_HZ := 6000.0
const SHELF_DB := -6.0
const ROLL_OFF_HZ := 8500.0
## The music's finishing chain (_finish_music): the same idea as the effects', set darker, since
## a loop sounds for minutes under them.
const MUSIC_PRESENCE_HZ := 2800.0
const MUSIC_PRESENCE_DB := -6.0
const MUSIC_SHELF_HZ := 4000.0
const MUSIC_SHELF_DB := -6.0
const MUSIC_ROLL_OFF_HZ := 6000.0
## Compressor: threshold below the peak, ratio, soft knee width, attack, release and look-ahead.
const COMP_THRESHOLD_DB := -20.0
const COMP_RATIO := 3.0
const COMP_KNEE_DB := 10.0
const COMP_ATTACK := 0.002
const COMP_RELEASE := 0.09
const COMP_LOOKAHEAD := 0.003
## No envelope in an effect starts faster than this, in seconds (the old 0.5-1 ms attacks clicked).
## Music (here and in make_music.gd) keeps its own attacks.
const MIN_ATTACK := 0.004

const SoundMeter := preload("res://scripts/dev/sound_meter.gd")
## The random state after each effect remade since the rest were settled, as the old version left
## it, so the effects after it keep their exact noise (and stay byte-identical).
const RNG_AFTER := {"wall_start": 6381666717926022725, "capture": 6612171674907608655}

var rng := RandomNumberGenerator.new()
## The shortest attack the builders allow right now: MIN_ATTACK while making effects, else 0.
var _attack_floor := 0.0


func _initialize() -> void:
	rng.seed = 20261119
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var rows: Array[String] = []
	var meters: Array[String] = []
	var sounds := {
		"ui_move": _ui_move, "ui_select": _ui_select, "ui_back": _ui_back,
		"wall_start": _wall_start, "turn": _turn, "blocked": _blocked, "snap": _snap,
		"capture": _capture, "break": _break, "shield": _shield, "lock": _lock, "split": _split,
		"freeze": _freeze, "repel": _repel, "level_up": _level_up, "clear": _clear,
		"game_over": _game_over, "victory": _victory, "pick": _pick,
		# Added with the feature plan, after the first 19 so those stay byte-identical.
		"near_miss": _near_miss, "combo": _combo, "whistle": _whistle, "blizzard": _blizzard,
		"banish": _banish, "goal": _goal, "plop": _plop,
		# Phase 2, after the rest so they stay byte-identical: a voice for each new creature,
		# the hazards and the new actives.
		"voice_skater": _voice_skater, "voice_shy": _voice_shy, "voice_chick": _voice_chick,
		"voice_pair": _voice_pair, "voice_hopper": _voice_hopper, "voice_egg": _voice_egg,
		"voice_emperor": _voice_emperor, "voice_seal": _voice_seal, "voice_krill": _voice_krill,
		"leopard_warn": _leopard_warn, "leopard_surface": _leopard_surface, "crumble": _crumble,
		"fish": _fish, "tether_snap": _tether_snap, "wind": _wind, "net": _net,
		"ice_block": _ice_block, "swap": _swap, "rewind": _rewind,
		# Phase 3, after the rest so they stay byte-identical: the Old Bull and the Storm.
		"voice_bull": _voice_bull, "bull_push": _bull_push, "storm_warn": _storm_warn, "storm_sink": _storm_sink,
		# Phase 6, after the rest so they stay byte-identical: the five creatures that had no
		# voice, the sea far off, and the stinger on the last huddle.
		"voice_basic": _voice_basic, "voice_swift": _voice_swift, "voice_big": _voice_big,
		"voice_splitter": _voice_splitter, "voice_drifter": _voice_drifter,
		"ice_far": _ice_far, "whale": _whale, "stinger": _stinger,
	}
	_attack_floor = MIN_ATTACK
	for sound_name in sounds:
		var samples: PackedFloat32Array = sounds[sound_name].call()
		var peak_db := UI_PEAK_DB if sound_name.begins_with("ui_") else SFX_PEAK_DB
		_soften(samples)
		_normalize(samples, peak_db)
		_fade_edges(samples)
		rows.append(_write(sound_name, samples, false))
		if RNG_AFTER.has(sound_name):
			rng.state = RNG_AFTER[sound_name]
		meters.append(SoundMeter.row(sound_name, samples, RATE))
	_attack_floor = 0.0
	# The gameplay tracks are made by make_music.gd, which `dev -Sounds` runs next. The menu loop
	# starts from the random state the first set of effects left behind, so it keeps its notes.
	rng.state = -8556388782026763663
	var started := Time.get_ticks_msec()
	var samples := _music_menu()
	_finish_music(samples)
	_normalize(samples, MUSIC_PEAK_DB)
	rows.append(_write("music_menu", samples, true) + "   (%.1f s to render)" % ((Time.get_ticks_msec() - started) / 1000.0))
	print("file                 length    peak dBFS   RMS dBFS")
	for row in rows:
		print(row)
	print("
Effects, metered as written (loud50: loudest 50 ms above 120 Hz, what Audio.LEVELS match):")
	print(SoundMeter.header())
	for row in meters:
		print(row)
	quit()


# --- Building blocks --------------------------------------------------------------------------


func _buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


static func _midi(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


## Adds a tone that glides from f0 to f1 (exponentially) over its length. The envelope is a linear
## attack, an exponential decay at `decay` per second, and a linear release over the last
## `release` seconds. With `wrap`, samples past the buffer's end land at its start (for loops).
## Waves: "sine", "tri", "warm" (sine with soft odd harmonics), "pad" (three detuned sines).
func _tone(b: PackedFloat32Array, start: float, length: float, f0: float, f1: float, amp: float, wave := "sine", attack := 0.004, decay := 0.0, release := 0.01, wrap := false) -> void:
	attack = maxf(attack, _attack_floor)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var size := b.size()
	var phase := 0.0
	var phase2 := 0.0
	var phase3 := 0.0
	var ratio := f1 / f0
	var wave_id := ["sine", "tri", "warm", "pad"].find(wave)
	for i in n:
		var index := i0 + i
		if index >= size:
			if not wrap:
				return
			index %= size
		var t := float(i) / RATE
		var f := f0 * pow(ratio, t / length) if ratio != 1.0 else f0
		phase += f / RATE
		var s: float
		match wave_id:
			0:
				s = sin(TAU * phase)
			1:
				s = 4.0 * absf(fposmod(phase, 1.0) - 0.5) - 1.0
			2:
				s = sin(TAU * phase) + 0.22 * sin(3.0 * TAU * phase) + 0.08 * sin(5.0 * TAU * phase)
			_:
				phase2 += f * 1.0035 / RATE
				phase3 += f * 0.9968 / RATE
				s = (sin(TAU * phase) + 0.7 * sin(TAU * phase2) + 0.7 * sin(TAU * phase3) + 0.18 * sin(2.0 * TAU * phase)) * 0.38
		var env := 1.0
		if t < attack:
			env = t / attack
		if decay > 0.0:
			env *= exp(-decay * t)
		var left := length - t
		if left < release:
			env *= left / release
		b[index] += s * amp * env


## Adds filtered noise. The low-pass cutoff glides from lp0 to lp1 Hz; hp (Hz, 0 for none) takes
## out the lows. Same envelope as _tone.
func _noise(b: PackedFloat32Array, start: float, length: float, amp: float, lp0: float, lp1: float, hp := 0.0, attack := 0.002, decay := 0.0, release := 0.01, wrap := false) -> void:
	attack = maxf(attack, _attack_floor)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var size := b.size()
	var low := 0.0
	var high_state := 0.0
	var hp_a := 0.0 if hp <= 0.0 else exp(-TAU * hp / RATE)
	for i in n:
		var index := i0 + i
		if index >= size:
			if not wrap:
				return
			index %= size
		var t := float(i) / RATE
		var cutoff := lp0 * pow(lp1 / lp0, t / length)
		var a := 1.0 - exp(-TAU * cutoff / RATE)
		low += a * (rng.randf_range(-1.0, 1.0) - low)
		var s := low
		if hp > 0.0:
			high_state = hp_a * high_state + (1.0 - hp_a) * low
			s = low - high_state
		var env := 1.0
		if t < attack:
			env = t / attack
		if decay > 0.0:
			env *= exp(-decay * t)
		var left := length - t
		if left < release:
			env *= left / release
		b[index] += s * amp * env


## A bell: inharmonic sine partials, each decaying faster the higher it is.
func _bell(b: PackedFloat32Array, start: float, freq: float, amp: float, length := 1.2, wrap := false) -> void:
	var partials := [[1.0, 1.0, 3.0], [2.0, 0.35, 5.0], [3.01, 0.18, 8.0], [4.17, 0.08, 12.0]]
	for p in partials:
		_tone(b, start, length, freq * p[0], freq * p[0], amp * p[1], "sine", 0.002, p[2], 0.05, wrap)


## A soft bell for music: harmonic partials only (no inharmonic 3rd and 4th that ring shrill), its
## octave quiet, and it dies away in about a second. The effects' _bell was heard as piercing in the
## music, under and over the effects.
func _soft_bell(b: PackedFloat32Array, start: float, freq: float, amp: float, length := 1.0, wrap := false) -> void:
	_tone(b, start, length, freq, freq, amp, "sine", 0.004, 4.5, 0.08, wrap)
	_tone(b, start, length * 0.5, freq * 2.0, freq * 2.0, amp * 0.12, "sine", 0.004, 9.0, 0.05, wrap)


## The finishing chain every music loop goes through: a dip where ears are sharpest, a shelf off
## the top and a low-pass, so nothing in a loop rings out over the effects. Run round the loop
## (over two copies, keeping the second) so the filters carry across the seam.
func _finish_music(b: PackedFloat32Array) -> void:
	var twice := b.duplicate()
	twice.append_array(b)
	_eq(twice, "peak", MUSIC_PRESENCE_HZ, 0.8, MUSIC_PRESENCE_DB)
	_eq(twice, "shelf", MUSIC_SHELF_HZ, 0.7071, MUSIC_SHELF_DB)
	_eq(twice, "low", MUSIC_ROLL_OFF_HZ, 0.7071, 0.0)
	for i in b.size():
		b[i] = twice[b.size() + i]


## A plucked note: a triangle that dies away quickly.
func _pluck(b: PackedFloat32Array, start: float, freq: float, amp: float, length := 0.5, wrap := false) -> void:
	_tone(b, start, length, freq, freq, amp, "tri", 0.003, 7.0, 0.05, wrap)
	_tone(b, start, length, freq * 2.0, freq * 2.0, amp * 0.25, "sine", 0.003, 12.0, 0.05, wrap)


## A voice with optional vibrato (delayed, in semitones) and tremolo. Always wraps (loops).
## Waves: "sine", "tri", "reed" (soft square: odd harmonics), "string" (soft saw).
func _voice(b: PackedFloat32Array, start: float, length: float, freq: float, amp: float, wave := "sine", attack := 0.01, decay := 0.0, release := 0.05, vib_hz := 0.0, vib_st := 0.0, vib_delay := 0.0, trem_hz := 0.0, trem_depth := 0.0) -> void:
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var size := b.size()
	var phase := 0.0
	var wave_id := ["sine", "tri", "reed", "string"].find(wave)
	for i in n:
		var index := (i0 + i) % size
		var t := float(i) / RATE
		var f := freq
		if vib_st > 0.0 and t > vib_delay:
			f *= 1.0 + 0.05776 * vib_st * minf(1.0, (t - vib_delay) / 0.4) * sin(TAU * vib_hz * t)
		phase += f / RATE
		var p := TAU * phase
		var s: float
		match wave_id:
			0:
				s = sin(p)
			1:
				s = 4.0 * absf(fposmod(phase, 1.0) - 0.5) - 1.0
			2:
				s = sin(p) + 0.3 * sin(3.0 * p) + 0.14 * sin(5.0 * p) + 0.06 * sin(7.0 * p)
			_:
				s = sin(p) + 0.42 * sin(2.0 * p) + 0.22 * sin(3.0 * p) + 0.1 * sin(4.0 * p)
		var env := 1.0
		if t < attack:
			env = t / attack
		if decay > 0.0:
			env *= exp(-decay * t)
		var left := length - t
		if left < release:
			env *= left / release
		if trem_depth > 0.0:
			env *= 1.0 - trem_depth * (0.5 + 0.5 * sin(TAU * trem_hz * t))
		b[index] += s * amp * env


## Freeverb-style mono reverb (4 combs, 4 allpasses) added under the mix. The input is high-passed
## so bass stays dry. For a loop (`wrap`) it starts a few seconds before the loop's end and runs
## on through the loop, so the tail from the end rings over the start and the seam stays smooth.
## A one-shot starts clean, and needs silence at its end for the tail.
func _reverb(b: PackedFloat32Array, mix: float, room := 1.0, feedback := 0.84, damp := 0.3, wrap := true) -> void:
	var n := b.size()
	var comb_len: Array[int] = []
	for base in [1116, 1188, 1277, 1356]:
		comb_len.append(int(base * 0.5 * room))
	var ap_len: Array[int] = [278, 220, 170, 112]
	var offs: Array[int] = []
	var total := 0
	for l in comb_len + ap_len:
		offs.append(total)
		total += l
	var mem := PackedFloat32Array()
	mem.resize(total)
	var idx: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
	var filt: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var wet := PackedFloat32Array()
	wet.resize(n)
	var hp_a := exp(-TAU * 250.0 / RATE)
	var hp := 0.0
	var lead := mini(n, int(4.0 * RATE)) if wrap else 0
	for j in n + lead:
		var i := (j - lead + n) % n
		var x := b[i]
		hp = hp_a * hp + (1.0 - hp_a) * x
		var inp := (x - hp) * 0.2
		var out := 0.0
		for c in 4:
			var at := offs[c] + idx[c]
			var y := mem[at]
			filt[c] = y * (1.0 - damp) + filt[c] * damp
			mem[at] = inp + filt[c] * feedback
			idx[c] = (idx[c] + 1) % comb_len[c]
			out += y
		for a in 4:
			var at := offs[4 + a] + idx[4 + a]
			var buf := mem[at]
			var y := buf - out
			mem[at] = out + buf * 0.5
			idx[4 + a] = (idx[4 + a] + 1) % ap_len[a]
			out = y
		if j >= lead:
			wet[i] = out
	for i in n:
		b[i] += wet[i] * mix


func _normalize(b: PackedFloat32Array, peak_db: float) -> void:
	var peak := 0.0
	for s in b:
		peak = maxf(peak, absf(s))
	if peak <= 0.0:
		return
	var gain := db_to_linear(peak_db) / peak
	for i in b.size():
		b[i] *= gain


## 2 ms fades at both ends, so no one-shot clicks on start or stop.
func _fade_edges(b: PackedFloat32Array) -> void:
	var n := mini(int(0.002 * RATE), b.size() / 2)
	for i in n:
		var g := float(i) / n
		b[i] *= g
		b[b.size() - 1 - i] *= g


## Writes a 16-bit mono WAV (with a smpl loop chunk if `loop`) and returns its report row.
func _write(sound_name: String, b: PackedFloat32Array, loop: bool) -> String:
	var pcm := PackedByteArray()
	pcm.resize(b.size() * 2)
	var peak := 0.0
	var sum := 0.0
	for i in b.size():
		var s := clampf(b[i], -1.0, 1.0)
		peak = maxf(peak, absf(s))
		sum += s * s
		pcm.encode_s16(i * 2, roundi(s * 32767.0))
	var chunks := PackedByteArray()
	var fmt := PackedByteArray()
	fmt.resize(16)
	fmt.encode_u16(0, 1)  # PCM
	fmt.encode_u16(2, 1)  # mono
	fmt.encode_u32(4, RATE)
	fmt.encode_u32(8, RATE * 2)
	fmt.encode_u16(12, 2)
	fmt.encode_u16(14, 16)
	chunks.append_array(_chunk("fmt ", fmt))
	if loop:
		var smpl := PackedByteArray()
		smpl.resize(60)
		smpl.encode_u32(8, int(1e9 / RATE))  # sample period, ns
		smpl.encode_u32(12, 60)  # MIDI unity note
		smpl.encode_u32(28, 1)  # one loop
		smpl.encode_u32(36 + 4, 0)  # loop type: forward
		smpl.encode_u32(36 + 8, 0)  # start
		smpl.encode_u32(36 + 12, b.size() - 1)  # end (inclusive)
		chunks.append_array(_chunk("smpl", smpl))
	chunks.append_array(_chunk("data", pcm))
	var file := FileAccess.open("%s/%s.wav" % [OUT_DIR, sound_name], FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(4 + chunks.size())
	file.store_buffer("WAVE".to_ascii_buffer())
	file.store_buffer(chunks)
	file.close()
	var rms := sqrt(sum / maxf(1.0, b.size()))
	return "%-20s %6.2f s   %8.1f   %8.1f" % [sound_name + ".wav", b.size() / float(RATE), linear_to_db(peak), linear_to_db(rms)]


static func _chunk(id: String, body: PackedByteArray) -> PackedByteArray:
	var out := id.to_ascii_buffer()
	var size := PackedByteArray()
	size.resize(4)
	size.encode_u32(0, body.size())
	out.append_array(size)
	out.append_array(body)
	if body.size() % 2 == 1:
		out.append(0)
	return out


# --- Effect building blocks -------------------------------------------------------------------
# The effects are snow, ice and penguins: crunching snow, packed-snow thumps, ice tinks, kalimba
# notes, penguin honks and chick peeps, a bucket, a foghorn and a music box.


## A gliding voice for one-shots: the pitch moves from f0 to f1 (evenly in pitch when `bend` is 1;
## above 1 it holds f0 longer, below 1 it moves early), with optional vibrato in semitones.
## Waves as _voice: "sine", "tri", "reed", "string".
func _sweep(b: PackedFloat32Array, start: float, length: float, f0: float, f1: float, amp: float, wave := "sine", attack := 0.005, decay := 0.0, release := 0.02, bend := 1.0, vib_hz := 0.0, vib_st := 0.0) -> void:
	attack = maxf(attack, _attack_floor)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var size := b.size()
	var phase := 0.0
	var ratio := f1 / f0
	var wave_id := ["sine", "tri", "reed", "string"].find(wave)
	for i in n:
		var index := i0 + i
		if index >= size:
			return
		var t := float(i) / RATE
		var f := f0 * pow(ratio, pow(t / length, bend))
		if vib_st > 0.0:
			f *= 1.0 + 0.05776 * vib_st * sin(TAU * vib_hz * t)
		phase += f / RATE
		var p := TAU * phase
		var s: float
		match wave_id:
			0:
				s = sin(p)
			1:
				s = 4.0 * absf(fposmod(phase, 1.0) - 0.5) - 1.0
			2:
				s = sin(p) + 0.3 * sin(3.0 * p) + 0.14 * sin(5.0 * p) + 0.06 * sin(7.0 * p)
			_:
				s = sin(p) + 0.42 * sin(2.0 * p) + 0.22 * sin(3.0 * p) + 0.1 * sin(4.0 * p)
		var env := 1.0
		if t < attack:
			env = t / attack
		if decay > 0.0:
			env *= exp(-decay * t)
		var left := length - t
		if left < release:
			env *= left / release
		b[index] += s * amp * env


## Snow crunch: a crackle of tiny noise grains, about `density` a second, in the band hp to lp Hz.
## The crackle as a whole follows the usual envelope.
func _crunch(b: PackedFloat32Array, start: float, length: float, amp: float, density: float, lp: float, hp: float, attack := 0.002, decay := 0.0, release := 0.02) -> void:
	attack = maxf(attack, _attack_floor)
	var i0 := int(start * RATE)
	var n := int(length * RATE)
	var size := b.size()
	var grain := 0.0
	var grain_fall := exp(-1.0 / (0.003 * RATE))
	var a := 1.0 - exp(-TAU * lp / RATE)
	var hp_a := exp(-TAU * hp / RATE)
	var low := 0.0
	var high_state := 0.0
	var chance := density / RATE
	for i in n:
		var index := i0 + i
		if index >= size:
			return
		if rng.randf() < chance:
			grain = rng.randf_range(0.3, 1.0)
		grain *= grain_fall
		low += a * (rng.randf_range(-1.0, 1.0) * grain - low)
		high_state = hp_a * high_state + (1.0 - hp_a) * low
		var t := float(i) / RATE
		var env := 1.0
		if t < attack:
			env = t / attack
		if decay > 0.0:
			env *= exp(-decay * t)
		var left := length - t
		if left < release:
			env *= left / release
		b[index] += (low - high_state) * amp * env


## A kalimba note: a round sine with a quick high overtone and a thumb click.
func _kalimba(b: PackedFloat32Array, start: float, freq: float, amp: float, length := 0.9) -> void:
	_tone(b, start, length, freq, freq, amp, "sine", 0.002, 4.5, 0.05)
	if freq * 5.95 < 6000.0:
		_tone(b, start, 0.25, freq * 5.95, freq * 5.95, amp * 0.06, "sine", 0.001, 25.0, 0.03)
	_noise(b, start, 0.012, amp * 0.18, 1800.0, 1000.0, 300.0, 0.0005, 150.0)


## A penguin chick's peep: a short sine chirp that rises. Pitched down a quarter from what callers
## ask (they were written for 1.5-2.8 kHz, right where ears are sharpest), with a softer start.
func _peep(b: PackedFloat32Array, start: float, freq: float, amp: float, length := 0.07) -> void:
	freq *= 0.75
	_sweep(b, start, length, freq, freq * 1.3, amp, "sine", 0.008, 12.0, 0.02, 0.6)


## A grown penguin's honk: a reedy call with a fast throaty flutter.
func _honk(b: PackedFloat32Array, start: float, length: float, f0: float, f1: float, amp: float) -> void:
	_sweep(b, start, length, f0, f1, amp, "reed", 0.01, 5.0, 0.04, 0.7, 32.0, 0.9)
	_noise(b, start, length * 0.8, amp * 0.15, f0 * 4.0, f0 * 3.0, f0, 0.01, 6.0, 0.03)


## A mitten patting snow: soft, low and short.
func _pat(b: PackedFloat32Array, start: float, amp: float) -> void:
	_noise(b, start, 0.05, amp, 1600.0, 700.0, 200.0, 0.004, 60.0)
	_tone(b, start, 0.05, 420.0, 300.0, amp * 0.5, "sine", 0.004, 55.0)


## Squashes the loudest moments (peak scaled to 1, then a tanh curve with `drive`), so a sound
## full of sharp grains carries more body at the same peak.
func _saturate(b: PackedFloat32Array, drive: float) -> void:
	_normalize(b, 0.0)
	for i in b.size():
		b[i] = tanh(b[i] * drive)


## The finishing chain every effect goes through: EQ, then the compressor (see the constants).
func _soften(b: PackedFloat32Array) -> void:
	_eq(b, "peak", PRESENCE_HZ, 0.8, PRESENCE_DB)
	_eq(b, "shelf", SHELF_HZ, 0.7071, SHELF_DB)
	_eq(b, "low", ROLL_OFF_HZ, 0.7071, 0.0)
	_compress(b)


## An RBJ biquad in place: "peak" (gain_db at f, width q), "shelf" (high shelf of gain_db above f)
## or "low" (two-pole low-pass at f).
func _eq(b: PackedFloat32Array, type: String, f: float, q: float, gain_db: float) -> void:
	var w := TAU * f / RATE
	var c := cos(w)
	var alpha := sin(w) / (2.0 * q)
	var a := pow(10.0, gain_db / 40.0)
	var b0: float
	var b1: float
	var b2: float
	var a0: float
	var a1: float
	var a2: float
	match type:
		"peak":
			b0 = 1.0 + alpha * a
			b1 = -2.0 * c
			b2 = 1.0 - alpha * a
			a0 = 1.0 + alpha / a
			a1 = -2.0 * c
			a2 = 1.0 - alpha / a
		"shelf":
			var k := 2.0 * sqrt(a) * alpha
			b0 = a * ((a + 1.0) + (a - 1.0) * c + k)
			b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * c)
			b2 = a * ((a + 1.0) + (a - 1.0) * c - k)
			a0 = (a + 1.0) - (a - 1.0) * c + k
			a1 = 2.0 * ((a - 1.0) - (a + 1.0) * c)
			a2 = (a + 1.0) - (a - 1.0) * c - k
		_:
			b0 = (1.0 - c) / 2.0
			b1 = 1.0 - c
			b2 = b0
			a0 = 1.0 + alpha
			a1 = -2.0 * c
			a2 = 1.0 - alpha
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in b.size():
		var x := b[i]
		var y := (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		b[i] = y


## A soft-knee compressor on the peak envelope, threshold relative to the file's own peak. It
## reads COMP_LOOKAHEAD ahead, so the gain is already coming down when a transient arrives.
func _compress(b: PackedFloat32Array) -> void:
	var peak := 0.0
	for s in b:
		peak = maxf(peak, absf(s))
	if peak <= 0.0:
		return
	var threshold := linear_to_db(peak) + COMP_THRESHOLD_DB
	var ahead := int(COMP_LOOKAHEAD * RATE)
	var attack := exp(-1.0 / (COMP_ATTACK * RATE))
	var release := exp(-1.0 / (COMP_RELEASE * RATE))
	var env := 0.0
	var gains := PackedFloat32Array()
	gains.resize(b.size())
	for i in b.size():
		var level := absf(b[mini(i + ahead, b.size() - 1)])
		env = attack * env + (1.0 - attack) * level if level > env else release * env + (1.0 - release) * level
		var over := linear_to_db(maxf(env, 1e-9)) - threshold
		var cut := 0.0
		if over > COMP_KNEE_DB * 0.5:
			cut = over * (1.0 - 1.0 / COMP_RATIO)
		elif over > -COMP_KNEE_DB * 0.5:
			var into := over + COMP_KNEE_DB * 0.5
			cut = (1.0 - 1.0 / COMP_RATIO) * into * into / (2.0 * COMP_KNEE_DB)
		gains[i] = db_to_linear(-cut)
	for i in b.size():
		b[i] *= gains[i]


# --- Interface --------------------------------------------------------------------------------


## Focus moves: a mitten pat.
func _ui_move() -> PackedFloat32Array:
	var b := _buffer(0.07)
	_pat(b, 0.0, 0.9)
	return b


## Press: a rising peep with an ice tink on top.
func _ui_select() -> PackedFloat32Array:
	var b := _buffer(0.2)
	_pat(b, 0.0, 0.4)
	_sweep(b, 0.0, 0.09, 880.0, 1320.0, 0.5, "sine", 0.006, 10.0, 0.03, 0.6)
	_tone(b, 0.06, 0.13, 1319.0, 1319.0, 0.12, "sine", 0.003, 30.0)  # E6
	return b


## Back: a falling peep.
func _ui_back() -> PackedFloat32Array:
	var b := _buffer(0.15)
	_pat(b, 0.0, 0.4)
	_sweep(b, 0.0, 0.11, 1150.0, 700.0, 0.5, "sine", 0.006, 8.0, 0.03, 1.4)
	return b


## An upgrade picked: a scoop of snow and three kalimba notes climbing (G4 C5 E5).
func _pick() -> PackedFloat32Array:
	var b := _buffer(0.8)
	_crunch(b, 0.0, 0.12, 0.9, 900.0, 2800.0, 450.0, 0.004, 18.0)
	var notes := [67.0, 72.0, 76.0]
	for i in notes.size():
		_kalimba(b, 0.04 + i * 0.06, _midi(notes[i]), 0.4 - i * 0.03, 0.7)
	return b


# --- Walls ------------------------------------------------------------------------------------


## A crew starts digging: a shovel scooping soft snow. Plays on every wall, so it's kept round and
## low: a breathy puff of filtered noise (no crackle grains), a soft thud and a faint wooden tock.
func _wall_start() -> PackedFloat32Array:
	var b := _buffer(0.22)
	_noise(b, 0.0, 0.17, 0.55, 700.0, 280.0, 120.0, 0.008, 16.0)
	_tone(b, 0.0, 0.17, 160.0, 105.0, 0.6, "sine", 0.006, 20.0)
	_tone(b, 0.0, 0.08, 620.0, 560.0, 0.1, "sine", 0.005, 40.0)
	return b


## Turn: the swish of a shovel swung round.
func _turn() -> PackedFloat32Array:
	var b := _buffer(0.09)
	_noise(b, 0.0, 0.085, 0.7, 900.0, 2600.0, 350.0, 0.03, 0.0, 0.045)
	return b


## Refused: a stubby two-note penguin "nope", low and muffled.
func _blocked() -> PackedFloat32Array:
	var b := _buffer(0.26)
	_honk(b, 0.0, 0.09, 330.0, 290.0, 0.3)
	_honk(b, 0.12, 0.11, 290.0, 240.0, 0.3)
	_noise(b, 0.0, 0.04, 0.3, 800.0, 400.0, 100.0, 0.002, 60.0)
	return b


## A half sets solid: a packed-snow block thumps into place (a soft muffled puff, no crackle
## grains: it plays with every capture), with a faint ice ring (C7, G7).
func _snap() -> PackedFloat32Array:
	var b := _buffer(0.3)
	_tone(b, 0.0, 0.18, 170.0, 70.0, 0.8, "sine", 0.001, 22.0)
	_noise(b, 0.0, 0.08, 0.45, 900.0, 300.0, 120.0, 0.004, 35.0)
	_tone(b, 0.005, 0.25, 1047.0, 1047.0, 0.07, "sine", 0.003, 18.0)
	_tone(b, 0.005, 0.2, 1568.0, 1568.0, 0.025, "sine", 0.003, 25.0)
	return b


## Space fills in: snow settles in as a low, muffled hush (it was a brighter rising hiss, heard as
## crunchy and hard on the ears), lands with a soft round flump, and two quiet pure notes glint
## (E5 B5, without the kalimba's overtone and click).
func _capture() -> PackedFloat32Array:
	var b := _buffer(0.8)
	_noise(b, 0.0, 0.5, 0.5, 220.0, 420.0, 90.0, 0.18, 0.0, 0.3)
	_tone(b, 0.36, 0.34, 105.0, 62.0, 0.6, "sine", 0.015, 10.0)
	_noise(b, 0.36, 0.18, 0.22, 260.0, 140.0, 60.0, 0.015, 18.0)
	_tone(b, 0.42, 0.35, _midi(76.0), _midi(76.0), 0.16, "sine", 0.008, 6.0, 0.05)
	_tone(b, 0.47, 0.3, _midi(83.0), _midi(83.0), 0.11, "sine", 0.008, 7.0, 0.05)
	# A steep low-pass over it all, so nothing of the noise reaches where ears are sharpest.
	_eq(b, "low", 1400.0, 0.7071, 0.0)
	_eq(b, "low", 1400.0, 0.7071, 0.0)
	return b


## A penguin breaks a growing half: ice cracks, the snow wall slumps, and the penguin squawks.
func _break() -> PackedFloat32Array:
	var b := _buffer(0.7)
	for i in 6:
		_noise(b, i * 0.012 + rng.randf() * 0.008, 0.006, 0.3, 4500.0, 3500.0, 1200.0, 0.0003, 300.0)
	_crunch(b, 0.01, 0.35, 1.5, 4000.0, 2400.0, 250.0, 0.003, 9.0)
	_noise(b, 0.0, 0.3, 0.9, 1500.0, 500.0, 250.0, 0.002, 10.0, 0.05)
	_tone(b, 0.0, 0.3, 140.0, 60.0, 0.3, "sine", 0.002, 10.0)
	_honk(b, 0.12, 0.22, 520.0, 360.0, 0.45)
	_saturate(b, 1.5)
	return b


## Packed Snow turns a penguin away: a springy boing.
func _shield() -> PackedFloat32Array:
	var b := _buffer(0.5)
	_sweep(b, 0.0, 0.4, 180.0, 520.0, 0.7, "sine", 0.002, 6.0, 0.08, 0.35, 14.0, 1.2)
	_sweep(b, 0.0, 0.3, 360.0, 1040.0, 0.15, "tri", 0.002, 9.0, 0.06, 0.35, 14.0, 1.2)
	_pat(b, 0.0, 0.5)
	return b


## A pen locks: the huddle settles with a kalimba fifth (C5, G5), a soft coo and a high glint.
## Played at higher pitches as more pens lock in one stage.
func _lock() -> PackedFloat32Array:
	var b := _buffer(1.3)
	_kalimba(b, 0.0, _midi(72.0), 0.55, 1.0)
	_kalimba(b, 0.06, _midi(79.0), 0.4, 0.9)
	_sweep(b, 0.02, 0.35, _midi(67.0), _midi(69.0), 0.12, "sine", 0.05, 3.0, 0.1, 1.0, 6.0, 0.3)
	_tone(b, 0.05, 0.5, _midi(84.0), _midi(84.0), 0.04, "sine", 0.004, 8.0, 0.1)
	_reverb(b, 0.2, 0.7, 0.75, 0.4, false)
	return b


## A snowball splits: a pop and two chicks peeping.
func _split() -> PackedFloat32Array:
	var b := _buffer(0.3)
	_tone(b, 0.0, 0.04, 600.0, 200.0, 0.7, "sine", 0.003, 60.0)
	_noise(b, 0.0, 0.015, 0.3, 2000.0, 1000.0, 300.0, 0.002, 200.0)
	_peep(b, 0.05, 1500.0, 0.3)
	_peep(b, 0.13, 1700.0, 0.26)
	return b


# --- Actives ----------------------------------------------------------------------------------


## Fish Bucket: a tin bucket clanks down, water splashes, and frost crackles over everything.
func _freeze() -> PackedFloat32Array:
	var b := _buffer(1.0)
	var partials := [[410.0, 0.5, 9.0], [1130.0, 0.22, 12.0], [1870.0, 0.07, 18.0], [2650.0, 0.03, 26.0]]
	for p in partials:
		_tone(b, 0.0, 0.5, p[0], p[0] * 0.99, p[1], "sine", 0.001, p[2], 0.05)
	_noise(b, 0.03, 0.3, 0.5, 4000.0, 1200.0, 500.0, 0.005, 9.0)
	_crunch(b, 0.15, 0.8, 0.35, 600.0, 3500.0, 1400.0, 0.2, 0.0, 0.3)
	_sweep(b, 0.15, 0.6, 1760.0, 1319.0, 0.06, "sine", 0.1, 2.0, 0.2)
	return b


## Foghorn: a low two-note horn (G2 and D3) with a slow swell and a breath of air.
func _repel() -> PackedFloat32Array:
	var b := _buffer(1.2)
	_sweep(b, 0.0, 1.05, 98.0, 96.0, 0.6, "reed", 0.12, 0.6, 0.3, 1.0, 4.5, 0.12)
	_sweep(b, 0.0, 1.05, 147.0, 144.0, 0.35, "string", 0.14, 0.6, 0.3, 1.0, 4.2, 0.12)
	_noise(b, 0.0, 0.9, 0.12, 500.0, 300.0, 80.0, 0.12, 1.0, 0.3)
	return b


## Whistle: a bright two-note call, up and then up again (A5, D6), with a breathy edge.
func _whistle() -> PackedFloat32Array:
	var b := _buffer(0.6)
	_sweep(b, 0.0, 0.18, _midi(76.0), _midi(81.0), 0.4, "sine", 0.01, 4.0, 0.04, 0.5, 9.0, 0.15)
	_sweep(b, 0.22, 0.3, _midi(81.0), _midi(86.0), 0.4, "sine", 0.01, 3.0, 0.08, 0.5, 9.0, 0.2)
	_noise(b, 0.0, 0.5, 0.06, 2200.0, 2600.0, 1400.0, 0.02, 3.0, 0.1)
	return b


## Blizzard: a gust of wind that swells and blows through, snow hissing in it.
func _blizzard() -> PackedFloat32Array:
	var b := _buffer(1.3)
	_noise(b, 0.0, 1.2, 0.7, 300.0, 1200.0, 120.0, 0.3, 0.0, 0.6)
	_noise(b, 0.15, 0.9, 0.25, 2000.0, 3200.0, 900.0, 0.25, 0.0, 0.4)
	_sweep(b, 0.0, 1.1, 180.0, 260.0, 0.12, "tri", 0.3, 0.0, 0.5, 1.0, 3.0, 0.4)
	return b


# --- Moments ----------------------------------------------------------------------------------


## A near miss: a quick swish past the wall and a small, surprised peep.
func _near_miss() -> PackedFloat32Array:
	var b := _buffer(0.3)
	_noise(b, 0.0, 0.12, 0.6, 600.0, 2200.0, 300.0, 0.02, 0.0, 0.06)
	_peep(b, 0.09, 1650.0, 0.25, 0.06)
	return b


## A combo: a bright kalimba stab (G5 over C5), played higher for bigger combos.
func _combo() -> PackedFloat32Array:
	var b := _buffer(0.6)
	_kalimba(b, 0.0, _midi(72.0), 0.4, 0.5)
	_kalimba(b, 0.0, _midi(79.0), 0.35, 0.5)
	_kalimba(b, 0.05, _midi(84.0), 0.3, 0.45)
	_pat(b, 0.0, 0.5)
	return b


## Banish: a card blown away in a puff of snow.
func _banish() -> PackedFloat32Array:
	var b := _buffer(0.35)
	_noise(b, 0.0, 0.28, 0.6, 1600.0, 500.0, 200.0, 0.01, 8.0, 0.06)
	_sweep(b, 0.0, 0.2, 700.0, 380.0, 0.2, "sine", 0.006, 10.0, 0.04)
	return b


## A stage goal met: two kalimba notes and a chime a fifth apart (D5 A5, then D6).
func _goal() -> PackedFloat32Array:
	var b := _buffer(1.0)
	_kalimba(b, 0.0, _midi(74.0), 0.4, 0.6)
	_kalimba(b, 0.08, _midi(81.0), 0.35, 0.6)
	_bell(b, 0.16, _midi(86.0), 0.2, 0.7)
	_reverb(b, 0.18, 0.7, 0.75, 0.4, false)
	return b


## A breathing hole: a penguin plops in, with a bubble.
func _plop() -> PackedFloat32Array:
	var b := _buffer(0.35)
	_sweep(b, 0.0, 0.08, 900.0, 300.0, 0.5, "sine", 0.004, 30.0, 0.02, 0.6)
	_noise(b, 0.0, 0.06, 0.3, 900.0, 500.0, 200.0, 0.004, 40.0)
	_sweep(b, 0.12, 0.06, 500.0, 1100.0, 0.18, "sine", 0.005, 30.0, 0.02, 1.0)
	return b


# --- Phase 2: voices ---------------------------------------------------------------------------


## Speed skater: a quick rising honk over the hiss of a blade.
func _voice_skater() -> PackedFloat32Array:
	var b := _buffer(0.45)
	_noise(b, 0.0, 0.3, 0.3, 2400.0, 3200.0, 1200.0, 0.02, 4.0, 0.06)
	_honk(b, 0.04, 0.18, 480.0, 640.0, 0.45)
	return b


## Shy penguin: a soft little coo that trails off.
func _voice_shy() -> PackedFloat32Array:
	var b := _buffer(0.5)
	_sweep(b, 0.0, 0.35, _midi(74.0), _midi(69.0), 0.35, "sine", 0.04, 3.0, 0.1, 1.0, 5.0, 0.2)
	return b


## Curious chick: two quick peeps, the second higher.
func _voice_chick() -> PackedFloat32Array:
	var b := _buffer(0.3)
	_peep(b, 0.0, 1700.0, 0.35, 0.06)
	_peep(b, 0.1, 2100.0, 0.32, 0.07)
	return b


## Mated pair: two honks a third apart, together.
func _voice_pair() -> PackedFloat32Array:
	var b := _buffer(0.45)
	_honk(b, 0.0, 0.25, 420.0, 380.0, 0.4)
	_honk(b, 0.03, 0.25, 530.0, 480.0, 0.32)
	return b


## Rockhopper: a raspy "rawk" as it jumps.
func _voice_hopper() -> PackedFloat32Array:
	var b := _buffer(0.35)
	_honk(b, 0.0, 0.16, 620.0, 470.0, 0.5)
	_crunch(b, 0.0, 0.14, 0.4, 1500.0, 2600.0, 600.0, 0.004, 12.0)
	_pat(b, 0.2, 0.4)
	return b


## Egg: a tiny tap from inside the shell, twice.
func _voice_egg() -> PackedFloat32Array:
	var b := _buffer(0.3)
	for i in 2:
		_tone(b, i * 0.11, 0.05, 1400.0, 1100.0, 0.35, "sine", 0.001, 70.0)
		_noise(b, i * 0.11, 0.02, 0.2, 3000.0, 2000.0, 900.0, 0.001, 150.0)
	return b


## Emperor: a long, deep, trumpeting call with a slow wobble.
func _voice_emperor() -> PackedFloat32Array:
	var b := _buffer(0.9)
	_sweep(b, 0.0, 0.7, 260.0, 300.0, 0.55, "reed", 0.05, 1.2, 0.15, 1.0, 5.5, 0.35)
	_sweep(b, 0.0, 0.7, 520.0, 600.0, 0.12, "sine", 0.05, 1.5, 0.15, 1.0, 5.5, 0.35)
	_reverb(b, 0.15, 0.8, 0.75, 0.4, false)
	return b


## Elephant seal: a low, gurgling snort.
func _voice_seal() -> PackedFloat32Array:
	var b := _buffer(0.7)
	_sweep(b, 0.0, 0.55, 95.0, 70.0, 0.7, "reed", 0.03, 1.5, 0.12, 1.0, 22.0, 1.2)
	_noise(b, 0.0, 0.5, 0.2, 600.0, 300.0, 90.0, 0.03, 2.0, 0.1)
	return b


## Krill: a scurry of tiny clicks.
func _voice_krill() -> PackedFloat32Array:
	var b := _buffer(0.35)
	for i in 7:
		_tone(b, i * 0.04, 0.02, 2200.0 + i * 120.0, 1800.0, 0.2, "sine", 0.001, 120.0)
	return b


# --- Phase 2: hazards and actives -------------------------------------------------------------


## The leopard seal's warning: bubbles rising up a breathing hole, faster and faster.
func _leopard_warn() -> PackedFloat32Array:
	var b := _buffer(1.0)
	var at := 0.0
	for i in 8:
		_sweep(b, at, 0.05, 350.0 + i * 40.0, 900.0 + i * 60.0, 0.3, "sine", 0.004, 30.0, 0.02, 1.0)
		at += 0.15 - i * 0.014
	_tone(b, 0.0, 0.9, 70.0, 75.0, 0.25, "sine", 0.2, 0.0, 0.2)
	return b


## The leopard seal comes up: a splash and a growl.
func _leopard_surface() -> PackedFloat32Array:
	var b := _buffer(0.8)
	_noise(b, 0.0, 0.4, 0.8, 2400.0, 700.0, 200.0, 0.004, 6.0, 0.08)
	_sweep(b, 0.05, 0.5, 120.0, 90.0, 0.5, "reed", 0.02, 2.0, 0.1, 1.0, 26.0, 1.0)
	_saturate(b, 1.3)
	return b


## Thin ice gives way: a crackle, then the wall slumps into slush.
func _crumble() -> PackedFloat32Array:
	var b := _buffer(0.7)
	_crunch(b, 0.0, 0.3, 0.9, 2500.0, 2000.0, 400.0, 0.003, 7.0)
	_noise(b, 0.12, 0.45, 0.6, 900.0, 300.0, 120.0, 0.02, 5.0, 0.1)
	_tone(b, 0.12, 0.3, 110.0, 60.0, 0.35, "sine", 0.004, 9.0)
	return b


## Fish caught: a wet flop and two bright notes.
func _fish() -> PackedFloat32Array:
	var b := _buffer(0.7)
	_sweep(b, 0.0, 0.06, 700.0, 250.0, 0.45, "sine", 0.003, 40.0, 0.02)
	_noise(b, 0.0, 0.08, 0.3, 1500.0, 700.0, 250.0, 0.003, 40.0)
	_kalimba(b, 0.1, _midi(79.0), 0.3, 0.45)
	_kalimba(b, 0.16, _midi(84.0), 0.25, 0.4)
	return b


## A tether snaps: a twang dropping away, and an indignant honk.
func _tether_snap() -> PackedFloat32Array:
	var b := _buffer(0.6)
	_sweep(b, 0.0, 0.3, 520.0, 160.0, 0.5, "string", 0.002, 8.0, 0.05, 0.5)
	_noise(b, 0.0, 0.02, 0.4, 3000.0, 2000.0, 800.0, 0.001, 150.0)
	_honk(b, 0.18, 0.2, 560.0, 420.0, 0.35)
	return b


## The wind turns: a gust that rises and falls away.
func _wind() -> PackedFloat32Array:
	var b := _buffer(1.1)
	_noise(b, 0.0, 1.0, 0.6, 250.0, 900.0, 100.0, 0.35, 0.0, 0.5)
	_sweep(b, 0.0, 0.9, 200.0, 320.0, 0.08, "tri", 0.3, 0.0, 0.4, 1.0, 2.5, 0.5)
	return b


## Net: a quick throw and the net settling with a soft thump.
func _net() -> PackedFloat32Array:
	var b := _buffer(0.45)
	_noise(b, 0.0, 0.15, 0.45, 800.0, 2400.0, 300.0, 0.02, 0.0, 0.04)
	_pat(b, 0.16, 0.6)
	_tone(b, 0.16, 0.12, 240.0, 180.0, 0.3, "sine", 0.004, 20.0)
	return b


## Ice Block: a heavy clunk and an icy chime.
func _ice_block() -> PackedFloat32Array:
	var b := _buffer(0.7)
	_tone(b, 0.0, 0.25, 130.0, 70.0, 0.8, "sine", 0.002, 14.0)
	_crunch(b, 0.0, 0.06, 0.6, 2500.0, 2500.0, 600.0, 0.002, 50.0)
	_bell(b, 0.03, _midi(88.0), 0.15, 0.6)
	return b


## Swap: two swishes passing each other, one up and one down.
func _swap() -> PackedFloat32Array:
	var b := _buffer(0.45)
	_sweep(b, 0.0, 0.25, 400.0, 900.0, 0.3, "sine", 0.02, 3.0, 0.05)
	_sweep(b, 0.0, 0.25, 900.0, 400.0, 0.3, "sine", 0.02, 3.0, 0.05)
	_noise(b, 0.0, 0.25, 0.2, 1200.0, 2000.0, 400.0, 0.02, 0.0, 0.06)
	return b


## Rewind: a whirring tape run backwards, falling then rising.
func _rewind() -> PackedFloat32Array:
	var b := _buffer(0.9)
	_sweep(b, 0.0, 0.4, 900.0, 300.0, 0.35, "tri", 0.02, 0.0, 0.05, 1.0, 18.0, 0.8)
	_sweep(b, 0.38, 0.4, 300.0, 1000.0, 0.35, "tri", 0.02, 0.0, 0.1, 1.0, 18.0, 0.8)
	_noise(b, 0.0, 0.8, 0.12, 1500.0, 2500.0, 500.0, 0.05, 0.0, 0.1)
	return b


## The Old Bull: a deep, rumbling bellow that rises and sags.
func _voice_bull() -> PackedFloat32Array:
	var b := _buffer(1.0)
	_sweep(b, 0.0, 0.8, 70.0, 95.0, 0.7, "reed", 0.06, 1.0, 0.2, 1.0, 18.0, 1.4)
	_sweep(b, 0.05, 0.7, 140.0, 180.0, 0.18, "reed", 0.06, 1.2, 0.2)
	_noise(b, 0.0, 0.8, 0.15, 500.0, 260.0, 80.0, 0.05, 1.5, 0.2)
	return b


## The Old Bull shoves a wall: a heavy body thump and snow scraping back.
func _bull_push() -> PackedFloat32Array:
	var b := _buffer(0.6)
	_tone(b, 0.0, 0.3, 90.0, 50.0, 0.9, "sine", 0.004, 10.0)
	_noise(b, 0.02, 0.35, 0.45, 1400.0, 500.0, 150.0, 0.01, 7.0, 0.08)
	_sweep(b, 0.08, 0.3, 120.0, 85.0, 0.35, "reed", 0.02, 4.0, 0.06)
	return b


## The Storm warns: a gale rising fast, with a low drone under it.
func _storm_warn() -> PackedFloat32Array:
	var b := _buffer(1.5)
	_noise(b, 0.0, 1.4, 0.7, 300.0, 2200.0, 150.0, 0.6, 0.0, 0.3)
	_sweep(b, 0.0, 1.4, 55.0, 75.0, 0.4, "tri", 0.4, 0.0, 0.3, 1.0, 3.0, 0.4)
	_sweep(b, 0.3, 1.1, 300.0, 520.0, 0.08, "sine", 0.3, 0.0, 0.3, 1.0, 6.0, 0.6)
	return b


## The Storm takes the edge: ice breaking off and a heavy splash.
func _storm_sink() -> PackedFloat32Array:
	var b := _buffer(1.1)
	_crunch(b, 0.0, 0.35, 0.9, 2200.0, 1800.0, 300.0, 0.004, 6.0)
	_tone(b, 0.05, 0.4, 80.0, 40.0, 0.7, "sine", 0.004, 6.0)
	_noise(b, 0.2, 0.8, 0.6, 1800.0, 500.0, 150.0, 0.01, 4.0, 0.2)
	return b


# --- Phase 6: voices, the sea far off, the stinger --------------------------------------------


## Penguin: a plain, short honk that dips.
func _voice_basic() -> PackedFloat32Array:
	var b := _buffer(0.4)
	_honk(b, 0.0, 0.22, 440.0, 380.0, 0.45)
	return b


## Puffin: a low, purring growl.
func _voice_swift() -> PackedFloat32Array:
	var b := _buffer(0.5)
	_sweep(b, 0.0, 0.35, 210.0, 180.0, 0.5, "reed", 0.03, 2.0, 0.08, 1.0, 28.0, 1.0)
	_noise(b, 0.0, 0.3, 0.12, 900.0, 600.0, 150.0, 0.03, 3.0, 0.06)
	return b


## Walrus: a deep bellow with a snort at the end.
func _voice_big() -> PackedFloat32Array:
	var b := _buffer(0.8)
	_sweep(b, 0.0, 0.5, 110.0, 85.0, 0.65, "reed", 0.04, 1.6, 0.12, 1.0, 12.0, 0.8)
	_noise(b, 0.45, 0.15, 0.35, 1200.0, 500.0, 200.0, 0.01, 12.0, 0.04)
	return b


## Splitter: two muffled peeps, one a little behind the other.
func _voice_splitter() -> PackedFloat32Array:
	var b := _buffer(0.35)
	_peep(b, 0.0, 1500.0, 0.3, 0.07)
	_peep(b, 0.05, 1350.0, 0.28, 0.07)
	return b


## Drifter: a long rising "whee" as it slides.
func _voice_drifter() -> PackedFloat32Array:
	var b := _buffer(0.6)
	_sweep(b, 0.0, 0.42, _midi(67.0), _midi(76.0), 0.38, "sine", 0.03, 1.5, 0.1, 0.8, 6.0, 0.25)
	_noise(b, 0.0, 0.4, 0.1, 1800.0, 2400.0, 800.0, 0.05, 2.0, 0.08)
	return b


## Ice cracking far off: a low rumble and a muffled, distant snap.
func _ice_far() -> PackedFloat32Array:
	var b := _buffer(1.4)
	_crunch(b, 0.0, 0.25, 0.5, 900.0, 900.0, 150.0, 0.01, 6.0)
	_tone(b, 0.02, 0.9, 65.0, 45.0, 0.6, "sine", 0.05, 2.5, 0.3)
	_noise(b, 0.05, 1.0, 0.25, 500.0, 200.0, 60.0, 0.05, 2.0, 0.3)
	_reverb(b, 0.35, 1.2, 0.8, 0.5, false)
	return b


## A whale breaches: a rush of water up, then a heavy splash.
func _whale() -> PackedFloat32Array:
	var b := _buffer(1.6)
	_noise(b, 0.0, 0.5, 0.35, 400.0, 1600.0, 120.0, 0.25, 0.0, 0.08)
	_tone(b, 0.55, 0.5, 90.0, 45.0, 0.8, "sine", 0.004, 5.0)
	_noise(b, 0.55, 0.9, 0.8, 2600.0, 500.0, 150.0, 0.004, 3.5, 0.2)
	_reverb(b, 0.2, 1.0, 0.75, 0.4, false)
	return b


## The last huddle: the music's own "ta-da", under the stage-clear tune: a deep drum, a string
## chord swelling in on C major, and a high shimmer.
func _stinger() -> PackedFloat32Array:
	var b := _buffer(1.6)
	_tone(b, 0.0, 0.6, 85.0, 45.0, 0.7, "sine", 0.004, 5.0)
	_noise(b, 0.0, 0.08, 0.2, 1200.0, 600.0, 150.0, 0.002, 40.0)
	for note in [48.0, 55.0, 60.0, 64.0, 67.0]:
		_sweep(b, 0.02, 1.2, _midi(note), _midi(note), 0.16, "string", 0.06, 1.8, 0.25, 1.0, 5.0, 0.12)
	_bell(b, 0.1, _midi(91.0), 0.08, 1.2)
	_reverb(b, 0.25, 1.0, 0.8, 0.4, false)
	return b


# --- Run --------------------------------------------------------------------------------------


## Level up: a quick kalimba run (C5 E5 G5 C6 E6) and two happy chirps.
func _level_up() -> PackedFloat32Array:
	var b := _buffer(1.1)
	var notes := [72.0, 76.0, 79.0, 84.0, 88.0]
	for i in notes.size():
		_kalimba(b, i * 0.055, _midi(notes[i]), 0.35, 0.7)
	_peep(b, 0.3, 1800.0, 0.2, 0.09)
	_peep(b, 0.4, 2000.0, 0.2, 0.09)
	_reverb(b, 0.2, 0.7, 0.75, 0.4, false)
	return b


## Stage clear: a kalimba tune (C5 E5 G5 E5 C6), a snow flump, and the colony cheering.
func _clear() -> PackedFloat32Array:
	var b := _buffer(1.8)
	var tune := [[72.0, 0.0], [76.0, 0.1], [79.0, 0.2], [76.0, 0.3], [84.0, 0.42]]
	for note in tune:
		_kalimba(b, note[1], _midi(note[0]), 0.4, 1.2 if note[0] == 84.0 else 0.6)
	_tone(b, 0.42, 0.3, 120.0, 70.0, 0.5, "sine", 0.003, 12.0)
	for i in 9:
		_peep(b, rng.randf_range(0.35, 1.3), rng.randf_range(1500.0, 2600.0), rng.randf_range(0.1, 0.18), rng.randf_range(0.06, 0.1))
	_reverb(b, 0.22, 0.8, 0.78, 0.4, false)
	return b


## Game over: a music box winding down, each note later and flatter (G5 E5 C5 B4 G4), under a cold
## wind.
func _game_over() -> PackedFloat32Array:
	var b := _buffer(2.2)
	var notes := [[79.0, 0.0], [76.0, 0.18], [72.0, 0.4], [71.0, 0.68], [67.0, 1.05]]
	for i in notes.size():
		_bell(b, notes[i][1], _midi(notes[i][0]) * (1.0 - 0.006 * i), 0.4, 1.0)
	_noise(b, 0.2, 1.9, 0.18, 300.0, 700.0, 120.0, 0.6, 0.0, 0.9)
	_reverb(b, 0.25, 0.9, 0.8, 0.4, false)
	return b


## Victory: a brassy fanfare (C5 C5 C5, then G5 over C major), kalimba glints and the whole colony
## peeping.
func _victory() -> PackedFloat32Array:
	var b := _buffer(2.9)
	for i in 3:
		_sweep(b, i * 0.12, 0.1, _midi(72.0), _midi(72.0), 0.4, "string", 0.01, 3.0, 0.03, 1.0, 5.5, 0.1)
	_sweep(b, 0.38, 1.6, _midi(79.0), _midi(79.0), 0.4, "string", 0.02, 1.4, 0.4, 1.0, 5.5, 0.15)
	for note in [60.0, 64.0, 67.0]:
		_sweep(b, 0.38, 1.7, _midi(note), _midi(note), 0.18, "string", 0.06, 1.2, 0.5, 1.0, 4.8, 0.1)
	var glints := [84.0, 88.0, 91.0, 96.0]
	for i in glints.size():
		_kalimba(b, 0.4 + i * 0.07, _midi(glints[i]), 0.2, 0.8)
	for i in 14:
		_peep(b, rng.randf_range(0.5, 2.3), rng.randf_range(1500.0, 2800.0), rng.randf_range(0.08, 0.15), rng.randf_range(0.05, 0.1))
	_reverb(b, 0.22, 0.9, 0.8, 0.4, false)
	return b


# --- Music ------------------------------------------------------------------------------------

## Chords as [bass note, pad notes...] (MIDI): Am9, Fmaj7, Cmaj7, G6.
const CHORDS := [
	[45, 57, 60, 64, 71],
	[41, 53, 57, 60, 64],
	[48, 55, 59, 64, 67],
	[43, 55, 59, 62, 64],
]
const PENTATONIC := [69, 72, 74, 76, 79, 81, 84]  # A minor pentatonic, A4 to C6


## Title and menus: slow pads with a few bell notes, no drums. 8 bars of 4 s.
func _music_menu() -> PackedFloat32Array:
	var bar := 4.0
	var bars := 8
	var b := _buffer(bar * bars)
	for i in bars:
		var chord: Array = CHORDS[i % 4]
		var at := i * bar
		_tone(b, at, bar + 1.5, _midi(chord[0]), _midi(chord[0]), 0.22, "sine", 0.6, 0.0, 1.5, true)
		for k in range(1, chord.size()):
			_tone(b, at, bar + 1.5, _midi(chord[k]), _midi(chord[k]), 0.16, "pad", 1.2, 0.0, 1.6, true)
		for beat in [0.5, 2.0, 3.0]:
			if rng.randf() < 0.6:
				var note: int = PENTATONIC[rng.randi_range(0, PENTATONIC.size() - 1)]
				_soft_bell(b, at + beat, _midi(note), 0.09, 1.6, true)
	return b
