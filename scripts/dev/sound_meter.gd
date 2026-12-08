extends RefCounted
## Measures a mono effect for harshness: peak, RMS, crest factor, the loudest 50 ms above 120 Hz
## (what Audio.LEVELS were matched on), and the share of energy in the 2-5 kHz presence band
## (where ears are most sensitive) and above 7 kHz. (Clicky starts are handled at the source: no
## effect's envelope starts faster than make_sounds.gd's MIN_ATTACK.) Used by make_sounds.gd and,
## on its own, by `dev -Godot --headless --path . --script res://scripts/dev/sound_meter.gd`
## (meters every effect in res://audio as it stands). A meter, not an ear: it flags, a person
## decides.

## Limits a file is flagged against: presence at most -4 dB of the total, top at most -9 dB.
const PRESENCE_LIMIT_DB := -4.0
const AIR_LIMIT_DB := -9.0


## The header for rows().
static func header() -> String:
	return "%-16s %6s %7s %7s %6s %8s %9s %7s  %s" % ["file", "len s", "peak", "RMS", "crest", "loud50", "2-5k dB", ">7k dB", "flags"]


## One report row for samples at `rate`.
static func row(sound_name: String, b: PackedFloat32Array, rate: int) -> String:
	var m := measure(b, rate)
	var flags: Array[String] = []
	if m["presence"] > PRESENCE_LIMIT_DB:
		flags.append("harsh")
	if m["air"] > AIR_LIMIT_DB:
		flags.append("hissy")
	return "%-16s %6.2f %7.1f %7.1f %6.1f %8.1f %9.1f %7.1f  %s" % [sound_name, b.size() / float(rate),
		m["peak"], m["rms"], m["crest"], m["loud50"], m["presence"], m["air"], ", ".join(flags)]


## Every measure, in dB.
static func measure(b: PackedFloat32Array, rate: int) -> Dictionary:
	var peak := 0.0
	var sum := 0.0
	for s in b:
		peak = maxf(peak, absf(s))
		sum += s * s
	var n := maxi(1, b.size())
	var rms := sqrt(sum / n)
	var total := maxf(sum, 1e-12)
	var presence := _band(b, rate, 2000.0, 5000.0)
	var air := _band(b, rate, 7000.0, 0.0)
	return {
		"peak": linear_to_db(peak), "rms": linear_to_db(rms), "crest": linear_to_db(peak / maxf(rms, 1e-9)),
		"loud50": _loudest_window(_highpass(b, rate, 120.0), int(0.05 * rate)),
		"presence": 10.0 * log(maxf(presence, 1e-12) / total) / log(10.0),
		"air": 10.0 * log(maxf(air, 1e-12) / total) / log(10.0),
	}


## Energy between lo and hi Hz (hi 0: everything above lo), by two-pole filters run twice.
static func _band(b: PackedFloat32Array, rate: int, lo: float, hi: float) -> float:
	var x := _highpass(_highpass(b, rate, lo), rate, lo)
	if hi > 0.0:
		x = _lowpass(_lowpass(x, rate, hi), rate, hi)
	var e := 0.0
	for s in x:
		e += s * s
	return e


static func _highpass(b: PackedFloat32Array, rate: int, f: float) -> PackedFloat32Array:
	return _biquad(b, rate, f, 0.7071, true)


static func _lowpass(b: PackedFloat32Array, rate: int, f: float) -> PackedFloat32Array:
	return _biquad(b, rate, f, 0.7071, false)


## RBJ two-pole high- or low-pass.
static func _biquad(b: PackedFloat32Array, rate: int, f: float, q: float, high: bool) -> PackedFloat32Array:
	var w := TAU * f / rate
	var alpha := sin(w) / (2.0 * q)
	var c := cos(w)
	var b0 := (1.0 + c) / 2.0 if high else (1.0 - c) / 2.0
	var b1 := -(1.0 + c) if high else 1.0 - c
	var b2 := b0
	var a0 := 1.0 + alpha
	var a1 := -2.0 * c
	var a2 := 1.0 - alpha
	var out := PackedFloat32Array()
	out.resize(b.size())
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
		out[i] = y
	return out


## The loudest RMS over any window of `size` samples, in dBFS.
static func _loudest_window(b: PackedFloat32Array, size: int) -> float:
	size = clampi(size, 1, maxi(1, b.size()))
	var acc := 0.0
	var best := 0.0
	for i in b.size():
		acc += b[i] * b[i]
		if i >= size:
			acc -= b[i - size] * b[i - size]
		best = maxf(best, acc)
	return linear_to_db(sqrt(maxf(best, 0.0) / size))


## Reads a 16-bit mono PCM WAV into floats, and its rate (as {samples, rate}).
static func read_wav(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	var rate := 22050
	var samples := PackedFloat32Array()
	var at := 12
	while at + 8 <= bytes.size():
		var id := bytes.slice(at, at + 4).get_string_from_ascii()
		var size := bytes.decode_u32(at + 4)
		if id == "fmt ":
			rate = bytes.decode_u32(at + 12)
		elif id == "data":
			samples.resize(size / 2)
			for i in size / 2:
				samples[i] = bytes.decode_s16(at + 8 + i * 2) / 32768.0
		at += 8 + size + (size % 2)
	return {"samples": samples, "rate": rate}
