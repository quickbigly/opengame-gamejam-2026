extends Node
## Autoload "Audio": plays the synthesised effects (made by `dev -Sounds`) and the music loops.
## The menu has its own loop; play rotates through PLAYLIST, or keeps to the one track the
## "music_track" setting names. Buses: Music and SFX, both into Master; Settings sets their
## volumes. Effects come from a small pool of players; the same effect can't restart within
## MIN_GAP, so a burst of events plays one.
##
## The levels below were set by meter (peak and RMS, printed by `dev -Sounds`). Nobody has
## listened to them yet.

const SOUNDS := [
	"ui_move", "ui_select", "ui_back", "wall_start", "turn", "blocked", "snap", "capture",
	"break", "shield", "lock", "split", "freeze", "repel", "level_up", "clear", "game_over",
	"victory", "pick", "near_miss", "combo", "whistle", "blizzard", "banish", "goal", "plop",
	"voice_skater", "voice_shy", "voice_chick", "voice_pair", "voice_hopper", "voice_egg",
	"voice_emperor", "voice_seal", "voice_krill", "leopard_warn", "leopard_surface", "crumble",
	"fish", "tether_snap", "wind", "net", "ice_block", "swap", "rewind",
	"voice_bull", "bull_push", "storm_warn", "storm_sink",
	"voice_basic", "voice_swift", "voice_big", "voice_splitter", "voice_drifter",
	"ice_far", "whale", "stinger",
]
## Playback level per effect, in dB. The files peak at -3 dBFS (interface at -6). Set by meter:
## after the softening pass (make_sounds.gd's _soften), each effect plays as loud (loudest 50 ms,
## above 120 Hz) as it did before it, except that none was raised more than 1 dB to get there
## (Break, Turn and Capture, whose bright layers were cut, are a little quieter). Wall Start and
## Capture were then remade without crackle (heard as jarring and crunchy) and set 1.5 dB under
## where they were. Capture, still heard as crunchy, was remade again (a low muffled hush, pure
## tones, a steep low-pass: 2-5 kHz from -17 to -35 dB) and set 1.4 dB under that; Snap lost its
## crackle grains too.
const LEVELS := {
	"ui_move": -7.2, "ui_select": -3.9, "ui_back": -4.6, "turn": -12.1, "blocked": -12.0,
	"wall_start": -6.0, "snap": -3.7, "capture": -6.0, "break": -1.4, "shield": -1.0,
	"lock": -3.2, "split": -2.0, "freeze": -3.8, "repel": -4.0, "level_up": -3.9, "clear": -1.9,
	"game_over": -1.9, "victory": -1.4, "pick": -4.0,
	# Added with the feature plan, set by meter (loud50 + level) against a neighbour: near_miss
	# and plop at -19, under snap's -16.5; combo at -14.5, by lock; whistle by repel (-14.5);
	# blizzard by freeze (-15.6); banish by ui_back (-18.8); goal by level_up (-14.7). Not yet
	# heard by a person.
	"near_miss": -7.1, "combo": -1.9, "whistle": -7.1, "blizzard": -2.7, "banish": -5.6,
	"goal": -6.3, "plop": -7.0,
	# Phase 2, set the same way: voices at -17.5 (between snap and plop), the leopard's warning
	# and surfacing at -15 and -14.5 (they must be heard), crumble -16, fish by goal (-15),
	# tether_snap -14.5, wind -17, the actives by freeze (-15.6). Not yet heard by a person.
	"voice_skater": -10.4, "voice_shy": -10.9, "voice_chick": -8.6, "voice_pair": -10.4,
	"voice_hopper": -9.6, "voice_egg": -3.5, "voice_emperor": -10.8, "voice_seal": -7.7,
	"voice_krill": -4.4, "leopard_warn": -2.1, "leopard_surface": -2.0, "crumble": -2.2,
	"fish": -3.8, "tether_snap": -4.5, "wind": -4.0, "net": -1.5, "ice_block": -3.6,
	"swap": -5.9, "rewind": -7.1,
	# Phase 3, set the same way: the Old Bull's voice with the others (-17.5), his shove at -16
	# (by snap), the Storm's warning and sinking at -15.7 and -16.2 (left at 0 dB, so not raised).
	# Not yet heard by a person.
	"voice_bull": -5.4, "bull_push": -0.3, "storm_warn": 0.0, "storm_sink": 0.0,
	# Phase 6, set the same way: the new voices with the others (-17.5), the far ice crack at -21
	# and the whale at -18 (scenery, under play), the stinger at -14 (by the stage-clear tune it
	# plays under). Not yet heard by a person.
	"voice_basic": -12.1, "voice_swift": -12.1, "voice_big": -9.6, "voice_splitter": -8.3,
	"voice_drifter": -10.8, "ice_far": -2.0, "whale": -2.7, "stinger": -0.4,
}
## The effects bus glues overlapping effects with a gentle compressor (only peaks above
## SFX_GLUE_DB are touched), and the master has a limiter so a pile-up (a capture, a snap and a
## lock in one step) is never clipped into distortion.
const SFX_GLUE_DB := -10.0
const SFX_GLUE_RATIO := 2.0
const MASTER_CEILING_DB := -1.0
## Each effect that plays (after the MIN_GAP check), for the film's sound log.
signal played(sound_name: String)

## Music level per loop, in dB. The menu loop is denser (RMS -13.9 dBFS); the five gameplay
## tracks all measure about -19 LUFS (RMS -17.8 to -18.7 dBFS), so they share one level. The boss
## tracks (RMS -17.4, -15.5 and -19.0) are set to sit with them. The darker remake (soft bells,
## leads an octave down, every loop through make_sounds.gd's _finish_music) moved some RMS: Aurora
## -18.3 to -16.3, Snowfall Waltz -18.7 to -19.6, the Leopard -15.5 to -16.3, the Storm -19.0 to
## -18.3; each level moved by as much the other way.
const MUSIC_LEVELS := {
	"menu": -14.0, "waddle_parade": -9.0, "aurora": -11.0, "fishing_hole": -9.0,
	"snowfall_waltz": -8.1, "last_mitten": -9.0,
	"boss_bull": -9.8, "boss_leopard": -11.0, "boss_storm": -9.4,
	"deep_floe": -7.6,
}
## Each track's tension stem (music_<track>_tension, two bars of unpitched pulse at its tempo), at
## the level it fades up to: about 6 dB under its track by RMS. It fades in while tension(true)
## holds (a creature near a growing wall) and out TENSION_HOLD after it stops. It plays only then
## (a second loop playing all the time cost the web build every frame), started where its track
## is in its two bars, so it falls in step.
const TENSION_LEVELS := {
	"waddle_parade": -15.0, "aurora": -14.9, "fishing_hole": -13.6, "snowfall_waltz": -14.1,
	"last_mitten": -16.1, "boss_bull": -14.4, "boss_leopard": -15.3, "boss_storm": -16.3,
	"deep_floe": -14.5,
}
const TENSION_IN := 0.5
const TENSION_OUT := 1.5
const TENSION_HOLD := 1.5
## How long the music dips (and by how much) under the stinger on the last huddle.
const STINGER_DIP := -6.0
const STINGER_HOLD := 1.4
## The gameplay tracks, in rotation order (Settings' "music_track" options list them in this order).
## With the setting on "all", play moves to the next track once the current one has played whole
## loops for about ROTATE_AFTER seconds (at least one loop), and each new run starts on the next.
const PLAYLIST := ["waddle_parade", "aurora", "fishing_hole", "snowfall_waltz", "last_mitten"]
const ROTATE_AFTER := 90.0
## The web build's second pack: every music loop and stem but the menu's (dev.ps1 exports it with
## the "Music" preset). A loop that's in it, to tell whether it's here.
const MUSIC_PACK := "music.pck"
const MUSIC_PACK_FILE := "/tmp/iced_in_music.pck"
const MUSIC_PACK_PROBE := "aurora"
const MUSIC_PACK_AFTER_FRAMES := 5
const ROTATE_CHECK := 0.25
## Players per effect. Each keeps its own effect: on the web, giving a player another stream
## throws away the old one's sample in the browser, and playing it again builds it afresh, which
## cost 3 to 12 ms a play at the weak-laptop speed (longer sounds cost more).
const VOICES_EACH := 2
## On the web, starting an effect costs about 2 ms of the frame at the weak-laptop speed (the
## browser builds an audio graph for it), and a capture can start four at once. So effects start
## at the top of the next frame, not in the busy frame that asked for them, and at most this many
## a frame; the rest wait a frame each, in order (a capture's lock chime comes a frame after its
## pour), and any that waited longer than WAIT_MOST are dropped. At most WAITING_MAX wait at once
## (the oldest gives way).
const STARTS_PER_FRAME := 1
const WAIT_MOST := 0.15
const WAITING_MAX := 4
const MIN_GAP := 0.04
const PITCH_JITTER := 0.025
const MUSIC_FADE := 1.2
## How far the music drops while paused.
const PAUSE_DUCK := -8.0

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
## Effect name to its players.
var _pools := {}
var _last_played := {}
var _web := OS.has_feature("web")
var _started := 0
## Effects waiting for their frame: [name, pitch, gain_db, asked at], and a voice's pan after.
var _waiting: Array[Array] = []
## The current loop's player, then the one before it (fading out or idle).
var _music: Array[AudioStreamPlayer] = []
## Loop name to its own player (see VOICES_EACH for why a player keeps its stream).
var _music_players := {}
## What the game asked for: "menu", "play" or "".
var _mode := ""
## The loop playing now: a key of MUSIC_LEVELS, or "".
var _current_music := ""
## Rotation: the PLAYLIST index it's on, the loops the current track has left, and the last
## playback position seen (a drop means the loop wrapped).
var _rotation := -1
var _loops_left := 0
var _rotate_check := 0.0
var _last_position := 0.0
var _ducked := false
var _fades := {}
var _rng := RandomNumberGenerator.new()
## Seconds of engine time, so MIN_GAP holds on the game's clock (and under `--write-movie`).
var _clock := 0.0
## Loop name to its tension stem's player; the stem playing now (null for none); whether tension
## is up, and until when it holds.
var _tension_players := {}
## The loop asked for before the music pack came (see _fetch_music_pack), or "".
var _waiting_music := ""
## On the web: tension stems not yet browser samples. Making one costs 10 to 17 ms at the
## weak-laptop speed, so they're made one a frame, and only out of play (in_play); a stem that
## isn't one yet doesn't play (_start_stem).
var _unsampled: Array[AudioStream] = []
## Set by the game while a stage is being played or replayed: no heavy audio work then.
var in_play := false
var _stem: AudioStreamPlayer
var _tension_on := false
var _tension_until := -1.0
## Until when the music dips under the stinger.
var _dip_until := -1.0
## Creature voices: one panned player per voice, and those sounding now, oldest first (at most
## Voices.MAX_AT_ONCE).
var _voice_players := {}
var _voices_on: Array[AudioStreamPlayer2D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	# The buses come from res://default_bus_layout.tres, never AudioServer.add_bus(): on the web,
	# Godot 4.7.2 puts a bus added at run time ahead of Master in the browser's graph, so Master
	# feeds back into Music and SFX, and a loop like that plays silence (the web build had no
	# sound at all).
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			push_error("The %s bus is missing from default_bus_layout.tres: no sound goes through it." % bus_name)
	_add_bus_chain()
	Settings.apply()
	Settings.changed.connect(_on_settings_changed)

	for sound_name in SOUNDS:
		# A sound not generated yet (`dev -Sounds` runs with this autoload loaded) is skipped.
		var path := "res://audio/%s.wav" % sound_name
		if ResourceLoader.exists(path):
			_streams[sound_name] = load(path)
	for sound_name: String in _streams:
		var pool: Array[AudioStreamPlayer] = []
		for i in VOICES_EACH:
			var player := AudioStreamPlayer.new()
			player.bus = "SFX"
			player.stream = _streams[sound_name]
			add_child(player)
			_players.append(player)
			pool.append(player)
		_pools[sound_name] = pool
	# On the web an effect becomes a browser sample the first time it plays, which stalls that
	# frame for several milliseconds at the weak-laptop speed (decoding and copying the whole
	# effect). Every effect does it here instead, while the game loads.
	if OS.has_feature("web"):
		for stream: AudioStream in _streams.values():
			if stream.can_be_sampled() and not AudioServer.is_stream_registered_as_sample(stream):
				AudioServer.register_stream_as_sample(stream)
	_add_music()
	if not _music_players.has(MUSIC_PACK_PROBE):
		_fetch_music_pack()
	for sound_name: String in _streams:
		if sound_name.begins_with("voice_"):
			var voice := AudioStreamPlayer2D.new()
			voice.bus = "SFX"
			voice.stream = _streams[sound_name]
			voice.attenuation = 0.0  # panned only, never quieter for being off to one side
			voice.max_distance = 1.0e6
			add_child(voice)
			_voice_players[sound_name] = voice
	var silent: AudioStreamPlayer = _music_players["menu"]
	_music = [silent, silent]


## The glue compressor on SFX and the limiter on Master (once each, however often this runs).
func _add_bus_chain() -> void:
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var glue := AudioEffectCompressor.new()
		glue.threshold = SFX_GLUE_DB
		glue.ratio = SFX_GLUE_RATIO
		glue.attack_us = 5000.0
		glue.release_ms = 160.0
		glue.gain = 0.0
		AudioServer.add_bus_effect(sfx, glue)
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = MASTER_CEILING_DB
		limiter.release = 0.12
		AudioServer.add_bus_effect(master, limiter)


func _process(delta: float) -> void:
	_clock += delta
	_sample_stems()
	_start_waiting_music()
	_start_waiting()
	_rotate_music()
	_update_tension()
	if _dip_until >= 0.0 and _clock >= _dip_until:
		_dip_until = -1.0
		_refade(0.8)


## A player for each loop and tension stem whose file is here (the web build brings all but the
## menu's in MUSIC_PACK, after the title is up), each made once. With `spread` (the pack), one
## file a frame, and the players join the music only once all are made: on a quick start the pack
## lands during play, where opening it all in one frame, stems made samples too, cost about 360 ms
## at the weak-laptop speed (P9). The loop waiting for the pack starts in _start_waiting_music.
func _add_music(spread := false) -> void:
	var loops := {}
	var stems := {}
	for loop_name in MUSIC_LEVELS:
		var path := "res://audio/music_%s.wav" % loop_name
		if _music_players.has(loop_name) or not ResourceLoader.exists(path):
			continue
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.volume_db = -80.0
		player.stream = load(path)
		add_child(player)
		loops[loop_name] = player
		if spread:
			await get_tree().process_frame
	for loop_name in TENSION_LEVELS:
		var path := "res://audio/music_%s_tension.wav" % loop_name
		if _tension_players.has(loop_name) or not ResourceLoader.exists(path):
			continue
		var stem := AudioStreamPlayer.new()
		stem.bus = "Music"
		stem.volume_db = -80.0
		stem.stream = load(path)
		add_child(stem)
		stems[loop_name] = stem
		# A stem first plays in the middle of a stage, so on the web it becomes a browser
		# sample before it's wanted, but never in play (_sample_stems).
		if _web and stem.stream.can_be_sampled() and not AudioServer.is_stream_registered_as_sample(stem.stream):
			_unsampled.append(stem.stream)
		if spread:
			await get_tree().process_frame
	_music_players.merge(loops)
	_tension_players.merge(stems)


## Starts the loop asked for before the music pack came, once it has. Starting a loop makes it a
## browser sample (about 150 ms at the weak-laptop speed), so a pack that lands mid-stage on a quick
## start costs that frame; it still starts then: a judge in a hurry must hear the stage's track.
func _start_waiting_music() -> void:
	if _waiting_music == "" or not _music_players.has(_waiting_music):
		return
	_current_music = ""
	_switch_to(_waiting_music)


## Makes the next waiting tension stem a browser sample, out of play only (see _unsampled).
func _sample_stems() -> void:
	if _unsampled.is_empty() or in_play:
		return
	var stream: AudioStream = _unsampled.pop_front()
	if not AudioServer.is_stream_registered_as_sample(stream):
		AudioServer.register_stream_as_sample(stream)


## The web build: every loop but the menu's comes in its own pack (music.pck beside the page), so
## the title doesn't wait for 4 MB of music. It's fetched once the title is up, kept in memory
## (never the save's storage) and opened; a track asked for before it's here starts when it is.
## It's asked for a few frames after the title shows, so even on a slow line it is here long
## before a stage could start (a 4.5 MB file: under 4 s at 10 Mbit/s).
func _fetch_music_pack() -> void:
	if not _web:
		return
	# Once the title is up: opening the pack and making its loops takes the CPU a moment, and a
	# slow line's title shouldn't wait for it.
	for i in MUSIC_PACK_AFTER_FRAMES:
		await get_tree().process_frame
	var request := HTTPRequest.new()
	request.accept_gzip = false  # the browser has already unpacked a gzipped reply
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		request.queue_free()
		var file := FileAccess.open(MUSIC_PACK_FILE, FileAccess.WRITE) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
		if file:
			file.store_buffer(body)
			file.close()
		if file == null:
			push_warning("The music pack didn't load (result %d, HTTP %d, %d bytes, file %s): play stays quiet." % [result, code, body.size(), error_string(FileAccess.get_open_error())])
			return
		await get_tree().process_frame
		if not ProjectSettings.load_resource_pack(MUSIC_PACK_FILE):
			push_warning("The music pack didn't open: play stays quiet.")
			return
		await get_tree().process_frame
		await _add_music(true))
	var page := str(JavaScriptBridge.eval("location.href", true))
	if request.request(page.get_slice("?", 0).get_slice("#", 0).get_base_dir() + "/" + MUSIC_PACK) != OK:
		push_warning("The music pack couldn't be asked for.")


func _exit_tree() -> void:
	for player in _players:
		player.stop()
	for player: AudioStreamPlayer in _music_players.values():
		player.stop()
	for player: AudioStreamPlayer in _tension_players.values():
		player.stop()


## Plays an effect. `pitch` scales its pitch (and speed); `gain_db` adds to its level. On the web
## it starts at the top of the next frame, at most STARTS_PER_FRAME a frame (see there).
func play(sound_name: String, pitch := 1.0, gain_db := 0.0) -> void:
	if not _streams.has(sound_name):
		push_warning("No sound named " + sound_name)
		return
	var now := _clock
	if now - _last_played.get(sound_name, -1.0) < MIN_GAP:
		return
	_last_played[sound_name] = now
	if _web:
		if _waiting.size() >= WAITING_MAX:
			_waiting.pop_front()
		_waiting.append([sound_name, pitch, gain_db, now])
		return
	_start(sound_name, pitch, gain_db)


func _start(sound_name: String, pitch: float, gain_db: float) -> void:
	_started += 1
	var player := _free_player(_pools[sound_name])
	player.volume_db = LEVELS.get(sound_name, -6.0) + gain_db
	player.pitch_scale = pitch * (1.0 + _rng.randf_range(-PITCH_JITTER, PITCH_JITTER))
	player.play()
	played.emit(sound_name)


## Starts the effects that waited for a frame of their own, while they're still fresh.
func _start_waiting() -> void:
	_started = 0
	while not _waiting.is_empty() and _started < STARTS_PER_FRAME:
		var next: Array = _waiting.pop_front()
		if _clock - float(next[3]) > WAIT_MOST:
			continue
		if next.size() > 4:
			_start_voice(next[0], next[4], next[2])
		else:
			_start(next[0], next[1], next[2])


## A creature's voice (Voices.sound_for), panned by `pan` (-1 left to 1 right). At most
## Voices.MAX_AT_ONCE sound at once: a third stops the oldest. Same MIN_GAP as play().
func voice(sound_name: String, pan := 0.0, gain_db := 0.0) -> void:
	var player: AudioStreamPlayer2D = _voice_players.get(sound_name)
	if player == null:
		play(sound_name, 1.0, gain_db)
		return
	if _clock - _last_played.get(sound_name, -1.0) < MIN_GAP:
		return
	_last_played[sound_name] = _clock
	if _web:
		if _waiting.size() >= WAITING_MAX:
			_waiting.pop_front()
		_waiting.append([sound_name, 1.0, gain_db, _clock, pan])
		return
	_start_voice(sound_name, pan, gain_db)


func _start_voice(sound_name: String, pan: float, gain_db: float) -> void:
	_started += 1
	var player: AudioStreamPlayer2D = _voice_players[sound_name]
	_voices_on = _voices_on.filter(func(p: AudioStreamPlayer2D) -> bool: return p.playing and p != player)
	while _voices_on.size() >= Voices.MAX_AT_ONCE:
		_voices_on.pop_front().stop()
	# The 2D listener sits in the middle of the screen; a player half a screen to one side is
	# panned fully that way.
	var size := get_viewport().get_visible_rect().size
	player.position = size * 0.5 + Vector2(pan * size.x * 0.5, 0.0)
	player.volume_db = LEVELS.get(sound_name, -6.0) + gain_db
	player.pitch_scale = 1.0 + _rng.randf_range(-PITCH_JITTER, PITCH_JITTER)
	player.play()
	_voices_on.append(player)
	played.emit(sound_name)


## The voices sounding now, for the test state.
func voices_playing() -> int:
	return _voices_on.filter(func(p: AudioStreamPlayer2D) -> bool: return p.playing).size()


## Asks for the tension stem (true while a creature is near a growing wall). It fades in at once
## and out TENSION_HOLD after the last true.
func tension(on: bool) -> void:
	if on:
		_tension_until = _clock + TENSION_HOLD
	_update_tension()


## Whether the tension stem is up, for the test state.
func tension_on() -> bool:
	return _tension_on


func _update_tension() -> void:
	var want := _clock < _tension_until and _mode != "menu"
	if want == _tension_on:
		return
	_tension_on = want
	if _stem == null:
		return
	if want and not _stem.playing:
		_start_stem()
	elif _stem.playing:
		_fade(_stem, _stem_level(), TENSION_IN if want else TENSION_OUT, not want)


## Starts the current track's stem where the track is in its bars (the track is a whole number
## of the stem's length), silent, and fades it up.
func _start_stem() -> void:
	if _unsampled.has(_stem.stream):
		return
	var track := _music[0]
	var at := 0.0
	if track.playing:
		at = fposmod(track.get_playback_position(), _stem.stream.get_length())
	_stem.volume_db = -60.0
	_stem.play(at)
	_fade(_stem, _stem_level(), TENSION_IN, false)


## The last huddle: the stinger, with the music dipping under it for STINGER_HOLD, and the
## tension let go.
func stinger() -> void:
	play("stinger")
	_tension_until = -1.0
	_update_tension()
	_dip_until = _clock + STINGER_HOLD
	_refade(0.15)


## Fades the track and its stem to where they should be now (after a duck or a dip).
func _refade(seconds: float) -> void:
	if _current_music != "" and _music[0].playing:
		_fade(_music[0], _music_level(), seconds, false)
	if _stem and _stem.playing and _tension_on:
		_fade(_stem, _stem_level(), seconds, false)


func _stem_level() -> float:
	if not _tension_on:
		return -60.0
	return TENSION_LEVELS.get(_current_music, -15.0) + (PAUSE_DUCK if _ducked else 0.0) + (STINGER_DIP if _dip_until >= 0.0 else 0.0)


## The first idle player of a pool, or else the one that has played longest.
func _free_player(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	var oldest := pool[0]
	for player in pool:
		if not player.playing:
			return player
		if player.get_playback_position() > oldest.get_playback_position():
			oldest = player
	return oldest


## Sets the music: "menu", "play" (the rotation or the chosen track), any loop in MUSIC_LEVELS by
## name (a boss's, an Endless biome's) or "" for silence. Does nothing if that's already playing,
## so a new stage keeps the track going.
func music(mode: String) -> void:
	if mode == _mode:
		return
	_mode = mode
	if mode != "play":
		_switch_to(mode)
	elif Settings.value("music_track") == "all":
		_rotation = (_rotation + 1) % PLAYLIST.size()
		_switch_to(PLAYLIST[_rotation])
	else:
		_switch_to(Settings.value("music_track"))


## The loop playing now ("menu", a PLAYLIST track, or ""), for the test state.
func now_playing() -> String:
	return "" if _waiting_music != "" else _current_music


## Whether every music loop is here (on the web, once the music pack has come).
func music_ready() -> bool:
	return _music_players.has(MUSIC_PACK_PROBE)


## In play with the rotation on: crossfades to the next track as the current one ends its last loop.
func _rotate_music() -> void:
	# Four times a second is often enough (asking a web player where it is costs a little).
	if _clock < _rotate_check:
		return
	_rotate_check = _clock + ROTATE_CHECK
	if _mode != "play" or Settings.value("music_track") != "all" or not _music[0].playing:
		return
	var position := _music[0].get_playback_position()
	if position < _last_position - 1.0:
		_loops_left -= 1
	_last_position = position
	if _loops_left <= 1 and position >= _music[0].stream.get_length() - MUSIC_FADE:
		_rotation = (_rotation + 1) % PLAYLIST.size()
		_switch_to(PLAYLIST[_rotation])


## A change of the "music_track" setting takes effect at once in play. Back on "all", the
## rotation carries on from the track that's playing.
func _on_settings_changed() -> void:
	if _mode != "play":
		return
	var pinned: String = Settings.value("music_track")
	if pinned != "all":
		_switch_to(pinned)
	elif PLAYLIST.has(_current_music):
		_rotation = PLAYLIST.find(_current_music)


## Crossfades to a loop (a key of MUSIC_LEVELS, or "" for silence). Does nothing if it's playing.
## _music[0] is the current loop's player; _music[1] the one fading out.
func _switch_to(loop_name: String) -> void:
	if loop_name == _current_music:
		return
	_current_music = loop_name
	var outgoing := _music[0]
	if outgoing.playing:
		_fade(outgoing, -60.0, MUSIC_FADE, true)
	if _stem and _stem.playing:
		_fade(_stem, -60.0, MUSIC_FADE, true)
	_stem = _tension_players.get(loop_name)
	_waiting_music = ""
	if loop_name == "" or not _music_players.has(loop_name):
		# Silence, or a loop whose pack hasn't come yet: it starts when it does.
		_waiting_music = loop_name
		_music = [outgoing, outgoing]
		return
	var incoming: AudioStreamPlayer = _music_players[loop_name]
	_music = [incoming, outgoing]
	_loops_left = maxi(1, roundi(ROTATE_AFTER / incoming.stream.get_length()))
	_last_position = 0.0
	incoming.volume_db = -40.0
	incoming.play()
	_fade(incoming, _music_level(), MUSIC_FADE, false)
	if _stem and _tension_on:
		_start_stem()


## Lowers the music while the game is paused.
func duck(on: bool) -> void:
	if on == _ducked:
		return
	_ducked = on
	_refade(0.25)


func _fade(player: AudioStreamPlayer, to_db: float, seconds: float, then_stop: bool) -> void:
	var previous: Tween = _fades.get(player)
	if previous:
		previous.kill()
	var tween := create_tween()
	tween.tween_property(player, "volume_db", to_db, seconds)
	if then_stop:
		tween.tween_callback(player.stop)
	_fades[player] = tween


func _music_level() -> float:
	return MUSIC_LEVELS.get(_current_music, -12.0) + (PAUSE_DUCK if _ducked else 0.0) + (STINGER_DIP if _dip_until >= 0.0 else 0.0)
