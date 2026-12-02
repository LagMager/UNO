class_name DialogueOverlay
extends Control

## A cutscene over whatever is on screen: black letterbox bars slide in, and the lines
## are typed one by one in a box at the bottom (name plate + text). Click, Space or
## Enter finishes the line being typed, then goes to the next; "Saltar" ends it all.
## While it plays it swallows the mouse, so the table behind can't be touched.
##
##   await overlay.play(lines)   # lines: [{"who": "LUCIFER", "text": "..."}, ...]
##   overlay.bark("Cosquillas.")  # a short subtitle that fades, without blocking
##
## Lines are data (see scripts/content/devil_prologue.gd).

signal finished

const NAME_FONT := preload("res://assets/fonts/Rye-Regular.ttf")
const TEXT_FONT := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
const NARRATION_FONT := preload("res://assets/fonts/IMFellEnglish-Italic.ttf")
const CREAM := Color("#e8dcc0")
const EMBER := Color(0.95, 0.32, 0.12)
const INK := Color(0.02, 0.016, 0.015)
const BAR := 0.13            # letterbox height, fraction of the screen
const CHARS_PER_SECOND := 45.0

var _top: ColorRect
var _bottom: ColorRect
var _box: PanelContainer
var _name: Label
var _text: Label
var _hint: Label
var _skip: Button
var _bark: Label
var _bark_tween: Tween
var _bars_tween: Tween

var _lines: Array = []
var _index := -1
var _typing := false
var _shown := 0.0
var _playing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = _bar()
	_bottom = _bar()

	_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.025, 0.02, 0.92)
	sb.border_color = Color(0.45, 0.12, 0.06)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	_box.add_theme_stylebox_override("panel", sb)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_box.add_child(col)
	_name = _label(NAME_FONT, 24, EMBER)
	col.add_child(_name)
	_text = _label(TEXT_FONT, 24, CREAM)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.y = 70
	col.add_child(_text)
	_hint = _label(TEXT_FONT, 15, Color(CREAM, 0.5))
	_hint.text = "clic / espacio  »"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_hint)

	_skip = Button.new()
	_skip.text = "Saltar  »»"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.pressed.connect(skip)
	add_child(_skip)

	_bark = _label(TEXT_FONT, 26, CREAM)
	_bark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bark.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bark.modulate.a = 0.0
	add_child(_bark)

	_set_open(false, true)
	resized.connect(_layout)
	_layout()


func is_playing() -> bool:
	return _playing


## Plays the lines; returns (as a coroutine) when the last one is dismissed or skipped.
func play(lines: Array) -> void:
	if lines.is_empty():
		return
	_lines = lines.duplicate()
	_index = -1
	_playing = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_set_open(true)
	_next()
	await finished


## Ends the cutscene now (Saltar, or the screen being left).
func skip() -> void:
	if not _playing:
		return
	_playing = false
	_typing = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_open(false)
	finished.emit()


## A line said in passing during play: shown at the top, then it fades.
func bark(text: String, who: String = "") -> void:
	if text.is_empty():
		return
	_bark.text = ("%s: «%s»" % [who, text]) if not who.is_empty() else "«%s»" % text
	if _bark_tween != null:
		_bark_tween.kill()
	_bark_tween = create_tween()
	_bark_tween.tween_property(_bark, "modulate:a", 1.0, 0.25)
	_bark_tween.tween_interval(2.6)
	_bark_tween.tween_property(_bark, "modulate:a", 0.0, 0.8)


func _next() -> void:
	_index += 1
	if _index >= _lines.size():
		skip()
		return
	var line: Dictionary = _lines[_index]
	var who: String = str(line.get("who", ""))
	_name.text = who
	_name.visible = not who.is_empty()
	_text.add_theme_font_override("font", TEXT_FONT if not who.is_empty() else NARRATION_FONT)
	_text.add_theme_color_override("font_color", CREAM if not who.is_empty() else Color(CREAM, 0.78))
	_text.text = str(line.get("text", ""))
	_text.visible_characters = 0
	_shown = 0.0
	_typing = true
	_hint.modulate.a = 0.0
	_layout.call_deferred()


func _advance() -> void:
	if not _playing:
		return
	if _typing:
		_typing = false
		_text.visible_characters = -1
		_hint.modulate.a = 1.0
	else:
		_next()


func _process(delta: float) -> void:
	if not _typing:
		return
	_shown += delta * CHARS_PER_SECOND
	var total := _text.get_total_character_count()
	_text.visible_characters = int(_shown)
	if int(_shown) >= total:
		_typing = false
		_text.visible_characters = -1
		_hint.modulate.a = 1.0


func _gui_input(event: InputEvent) -> void:
	if _playing and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not _playing or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		_advance()
		get_viewport().set_input_as_handled()


func _set_open(open: bool, instant := false) -> void:
	_box.visible = open
	_skip.visible = open
	var h := size.y * BAR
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
	var open := _playing
	var h := size.y * BAR if open else 0.0
	_top.position = Vector2.ZERO
	_top.size = Vector2(size.x, h)
	_bottom.size = Vector2(size.x, h)
	_bottom.position = Vector2(0, size.y - h)
	var w := minf(size.x - 80.0, 900.0)
	_box.size = Vector2(w, 0)
	_box.reset_size()
	_box.size.x = w
	_box.position = Vector2((size.x - w) * 0.5, size.y * (1.0 - BAR) - _box.size.y - 16.0)
	_skip.reset_size()
	_skip.position = Vector2(size.x - _skip.size.x - 24.0, 16.0)
	_bark.size = Vector2(size.x - 160.0, 40)
	_bark.position = Vector2(80, size.y * BAR + 18.0)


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
