class_name MusicDirector
extends Node

## The game's music, one song at a time, always faded: a new song fades in while the old one
## fades out (a crossfade), and stopping fades out. Lives under the scene tree's root (made on
## first use, it outlives scene changes), on the Music bus (its slider in Ajustes).
##   MusicDirector.play(MusicDirector.MENU)        # crossfade to a song (no-op if it is on)
##   MusicDirector.stop(2.0)                        # fade everything out
##   MusicDirector.duck(0.4, 0.5)                   # lower it for a moment (a thunder, a shot)

const MENU := preload("res://assets/audio/music/menu_theme.mp3")
const DEVIL := preload("res://assets/audio/music/devil_theme.mp3")
const BOSS := preload("res://assets/audio/music/boss_duel.mp3")
const COMIC := preload("res://assets/audio/music/comic_theme.mp3")

## Each song's own level (they come out of the generator at different loudness).
const LEVEL := {
	"menu_theme": -6.0,
	"devil_theme": -4.0,
	"boss_duel": -8.0,
	"comic_theme": -6.0,
	"map_theme": -6.0,
}

var _players: Array[AudioStreamPlayer] = []
var _current := 0
var _fades: Array[Tween] = [null, null]
var _duck_tween: Tween


static func _director() -> MusicDirector:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	if _instance != null and is_instance_valid(_instance):
		return _instance
	var d := tree.root.get_node_or_null("MusicDirector") as MusicDirector
	if d == null:
		d = MusicDirector.new()
		d.name = "MusicDirector"
		d.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(d)
		d._build()
	_instance = d
	return d


static var _instance: MusicDirector


func _build() -> void:
	SettingsPanel.ensure_buses()
	# closing the window: the music fades out first, then the game quits
	(Engine.get_main_loop() as SceneTree).auto_accept_quit = false
	for i: int in range(2):
		var p := AudioStreamPlayer.new()
		p.bus = SettingsPanel.MUSIC_BUS
		p.volume_db = -80.0
		add_child(p)
		_players.append(p)


## Crossfades to `stream` over `fade` seconds (from silence if nothing is playing).
## The circle-map song, loaded if it is in the project (null until it is).
static func map_theme() -> AudioStream:
	const PATH := "res://assets/audio/music/map_theme.mp3"
	return load(PATH) as AudioStream if ResourceLoader.exists(PATH) else null


static func play(stream: AudioStream, fade := 2.5, from_start := true) -> void:
	var d := _director()
	if d == null:
		return
	if d.is_node_ready():
		d._play(stream, fade, from_start)
	else:   # (made this frame: it joins the tree, with its players, at the end of it)
		d.ready.connect(func() -> void: d._play(stream, fade, from_start), CONNECT_ONE_SHOT)


static func stop(fade := 2.0) -> void:
	var d := _director()
	if d != null and d.is_node_ready():
		d._fade_out(d._current, fade)


## Dips the music by `db` for `hold` seconds, then back (something loud is happening).
static func duck(hold := 0.6, db := -14.0) -> void:
	var d := _director()
	if d == null or not d.is_node_ready():
		return
	if d._duck_tween != null:
		d._duck_tween.kill()
	d._duck_tween = d.create_tween()
	d._duck_tween.tween_method(d._set_duck, 0.0, db, 0.08)
	d._duck_tween.tween_interval(hold)
	d._duck_tween.tween_method(d._set_duck, db, 0.0, 1.4).set_trans(Tween.TRANS_SINE)


static func is_playing(stream: AudioStream) -> bool:
	var d := _director()
	if d == null or d._players.is_empty():
		return false
	var p := d._players[d._current]
	return p.playing and p.stream == stream


var _duck := 0.0
var _gain := [0.0, 0.0]


func _set_duck(v: float) -> void:
	_duck = v
	_apply(0)
	_apply(1)


func _apply(i: int) -> void:
	var p := _players[i]
	var lvl: float = LEVEL.get(_key(p.stream), -6.0)
	p.volume_db = linear_to_db(maxf(float(_gain[i]), 0.0001)) + lvl + _duck


func _set_gain(v: float, i: int) -> void:
	_gain[i] = v
	_apply(i)


static func _key(s: AudioStream) -> String:
	if s == null:
		return ""
	return s.resource_path.get_file().get_basename()


func _play(stream: AudioStream, fade: float, from_start: bool) -> void:
	if _players.is_empty():
		return
	var cur := _players[_current]
	if cur.stream == stream and cur.playing:
		return
	_fade_out(_current, fade)
	_current = 1 - _current
	var p := _players[_current]
	if p.stream != stream:
		p.stream = stream
		_loop(stream)
	if from_start or not p.playing:
		p.play()
	if _fades[_current] != null:
		_fades[_current].kill()
	_set_gain(0.0, _current)
	var t := create_tween()
	t.tween_method(_set_gain.bind(_current), 0.0, 1.0, maxf(fade, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fades[_current] = t


func _fade_out(i: int, fade: float) -> void:
	if _players.is_empty() or not _players[i].playing:
		return
	if _fades[i] != null:
		_fades[i].kill()
	var p := _players[i]
	var t := create_tween()
	t.tween_method(_set_gain.bind(i), float(_gain[i]), 0.0, maxf(fade, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(p.stop)
	_fades[i] = t


static func _loop(s: AudioStream) -> void:
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true


var _closing := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _closing:
		_closing = true
		_fade_out(_current, 0.9)
		await get_tree().create_timer(1.0, true, false, true).timeout
		get_tree().quit()
