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
]
## Playback level per effect, in dB. The files peak at -3 dBFS (interface at -6). Set by meter:
## after the softening pass (make_sounds.gd's _soften), each effect plays as loud (loudest 50 ms,
## above 120 Hz) as it did before it, except that none was raised more than 1 dB to get there
## (Break, Turn and Capture, whose bright layers were cut, are a little quieter). Wall Start and
## Capture were then remade without crackle (heard as jarring and crunchy) and set 1.5 dB under
## where they were.
const LEVELS := {
	"ui_move": -7.2, "ui_select": -3.9, "ui_back": -4.6, "turn": -12.1, "blocked": -12.0,
	"wall_start": -6.0, "snap": -3.7, "capture": -4.6, "break": -1.4, "shield": -1.0,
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
## tracks (RMS -17.4, -15.5 and -19.0) are set to sit with them.
const MUSIC_LEVELS := {
	"menu": -14.0, "waddle_parade": -9.0, "aurora": -9.0, "fishing_hole": -9.0,
	"snowfall_waltz": -9.0, "last_mitten": -9.0,
	"boss_bull": -9.8, "boss_leopard": -11.8, "boss_storm": -8.7,
}
## The gameplay tracks, in rotation order (Settings' "music_track" options list them in this order).
## With the setting on "all", play moves to the next track once the current one has played whole
## loops for about ROTATE_AFTER seconds (at least one loop), and each new run starts on the next.
const PLAYLIST := ["waddle_parade", "aurora", "fishing_hole", "snowfall_waltz", "last_mitten"]
const ROTATE_AFTER := 90.0
const VOICES := 10
const MIN_GAP := 0.04
const PITCH_JITTER := 0.025
const MUSIC_FADE := 1.2
## How far the music drops while paused.
const PAUSE_DUCK := -8.0

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _last_played := {}
var _music: Array[AudioStreamPlayer] = []
var _music_streams := {}
## What the game asked for: "menu", "play" or "".
var _mode := ""
## The loop playing now: a key of MUSIC_LEVELS, or "".
var _current_music := ""
## Rotation: the PLAYLIST index it's on, the loops the current track has left, and the last
## playback position seen (a drop means the loop wrapped).
var _rotation := -1
var _loops_left := 0
var _last_position := 0.0
var _ducked := false
var _fades := {}
var _rng := RandomNumberGenerator.new()
## Seconds of engine time, so MIN_GAP holds on the game's clock (and under `--write-movie`).
var _clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
	_add_bus_chain()
	Settings.apply()
	Settings.changed.connect(_on_settings_changed)

	for sound_name in SOUNDS:
		# A sound not generated yet (`dev -Sounds` runs with this autoload loaded) is skipped.
		var path := "res://audio/%s.wav" % sound_name
		if ResourceLoader.exists(path):
			_streams[sound_name] = load(path)
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_players.append(player)
	for loop_name in MUSIC_LEVELS:
		_music_streams[loop_name] = load("res://audio/music_%s.wav" % loop_name)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.volume_db = -80.0
		add_child(player)
		_music.append(player)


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
	_rotate_music()


func _exit_tree() -> void:
	for player in _players + _music:
		player.stop()


## Plays an effect. `pitch` scales its pitch (and speed); `gain_db` adds to its level.
func play(sound_name: String, pitch := 1.0, gain_db := 0.0) -> void:
	var stream: AudioStream = _streams.get(sound_name)
	if stream == null:
		push_warning("No sound named " + sound_name)
		return
	var now := _clock
	if now - _last_played.get(sound_name, -1.0) < MIN_GAP:
		return
	_last_played[sound_name] = now
	var player := _free_player()
	player.stream = stream
	player.volume_db = LEVELS.get(sound_name, -6.0) + gain_db
	player.pitch_scale = pitch * (1.0 + _rng.randf_range(-PITCH_JITTER, PITCH_JITTER))
	player.play()
	played.emit(sound_name)


## The first idle player, or else the one that has played longest.
func _free_player() -> AudioStreamPlayer:
	var oldest := _players[0]
	for player in _players:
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
	return _current_music


## In play with the rotation on: crossfades to the next track as the current one ends its last loop.
func _rotate_music() -> void:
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
## _music[0] is the current loop's player; _music[1] is the one fading out or idle.
func _switch_to(loop_name: String) -> void:
	if loop_name == _current_music:
		return
	_current_music = loop_name
	var outgoing := _music[0]
	var incoming := _music[1]
	_music.reverse()
	if outgoing.playing:
		_fade(outgoing, -60.0, MUSIC_FADE, true)
	if loop_name == "":
		return
	incoming.stream = _music_streams[loop_name]
	_loops_left = maxi(1, roundi(ROTATE_AFTER / incoming.stream.get_length()))
	_last_position = 0.0
	incoming.volume_db = -40.0
	incoming.play()
	_fade(incoming, _music_level(), MUSIC_FADE, false)


## Lowers the music while the game is paused.
func duck(on: bool) -> void:
	if on == _ducked:
		return
	_ducked = on
	if _music[0].playing:
		_fade(_music[0], _music_level(), 0.25, false)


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
	return MUSIC_LEVELS.get(_current_music, -12.0) + (PAUSE_DUCK if _ducked else 0.0)
