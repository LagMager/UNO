class_name SettingsPanel
extends RefCounted

## The game's settings (volume, music, window mode), saved in user://settings.cfg and applied
## at startup. They are changed in the main menu, on the brass plate of the phonograph.

const PATH := "user://settings.cfg"
const MUSIC_BUS := "Music"


## Reads the saved settings and applies them (called once when the game starts).
static func apply_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		ensure_buses()
		return
	_apply(float(cfg.get_value("audio", "volume", 0.8)), bool(cfg.get_value("video", "fullscreen", false)),
		float(cfg.get_value("audio", "music", 0.8)))


## The music has a bus of its own, so it can be turned down apart from the rest.
static func ensure_buses() -> void:
	if AudioServer.get_bus_index(MUSIC_BUS) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, MUSIC_BUS)
		AudioServer.set_bus_send(i, "Master")


static func _apply(volume: float, fullscreen: bool, music := 0.8) -> void:
	ensure_buses()
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)
	var m := AudioServer.get_bus_index(MUSIC_BUS)
	AudioServer.set_bus_volume_db(m, linear_to_db(maxf(music, 0.0001)))
	AudioServer.set_bus_mute(m, music <= 0.001)
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
