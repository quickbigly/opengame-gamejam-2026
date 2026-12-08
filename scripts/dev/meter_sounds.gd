extends SceneTree
## Meters every effect in res://audio as it stands (sound_meter.gd), without remaking anything:
##   dev -Godot --headless --path . --script res://scripts/dev/meter_sounds.gd

const SoundMeter := preload("res://scripts/dev/sound_meter.gd")


func _initialize() -> void:
	print(SoundMeter.header())
	var names := Array(DirAccess.get_files_at("res://audio")).filter(func(f: String) -> bool:
		return f.ends_with(".wav") and not f.begins_with("music_"))
	names.sort()
	for file_name: String in names:
		var wav := SoundMeter.read_wav("res://audio/" + file_name)
		print(SoundMeter.row(file_name.get_basename(), wav["samples"], wav["rate"]))
	quit()
