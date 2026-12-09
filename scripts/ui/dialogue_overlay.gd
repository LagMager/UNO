class_name DialogueOverlay
extends Control

## A cutscene over whatever is on screen: black letterbox bars slide in, and the lines are typed
## one by one, like a comic: a character's line in a speech bubble with its tail pointing at
## whoever says it (speaker_anchor gives where they are on screen), the narration in a caption box
## of old paper. Click or Enter finishes the line being typed, then goes to the next; Space held
## (the skip arrow) ends it all. After a while on one line a small tag tells how to go on.
## While it plays it swallows the mouse, so the table behind can't be touched.
##
##   await overlay.play(lines)   # lines: [{"who": "LUCIFER", "text": "..."}, ...]
##   overlay.bark("Cosquillas.")  # a short subtitle that fades, without blocking
##
## A line may also carry "cue" (line_started is emitted with it, so the scene behind
## can change as it is read) and "point" (resolved by point_resolver into a screen
## Rect2 that gets a pulsing frame, for the tutorial).
##
## Lines are data (see scripts/content/devil_prologue.gd).

signal finished
## Emitted as each line starts, before it is typed.
signal line_started(index: int, line: Dictionary)
## Someone starts saying something (a line or a bark): who, and what.
signal said(who: String, text: String)
## The typing reached a stressed word: "savour" (*word*), "weight" (_word_), "threat" (^word^).
signal stressed(who: String, kind: String)

const NAME_FONT := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const TEXT_FONT := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
const NARRATION_FONT := preload("res://assets/fonts/IMFellEnglish-Italic.ttf")
const CREAM := Color("#e8dcc0")
const EMBER := Color(0.95, 0.32, 0.12)
const INK := Color(0.02, 0.016, 0.015)
const BAR := 0.13            # letterbox height, fraction of the screen
const PAPER := Color(0.93, 0.88, 0.76)       # the bubbles and captions
const BUBBLE_W := 400.0          # beside the speaker: it never covers the scene
const NUDGE_AFTER := 4.0
const TYPE_FONT := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const HAND_FONT := preload("res://assets/fonts/PatrickHand-Regular.ttf")   # the bubbles: hand-lettered (OFL)
const CHARS_PER_SECOND := 52.0
## Who talks how: a voice (syllables per letter, sfx_duelo.py) and a bubble of their own.
const VOICES := {
	"devil": ["res://assets/sfx/voice_devil_0.wav", "res://assets/sfx/voice_devil_1.wav", "res://assets/sfx/voice_devil_2.wav", "res://assets/sfx/voice_devil_3.wav", "res://assets/sfx/voice_devil_4.wav"],
	"player": ["res://assets/sfx/voice_player_0.wav", "res://assets/sfx/voice_player_1.wav", "res://assets/sfx/voice_player_2.wav", "res://assets/sfx/voice_player_3.wav", "res://assets/sfx/voice_player_4.wav"],
	"narr": ["res://assets/sfx/voice_narr_0.wav", "res://assets/sfx/voice_narr_1.wav", "res://assets/sfx/voice_narr_2.wav", "res://assets/sfx/voice_narr_3.wav"],
}
## (who says what is set by the screen: the names that are "the player")
var player_names: Array[String] = ["TÚ"]
const DEVIL_PAPER := Color(0.07, 0.04, 0.035)
const DEVIL_EDGE := Color(0.78, 0.2, 0.06)
const BONE := Color(0.93, 0.86, 0.72)

var _top: ColorRect
var _bottom: ColorRect
var _box: PanelContainer
var _name: Label
var _text: RichTextLabel
var _plain := ""                        # the line as written (the label holds it in [pop] tags)
var _pop_fx := TypePopEffect.new()      # each letter drops in as it is typed
var _speed: PackedFloat32Array = []      # per letter: how fast it is typed (emphasis, pauses)
var _tail: Control
var _nudge: PanelContainer
var _idle := 0.0
var _mode := "box"            # "bubble" (a character, pointing at them), "caption" (narration), "box"
var _anchor := Vector2.INF
var _sb_box: StyleBoxFlat
var _sb_bubble: StyleBoxFlat
var _sb_caption: StyleBoxFlat
var _pop: Tween
## who -> where they are on screen (Vector2.INF: nowhere to point at). Set by the screen's owner.
var speaker_anchor: Callable = Callable()
## who -> the name shown on their line ("???" for someone not introduced yet); else `who` itself.
var display_names := {}
var _skip: HoldSkip
var _bark: Label
var _bark_box: PanelContainer
var _bark_who := ""
var _bark_tail: Control
var _bark_at := Vector2.INF     # where the speaker is (the tail's tip)
var _bark_typed := -1
var _bark_tween: Tween
var _bars_tween: Tween
var _voice_streams := {}
var _voice_pool: Array[AudioStreamPlayer] = []
var _voice_i := 0
var _last_voiced := -1
var _voice := "narr"
var _shout := false             # a cry or a threat: a spiky bubble that shakes
var _devil := false             # his bubble is black paper and ember
var _stress: Array = []         # [letter index, kind] of each stressed word in the line
var _stress_next := 0
var _jolt := 0.0                # the bubble's shake, when a stressed word lands
var _bubble_bg: Control
var _grit: ColorRect

var _lines: Array = []
var _index := -1
var _typing := false
var _shown := 0.0
var _playing := false
## point name -> Rect2 on screen (or Rect2() for nothing). Set by whoever owns the screen.
var point_resolver: Callable = Callable()
var _frame: Control
var _frame_rect := Rect2()
var _time := 0.0
var _cinematic := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = _bar()
	_bottom = _bar()
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.draw.connect(_draw_frame)
	add_child(_frame)

	_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.025, 0.02, 0.92)
	sb.border_color = Color(0.45, 0.12, 0.06)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	_sb_box = sb
	# a comic speech bubble: paper, a thick ink line, round
	# (the bubble's body is drawn by hand behind the text: _draw_bubble)
	_sb_bubble = StyleBoxFlat.new()
	_sb_bubble.draw_center = false
	_sb_bubble.content_margin_left = 30
	_sb_bubble.content_margin_right = 30
	_sb_bubble.content_margin_top = 18
	_sb_bubble.content_margin_bottom = 22
	# a caption box, like the comic's: old paper, square
	_sb_caption = StyleBoxFlat.new()
	_sb_caption.bg_color = PAPER
	_sb_caption.border_color = INK
	_sb_caption.set_border_width_all(2)
	_sb_caption.content_margin_left = 16
	_sb_caption.content_margin_right = 16
	_sb_caption.content_margin_top = 8
	_sb_caption.content_margin_bottom = 10
	_box.add_theme_stylebox_override("panel", sb)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_bg = Control.new()
	_bubble_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bubble_bg.draw.connect(_draw_bubble)
	add_child(_bubble_bg)
	add_child(_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_box.add_child(col)
	_name = _label(NAME_FONT, 24, EMBER)
	col.add_child(_name)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.install_effect(_pop_fx)
	_text.add_theme_font_override("normal_font", TEXT_FONT)
	_text.add_theme_font_size_override("normal_font_size", 24)
	_text.add_theme_color_override("default_color", CREAM)
	_text.add_theme_color_override("font_outline_color", INK)
	_text.add_theme_constant_override("outline_size", 6)
	_text.custom_minimum_size.y = 70
	col.add_child(_text)
	# the bubble's tail, drawn over the bubble's edge so it joins it
	_tail = Control.new()
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tail.draw.connect(_draw_tail)
	add_child(_tail)
	_tail.visible = false     # (the tail is part of the hand-drawn bubble now)
	# the lettering is not HD: read back on a coarse grid, like the scene
	_grit = ColorRect.new()
	_grit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://resources/shaders/ledger_pixel.gdshader")
	gm.set_shader_parameter("px", 2.0)
	gm.set_shader_parameter("amount", 0.75)
	gm.set_shader_parameter("levels", 24.0)
	gm.set_shader_parameter("dither_amount", 0.35)
	_grit.material = gm
	add_child(_grit)
	for k: String in VOICES:
		var arr: Array = []
		for path: String in VOICES[k]:
			arr.append(load(path))
		_voice_streams[k] = arr
	for i: int in range(4):
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		_voice_pool.append(pl)
	# after a while on one line: a little tag of paper with an arrow
	_nudge = PanelContainer.new()
	var ns := StyleBoxFlat.new()
	ns.bg_color = PAPER
	ns.border_color = INK
	ns.set_border_width_all(2)
	ns.content_margin_left = 14
	ns.content_margin_right = 12
	ns.content_margin_top = 4
	ns.content_margin_bottom = 4
	ns.shadow_color = Color(0, 0, 0, 0.5)
	ns.shadow_size = 4
	ns.shadow_offset = Vector2(3, 3)
	_nudge.add_theme_stylebox_override("panel", ns)
	_nudge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nudge.modulate.a = 0.0
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 10)
	_nudge.add_child(nrow)
	var nl := _label(TYPE_FONT, 18, INK)
	nl.add_theme_constant_override("outline_size", 0)
	nl.text = "Clic para seguir"
	nrow.add_child(nl)
	var na := _label(TEXT_FONT, 16, Color(0.55, 0.12, 0.05))
	na.add_theme_constant_override("outline_size", 0)
	na.text = "\u25B6"
	nrow.add_child(na)
	add_child(_nudge)

	# skip: the arrow held until its ring fills (or hold Esc), like the comic's
	_skip = HoldSkip.new()
	_skip.skipped.connect(skip)
	add_child(_skip)

	# a line said in passing: a small black bubble by his head, typed with his voice
	_bark_box = PanelContainer.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = DEVIL_PAPER
	bs.border_color = DEVIL_EDGE
	bs.set_border_width_all(3)
	bs.set_corner_radius_all(22)
	bs.content_margin_left = 22
	bs.content_margin_right = 22
	bs.content_margin_top = 12
	bs.content_margin_bottom = 14
	bs.shadow_color = Color(0, 0, 0, 0.55)
	bs.shadow_size = 2
	bs.shadow_offset = Vector2(6, 7)
	_bark_box.add_theme_stylebox_override("panel", bs)
	_bark_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bark_box.modulate.a = 0.0
	add_child(_bark_box)
	# its tail, over the box's edge, reaching for his mouth (a bubble with no tail floated)
	_bark_tail = Control.new()
	_bark_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bark_tail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bark_tail.draw.connect(_draw_bark_tail)
	add_child(_bark_tail)
	_bark = _label(HAND_FONT, 23, BONE)
	_bark.add_theme_constant_override("outline_size", 0)
	_bark.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bark.custom_minimum_size.x = 300
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bark_box.add_child(row)
	row.add_child(_bark)
	# the colour he asks for, a blot of it at the end of his line, trembling a little
	_swatch = Control.new()
	_swatch.custom_minimum_size = Vector2(48, 48)
	_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swatch.visible = false
	_swatch.draw.connect(_draw_swatch)
	row.add_child(_swatch)

	_set_open(false, true)
	resized.connect(_layout)
	_layout()


func is_playing() -> bool:
	return _playing


## A cinematic scene (black bars) is on: the game's own UI steps aside.
func is_cinematic() -> bool:
	return _playing and _cinematic


## Plays the lines; returns (as a coroutine) when the last one is dismissed or skipped.
## cinematic = false: no letterbox (the tutorial's asides, so the table stays in view).
func play(lines: Array, cinematic := true) -> void:
	if lines.is_empty():
		return
	_cinematic = cinematic
	_lines = lines.duplicate()
	_index = -1
	_playing = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_skip.reset()
	_set_open(true)
	_next()
	await finished


## Ends the cutscene now (Saltar, or the screen being left).
func skip() -> void:
	if not _playing:
		return
	_playing = false
	_typing = false
	_frame_rect = Rect2()
	_frame.queue_redraw()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_open(false)
	finished.emit()


## A line said in passing during play: shown at the top, then it fades.
func bark(text: String, who: String = "", swatch := Color(0, 0, 0, 0)) -> void:
	if text.is_empty():
		return
	_swatch_col = swatch
	_swatch.visible = swatch.a > 0.0
	_bark.custom_minimum_size.x = 230 if _swatch.visible else 300
	text = _emphasis(text)[0]
	_bark.text = text.to_upper()
	_bark.visible_characters = 0
	_bark_who = who
	_bark_typed = -1
	said.emit(who, text)
	_bark_box.reset_size()
	_place_bark()
	_bark_box.pivot_offset = Vector2(0, _bark_box.size.y)
	_bark_box.scale = Vector2(0.3, 0.6)
	if _bark_tween != null:
		_bark_tween.kill()
	var n := text.length()
	_bark_tween = create_tween()
	_bark_tween.tween_property(_bark_box, "modulate:a", 1.0, 0.1)
	_bark_tween.parallel().tween_property(_bark_box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bark_tween.parallel().tween_method(_type_bark, 0, n, n / CHARS_PER_SECOND)
	_bark_tween.tween_interval(1.6 + n * 0.03)
	_bark_tween.tween_property(_bark_box, "modulate:a", 0.0, 0.35)
	_bark_tween.parallel().tween_property(_bark_box, "scale", Vector2(0.9, 0.9), 0.35)


func _type_bark(k: int) -> void:
	_bark.visible_characters = k
	if k == _bark_typed or k <= 0:
		return
	_bark_typed = k
	var ch := _bark.text[k - 1]
	if ch == " " or k % 3 != 0:
		return
	var arr: Array = _voice_streams.get("player" if player_names.has(_bark_who) else "devil", [])
	if arr.is_empty():
		return
	var pl := _voice_pool[_voice_i % _voice_pool.size()]
	_voice_i += 1
	pl.stream = arr[ch.unicode_at(0) % arr.size()]
	pl.pitch_scale = 1.0 + (ch.unicode_at(0) % 7 - 3) * 0.025
	pl.volume_db = -9.0
	pl.play()


## Beside the speaker's head (or up top if he is nowhere), kept on screen.
func _place_bark() -> void:
	var a: Vector2 = speaker_anchor.call(_bark_who) if (speaker_anchor.is_valid() and not _bark_who.is_empty()) else Vector2.INF
	_bark_at = a if a != Vector2.INF and a.y <= size.y * 0.8 else Vector2.INF
	var sz := _bark_box.size
	if a == Vector2.INF or a.y > size.y * 0.8:
		_bark_box.position = Vector2((size.x - sz.x) * 0.5, size.y * BAR * 0.5 + 20.0)
	else:
		_bark_box.position = Vector2(clampf(a.x + 80.0, 20.0, size.x - sz.x - 20.0), clampf(a.y - sz.y, 20.0, size.y - sz.y - 200.0))


## The bark's tail: a wedge out of the bubble's lower left edge toward his head, fading with it.
func _draw_bark_tail() -> void:
	var a := _bark_box.modulate.a
	if a <= 0.01 or _bark_at == Vector2.INF:
		return
	var o := global_position - _bark_tail.global_position
	var r := Rect2(_bark_box.position + o + _bark_box.pivot_offset * (Vector2.ONE - _bark_box.scale), _bark_box.size * _bark_box.scale)
	var tip := _bark_at - global_position + o
	var edge := r.position.x + 1.5
	var by := clampf(tip.y, r.position.y + 26.0, r.end.y - 22.0)
	var pa := Vector2(edge, by - 10.0)
	var pb := Vector2(edge, by + 10.0)
	# (not all the way to his head: most of the way, so it points without touching his face)
	var t := Vector2(edge - clampf(absf(edge - tip.x) * 0.6, 22.0, 70.0), lerpf(by, tip.y, 0.6))
	_bark_tail.draw_colored_polygon(PackedVector2Array([pa + Vector2(8, 0), pb + Vector2(8, 0), t]), Color(DEVIL_PAPER, a))
	_bark_tail.draw_line(pa, t, Color(DEVIL_EDGE, a), 3.0, true)
	_bark_tail.draw_line(pb, t, Color(DEVIL_EDGE, a), 3.0, true)


func _next() -> void:
	_index += 1
	if _index >= _lines.size():
		skip()
		return
	var line: Dictionary = _lines[_index]
	line_started.emit(_index, line)
	if not _playing:
		return
	_frame_rect = Rect2()
	var point: String = str(line.get("point", ""))
	if not point.is_empty() and point_resolver.is_valid():
		_frame_rect = point_resolver.call(point)
	_frame.queue_redraw()
	var who: String = str(line.get("who", ""))
	_name.text = str(display_names.get(who, who))
	_name.visible = not who.is_empty()
	_anchor = speaker_anchor.call(who) if (not who.is_empty() and speaker_anchor.is_valid()) else Vector2.INF
	_mode = "caption" if who.is_empty() else ("bubble" if _anchor != Vector2.INF else "box")
	_voice = "narr" if who.is_empty() else ("player" if player_names.has(who) else "devil")
	_devil = _voice == "devil" and _mode == "bubble"
	var raw := str(line.get("text", ""))
	_shout = raw.contains("!") or raw.contains("^")
	_style()
	# a comic's lettering: capitals in the bubbles
	if _mode == "bubble":
		raw = raw.to_upper()
	var parsed := _emphasis(raw)
	_stress = parsed[3]
	_stress_next = 0
	_last_voiced = -1
	_jolt = 0.6 if _shout else 0.0
	_plain = parsed[0]
	_text.text = "[pop]%s[/pop]" % parsed[1]
	_speed = parsed[2]
	said.emit(who, _plain)
	_pop_fx.shown = 0.0
	_shown = 0.0
	_typing = true
	_idle = 0.0
	_nudge.modulate.a = 0.0
	_layout()
	_layout.call_deferred()
	if _mode == "bubble":
		# it pops out of whoever says it
		if _pop != null:
			_pop.kill()
		_box.scale = Vector2(0.35, 0.35)
		_box.modulate.a = 0.0
		_pop = create_tween().set_parallel(true)
		_box.scale = Vector2(0.2, 0.5) if not _shout else Vector2(0.5, 0.2)
		_pop.tween_property(_box, "scale", Vector2.ONE, 0.36 if not _shout else 0.24).set_trans(Tween.TRANS_ELASTIC if _shout else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pop.tween_property(_box, "modulate:a", 1.0, 0.14)
	else:
		_box.scale = Vector2.ONE
		_box.modulate.a = 1.0


## The look of the line: a speech bubble (ink on paper), a caption (paper, italic), or the old box.
func _style() -> void:
	var paper := _mode != "box"
	_box.add_theme_stylebox_override("panel", _sb_bubble if _mode == "bubble" else (_sb_caption if _mode == "caption" else _sb_box))
	# the bubbles' lettering inked heavier (a pen, not a pencil)
	var inked := FontVariation.new()
	inked.base_font = HAND_FONT
	inked.variation_embolden = 0.45
	inked.spacing_glyph = 1
	_text.add_theme_font_override("normal_font", inked if _mode == "bubble" else (NARRATION_FONT if _mode == "caption" else TEXT_FONT))
	# bold for the emphasis: the same face, thickened (none of these fonts ships a bold)
	var bold := FontVariation.new()
	bold.base_font = HAND_FONT if _mode == "bubble" else (NARRATION_FONT if _mode == "caption" else TEXT_FONT)
	bold.variation_embolden = 0.9
	_text.add_theme_font_override("bold_font", bold)
	_text.add_theme_color_override("default_color", BONE if _devil else (INK if paper else CREAM))
	_text.add_theme_constant_override("outline_size", 0 if paper else 6)
	_text.add_theme_font_size_override("normal_font_size", 27 if _mode == "bubble" else (25 if paper else 24))
	_text.add_theme_constant_override("line_separation", -2 if _mode == "bubble" else 0)
	_text.custom_minimum_size.y = 0 if paper else 70
	_name.add_theme_color_override("font_color", DEVIL_EDGE if _devil else (Color(0.55, 0.1, 0.04) if paper else EMBER))
	_name.add_theme_constant_override("outline_size", 0 if paper else 6)
	_name.add_theme_font_size_override("font_size", 18 if _mode == "bubble" else (18 if paper else 24))
	_tail.visible = false


func _advance() -> void:
	if not _playing:
		return
	if _typing:
		_typing = false
		_shown = 1000000.0
		_pop_fx.shown = _shown
	else:
		_next()


func _process(delta: float) -> void:
	_time += delta
	_jolt = move_toward(_jolt, 0.0, delta * 2.5)
	_process_swatch()
	_bubble_bg.queue_redraw()
	var showing := _playing and _box.visible and _mode != "box"
	_grit.visible = showing
	if showing:
		# keep the box fitted to its text (it grows as lines wrap: never cut)
		if _typing:
			var w := _box.size.x
			_box.reset_size()
			_box.size.x = w
			if _mode == "bubble":
				_place_box()
		var r := Rect2(_box.position, _box.size * _box.scale).grow(16.0)
		_grit.position = r.position
		_grit.size = r.size
		if _mode == "bubble" and _jolt > 0.0:
			_box.position += Vector2(sin(_time * 61.0), cos(_time * 53.0)) * _jolt * 5.0
	if _typing:
		_voice_letters()
	if _frame_rect.has_area():
		_frame.queue_redraw()
	if _mode == "bubble":
		_tail.queue_redraw()
	if _playing and _mode == "bubble" and speaker_anchor.is_valid() and _index >= 0 and _index < _lines.size():
		# the bubble follows whoever is talking
		var a: Vector2 = speaker_anchor.call(str(_lines[_index].get("who", "")))
		if a != Vector2.INF:
			_anchor = a
			_place_box()
	if _playing and not _typing:
		_idle += delta
		var show := 1.0 if _idle > NUDGE_AFTER else 0.0
		_nudge.modulate.a = move_toward(_nudge.modulate.a, show, delta * (1.5 if show > 0.0 else 6.0))
		if _cinematic:
			# down in the black bar, bottom right: clear of your bubble, which sits right above it
			_nudge.position = Vector2(size.x - _nudge.size.x - 40.0, size.y * (1.0 - BAR * 0.5) - _nudge.size.y * 0.5 - absf(sin(_time * 3.0)) * 3.0)
		else:
			_nudge.position.y = size.y - _nudge.size.y - 14.0 - absf(sin(_time * 3.0)) * 4.0
	if not _typing:
		return
	var at := clampi(int(_shown), 0, maxi(_speed.size() - 1, 0))
	_shown += delta * CHARS_PER_SECOND * (_speed[at] if not _speed.is_empty() else 1.0)
	_pop_fx.shown = _shown
	if _shown >= float(_plain.length()) + TypePopEffect.SPREAD:
		_typing = false


func _gui_input(event: InputEvent) -> void:
	if _playing and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not _playing or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:   # (Space held: the skip arrow)
		_advance()
		get_viewport().set_input_as_handled()


func _set_open(open: bool, instant := false) -> void:
	_box.visible = open
	_skip.visible = open
	_tail.visible = false
	if not open:
		_nudge.modulate.a = 0.0
	var h := size.y * BAR if _cinematic else 0.0
	if _bars_tween != null:
		_bars_tween.kill()
	if instant:
		_top.size.y = h if open else 0.0
		_bottom.size.y = h if open else 0.0
		_bottom.position.y = size.y - _bottom.size.y
		return
	_bars_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bars_tween.tween_property(_top, "size:y", h if open else 0.0, 0.6)
	_bars_tween.tween_property(_bottom, "size:y", h if open else 0.0, 0.6)
	_bars_tween.tween_property(_bottom, "position:y", size.y - (h if open else 0.0), 0.6)


func _layout() -> void:
	var open := _playing and _cinematic
	var h := size.y * BAR if open else 0.0
	_top.position = Vector2.ZERO
	_top.size = Vector2(size.x, h)
	_bottom.size = Vector2(size.x, h)
	_bottom.position = Vector2(0, size.y - h)
	# a cutscene speaks from the bottom; the tutorial's asides from the top, so the
	# hand and the buttons it points at stay in view
	var w := minf(size.x - 80.0, 900.0 if _cinematic else 680.0)
	if _mode == "bubble":
		w = minf(size.x - 80.0, BUBBLE_W)
	elif _mode == "caption":
		w = minf(size.x - 80.0, 760.0)
	_box.size = Vector2(w, 0)
	_box.reset_size()
	_box.size.x = w
	_box.pivot_offset = Vector2(w * 0.5, _box.size.y)
	if _mode == "bubble":
		_place_box()
	elif _mode == "caption":
		_box.position = Vector2(40.0, (size.y * BAR if _cinematic else 0.0) + 22.0)
	else:
		var y := size.y * (1.0 - BAR) - _box.size.y - 16.0 if _cinematic else size.y * 0.14
		_box.position = Vector2((size.x - w) * 0.5, y)
	_nudge.reset_size()
	if not _cinematic:
		_nudge.position.x = (size.x - _nudge.size.x) * 0.5
	_skip.position = Vector2(size.x - _skip.size.x - 20.0, 14.0)
	if _bark_box.modulate.a > 0.0:
		_place_bark()


## The tutorial's pointer: an ember frame breathing around what is being explained.
func _draw_frame() -> void:
	if not _frame_rect.has_area():
		return
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	var r := _frame_rect.grow(6.0 + pulse * 4.0)
	r.position -= global_position
	_frame.draw_rect(r, Color(EMBER, 0.12 + pulse * 0.1), true)
	_frame.draw_rect(r, Color(EMBER, 0.7 + pulse * 0.3), false, 3.0)


func _bar() -> ColorRect:
	var r := ColorRect.new()
	r.color = INK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _label(font: Font, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The bubble: beside a speaker in the scene (to his side, at the height of his head, its tail
## pointing at him), or above one at the bottom of the screen (the player); kept on screen.
var _side := 0           # 1: the bubble is right of the speaker, -1: left of him, 0: above him


func _place_box() -> void:
	var w := _box.size.x
	var h := _box.size.y
	var bottom := size.y * (1.0 - (BAR if _cinematic else 0.0)) - 10.0
	if _anchor.y > size.y * 0.8:
		_side = 0
		var x0 := clampf(_anchor.x - w * 0.5, 30.0, size.x - w - 30.0)
		_box.position = Vector2(x0, clampf(_anchor.y - h - 48.0, 10.0, bottom - h))
		_box.pivot_offset = Vector2(clampf(_anchor.x - x0, 30.0, w - 30.0), h)
	else:
		# always in the same place, like a comic's lettering: a column at the edge of the screen,
		# its top on one fixed line (the text grows downward, the bubble never hops about), on the
		# side away from him so it never covers him; the tail reaches across to his head
		_side = -1 if _anchor.x > w + 160.0 else 1
		var x := 44.0 if _side == -1 else size.x - w - 44.0
		var y := clampf(46.0, 34.0, bottom - h)
		if _side == 1 and y < _skip.position.y + _skip.size.y + 6.0:
			y = _skip.position.y + _skip.size.y + 10.0
		_box.position = Vector2(x, y)
		_box.pivot_offset = Vector2(w if _side == -1 else 0.0, h * 0.5)
	_tail.queue_redraw()


## The tail: a wedge from the bubble's edge toward the speaker.
func _draw_tail() -> void:
	if _mode != "bubble" or not _box.visible or _anchor == Vector2.INF:
		return
	var o := global_position - _tail.global_position
	var r := Rect2(_box.position + o + _box.pivot_offset * (Vector2.ONE - _box.scale), _box.size * _box.scale)
	var tip := _anchor - global_position + o
	# the wedge starts inside the bubble (its paper covers the bubble's ink edge there, so the two
	# read as one shape) and its ink lines start on that edge, away from the round corners
	var a: Vector2
	var b: Vector2
	var ia: Vector2
	var ib: Vector2
	if _side == 0:
		var bx := clampf(tip.x, r.position.x + 36.0, r.end.x - 36.0)
		a = Vector2(bx - 13.0, r.end.y - 1.5)
		b = Vector2(bx + 13.0, r.end.y - 1.5)
		ia = a + Vector2(0, -8)
		ib = b + Vector2(0, -8)
		tip.y = clampf(tip.y, a.y + 16.0, a.y + 60.0)
	else:
		var edge := r.position.x + 1.5 if _side == 1 else r.end.x - 1.5
		var by := clampf(tip.y, r.position.y + 30.0, r.end.y - 30.0)
		a = Vector2(edge, by - 10.0)
		b = Vector2(edge, by + 10.0)
		ia = a + Vector2(_side * 8.0, 0)
		ib = b + Vector2(_side * 8.0, 0)
		tip.x = edge - _side * clampf(absf(edge - tip.x) * 0.55, 18.0, 46.0)
		tip.y = lerpf(by, tip.y, 0.5)
	_tail.draw_colored_polygon(PackedVector2Array([ia, ib, tip]), PAPER)
	_tail.draw_line(a, tip, INK, 3.0, true)
	_tail.draw_line(b, tip, INK, 3.0, true)


## A line's emphasis: *word* (ember, wavy: he savours it), _words_ (typed slowly, letter by
## letter: weight), ^word^ (trembling capitals: a threat). Returns [plain text, bbcode for the
## label, per-letter typing speed]; the speed also breathes at punctuation (a pause after a
## full stop or a question, a shorter one after a comma), so he talks, not prints.
static var _emph_re: RegEx


func _emphasis(raw: String) -> Array:
	if _emph_re == null:
		_emph_re = RegEx.new()
		_emph_re.compile("\\*(.+?)\\*|_(.+?)_|\\^(.+?)\\^")
	var plain := ""
	var code := ""
	var speed := PackedFloat32Array()
	var stress: Array = []
	var last := 0
	for m: RegExMatch in _emph_re.search_all(raw):
		var before := raw.substr(last, m.get_start() - last)
		plain += before
		code += before.replace("[", "[lb]")
		for i: int in range(before.length()):
			speed.append(1.0)
		var word: String
		stress.append([plain.length(), "savour" if m.get_string(1) != "" else ("weight" if m.get_string(2) != "" else "threat")])
		if m.get_string(1) != "":
			word = m.get_string(1).to_upper()
			code += "[b][font_size=%d][color=%s][wave amp=26.0 freq=4.0]%s[/wave][/color][/font_size][/b]" % [_emph_size(1.22), "#ff7a3a" if _devil else "#b3260a", word.replace("[", "[lb]")]
			for i: int in range(word.length()):
				speed.append(0.7)
		elif m.get_string(2) != "":
			# slow and spaced: a letter, a breath, the next
			var spaced := ""
			for ch: String in m.get_string(2):
				spaced += ch + " "
			word = spaced.strip_edges()
			code += "[i]%s[/i]" % word.replace("[", "[lb]")
			for i: int in range(word.length()):
				speed.append(0.28)
		else:
			word = m.get_string(3).to_upper()
			code += "[b][font_size=%d][color=%s][shake rate=28.0 level=14]%s[/shake][/color][/font_size][/b]" % [_emph_size(1.38), "#ff3418" if _devil else "#8a0f04", word.replace("[", "[lb]")]
			for i: int in range(word.length()):
				speed.append(0.5)
		plain += word
		last = m.get_end()
	var rest := raw.substr(last)
	plain += rest
	code += rest.replace("[", "[lb]")
	for i: int in range(rest.length()):
		speed.append(1.0)
	# the pauses: the letter after a stop is slow to come
	for i: int in range(1, plain.length()):
		var c := plain[i - 1]
		if c in [".", "?", "!", ":"] and plain[i] == " ":
			speed[i] = minf(speed[i], 0.12)
		elif c == "," and plain[i] == " ":
			speed[i] = minf(speed[i], 0.3)
	return [plain, code, speed, stress]


## Emphasis a size up from the line's own.
func _emph_size(k: float) -> int:
	return roundi(float(_text.get_theme_font_size("normal_font_size")) * k)



## Each new letter typed may say a syllable (not every one: a voice, not a machine gun); the
## stressed words land with a reaction (the scene's owner listens to `stressed`).
func _voice_letters() -> void:
	var at := int(_shown)
	if at == _last_voiced or at >= _plain.length():
		return
	for i: int in range(_last_voiced + 1, at + 1):
		if _stress_next < _stress.size() and i >= int(_stress[_stress_next][0]):
			var kind: String = _stress[_stress_next][1]
			_stress_next += 1
			_jolt = maxf(_jolt, 1.0 if kind == "threat" else 0.5)
			var who: String = str(_lines[_index].get("who", "")) if _index >= 0 and _index < _lines.size() else ""
			stressed.emit(who, kind)
	_last_voiced = at
	var ch := _plain[at]
	if ch == " " or ch in ".,;:!?¡¿-…\"'«»":
		return
	var every := 3 if _voice == "devil" else (2 if _voice == "player" else 1)
	if at % every != 0:
		return
	var arr: Array = _voice_streams.get(_voice, [])
	if arr.is_empty():
		return
	var pl := _voice_pool[_voice_i % _voice_pool.size()]
	_voice_i += 1
	# the syllable follows the letter (the same letter sounds the same: it reads as speech)
	pl.stream = arr[ch.unicode_at(0) % arr.size()]
	var base := 1.0
	var vol := -8.0
	if _voice == "narr":
		vol = -16.0
		base = 1.0 + (ch.unicode_at(0) % 5) * 0.04
	elif _jolt > 0.4:
		vol = -3.0
		base = 0.88
	pl.pitch_scale = base * (1.0 + (ch.unicode_at(0) % 7 - 3) * 0.025)
	pl.volume_db = vol
	pl.play()


## The bubble, by hand: a round shape whose ink line boils a little (redrawn a few times a
## second with a new wobble), a fat drop shadow, and the tail grown out of it toward the speaker.
## A cry gets spikes. His bubble is black paper, ember-edged; yours is paper and ink.
func _draw_bubble() -> void:
	if not (_playing and _box.visible and _mode == "bubble"):
		return
	var o := global_position - _bubble_bg.global_position
	var r := Rect2(_box.position + o + _box.pivot_offset * (Vector2.ONE - _box.scale), _box.size * _box.scale)
	if r.size.x < 4.0 or r.size.y < 4.0:
		return
	var boil := floorf(_time * 7.0)
	var pts := PackedVector2Array()
	var c := r.get_center()
	var n := 44
	for i: int in range(n):
		var a := TAU * i / n
		# a superellipse: a round-cornered box, rounder than a rectangle, flatter than an oval
		var cx := cos(a)
		var sy := sin(a)
		var px := signf(cx) * pow(absf(cx), 0.55) * (r.size.x * 0.5 + 10.0)
		var py := signf(sy) * pow(absf(sy), 0.55) * (r.size.y * 0.5 + 8.0)
		var wob := sin(i * 12.9898 + boil * 3.1) * 1.6
		if _shout:
			wob += 9.0 if i % 2 == 0 else -2.0
		var dir := Vector2(px, py).normalized()
		pts.append(c + Vector2(px, py) + dir * wob)
	# the tail: a tapered, curved wedge from the side nearest the speaker (a comic's tail bends
	# like a brush stroke, wide at the root, sharp at the tip)
	var tail := PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	if _anchor != Vector2.INF:
		var tip := _anchor - global_position + o
		var to := tip - c
		var dir := to.normalized()
		var base := c + Vector2(dir.x * r.size.x * 0.36, dir.y * r.size.y * 0.36)
		var perp := Vector2(-dir.y, dir.x)
		var reach := clampf(to.length() - base.distance_to(c) - 30.0, 44.0, 150.0 if _side != 0 else 64.0)
		var end := base + dir * reach
		var bend := perp * reach * (0.28 if _side >= 0 else -0.28)
		var ctrl := base.lerp(end, 0.5) + bend
		var root := 19.0
		for i: int in range(13):
			var t := i / 12.0
			var q := base.lerp(ctrl, t).lerp(ctrl.lerp(end, t), t)
			var wdt := root * pow(1.0 - t, 1.3)
			left.append(q + perp * wdt)
			right.append(q - perp * wdt)
		tail = left.duplicate()
		for i: int in range(right.size() - 2, -1, -1):
			tail.append(right[i])
	var fill := DEVIL_PAPER if _devil else PAPER
	var edge := DEVIL_EDGE if _devil else INK
	var shadow := PackedVector2Array()
	for p: Vector2 in pts:
		shadow.append(p + Vector2(6, 7))
	_bubble_bg.draw_colored_polygon(shadow, Color(0, 0, 0, 0.55))
	if tail.size() > 2:
		_fill_strip(left, right, Color(0, 0, 0, 0.55), Vector2(6, 7))
	_bubble_bg.draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	_bubble_bg.draw_polyline(closed, edge, 3.5, true)
	if tail.size() > 2:
		# the tail over the bubble's ink (one shape), its own ink only where it is outside
		_fill_strip(left, right, fill, Vector2.ZERO)
		for side: PackedVector2Array in [left, right]:
			var run := PackedVector2Array()
			var prev := Vector2.INF
			for p: Vector2 in side:
				if not Geometry2D.is_point_in_polygon(p, pts):
					if run.is_empty() and prev != Vector2.INF:
						# start the ink right on the bubble's edge (from the first point outside
						# it left a gap: the tail looked detached)
						var a_in := prev
						var b_out := p
						for k: int in range(10):
							var m := (a_in + b_out) * 0.5
							if Geometry2D.is_point_in_polygon(m, pts):
								a_in = m
							else:
								b_out = m
						run.append(a_in)
					run.append(p)
				prev = p
			if run.size() >= 2:
				_bubble_bg.draw_polyline(run, edge, 3.5, true)


## The tail filled piece by piece (one quad per step along its curve): as one polygon, a
## strongly bent tail crossed itself, Godot drew no fill, and the bubble's ink showed through
## its root (the tail looked cut off from the bubble).
func _fill_strip(left: PackedVector2Array, right: PackedVector2Array, col: Color, off: Vector2) -> void:
	for i: int in range(left.size() - 1):
		_bubble_bg.draw_colored_polygon(PackedVector2Array([left[i] + off, left[i + 1] + off, right[i] + off]), col)
		if left[i + 1].distance_to(right[i + 1]) > 0.01:   # (the tip: one point, no second triangle)
			_bubble_bg.draw_colored_polygon(PackedVector2Array([left[i + 1] + off, right[i + 1] + off, right[i] + off]), col)


var _swatch: Control
var _swatch_col := Color(0, 0, 0, 0)


## A round blot of paint in the colour he wants, its ink edge wobbling and the whole of it
## trembling a little (he is savouring it).
func _draw_swatch() -> void:
	if _swatch_col.a <= 0.0:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var c := _swatch.size * 0.5 + Vector2(sin(t * 31.0), cos(t * 27.0)) * 1.6
	var pts := PackedVector2Array()
	var boil := floorf(t * 8.0)
	for i: int in range(24):
		var a := TAU * i / 24.0
		var r := 19.0 + sin(i * 3.7 + boil * 2.3) * 1.2
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	_swatch.draw_colored_polygon(pts, _swatch_col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	_swatch.draw_polyline(closed, DEVIL_EDGE, 3.0, true)
	# a hint of shine, so it reads as wet paint
	_swatch.draw_circle(c + Vector2(-5, -5), 3.0, Color(1, 1, 1, 0.35))


func _process_swatch() -> void:
	if _bark_tail != null and _bark_box.modulate.a > 0.0:
		_place_bark()              # (he moves: the bubble and its tail go with his head)
		_bark_tail.queue_redraw()
	elif _bark_tail != null:
		_bark_tail.queue_redraw()
	if _swatch != null and _swatch.visible and _bark_box.modulate.a > 0.0:
		_swatch.queue_redraw()
