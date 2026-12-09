class_name ComicIntro
extends Control

## The comic before the run: four panels on a dark page, after the premise of the world doc
## (v0.4): the cantina at the edge of the abyss, the Forastero pushes its doors and walks in,
## the Devil waiting at the only table, his grin over a card. Then the Devil's prologue at the
## table tells the rest (scripts/content/devil_prologue.gd).
## Like a motion comic: each panel comes in on its own with a slow push on its picture, and its
## caption is set in a box. Click / Enter: next panel (or the whole caption at once);
## hold Space (or the arrow) to skip it all. Each panel waits for the reader; after a while on
## one, a small tag tells how to go on.
## The pictures: res://assets/comic/intro/panel_N.jpg (Gemini, loose gouache, torn-paper border cropped; prompts in
## Idea videojuego/modelos_tripo/zonas/menu_umbral/prompts.md).

signal finished

const DIR := "res://assets/comic/intro/"
## Another page of the same kind (the defeat's): set before it enters the tree.
var dir := DIR
const FELL := preload("res://assets/fonts/IMFellEnglish-Italic.ttf")
const TYPE := preload("res://assets/fonts/SpecialElite-Regular.ttf")   # (no longer used for captions)
## The captions in old book print (IM Fell English), a little open, in brown ink, like the menu's
## lettering: the typewriter face read heavy, flat and cartoonish on the paintings
const PRINT := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")   # (9/12: upright, cut low-poly letters: caption_ink.gdshader)
const CAPTION_INK := Color(0.93, 0.87, 0.74)
static var _print_var: FontVariation


static func _print_font() -> FontVariation:
	if _print_var == null:
		_print_var = FontVariation.new()
		_print_var.base_font = PRINT
		_print_var.spacing_glyph = 1
		_print_var.spacing_space = 2
		_print_var.variation_embolden = 0.7      # (thick enough to carry its bevel: caption_ink)
	return _print_var
const CAPTION_SIZE := 31
const PAPER := Color(0.055, 0.045, 0.04)
const BONE := Color(0.92, 0.85, 0.7)
const INK := Color(0.07, 0.05, 0.04)
## [rect on the page (fractions of the page), caption, where the push goes (picture uv)]
const PANELS := [
	[Rect2(0.04, 0.04, 0.45, 0.43), "Llegó al pueblo al caer la tarde, sin un peso encima.", Vector2(0.35, 0.5)],
	[Rect2(0.51, 0.04, 0.45, 0.43), "La cantina era lo único abierto.", Vector2(0.5, 0.45)],
	[Rect2(0.04, 0.5, 0.45, 0.43), "Adentro, una sola mesa ocupada.", Vector2(0.72, 0.42)],
	[Rect2(0.51, 0.5, 0.45, 0.43), "Barajaba sin mirar las cartas.", Vector2(0.68, 0.3)],
]
## (no auto-advance: each panel waits for the reader; after NUDGE_AFTER seconds on one, a small
## tag tells how to go on)
const NUDGE_AFTER := 4.0

var _page: ColorRect
var panels: Array = PANELS
var _panels: Array[Control] = []
var _pics: Array[TextureRect] = []
var _captions: Array[Label] = []
var _index := -1
var _typing := 0.0
var _playing := false
var _time := 0.0
var _skip: HoldSkip
var _wipe: ColorRect
var _nudge: PanelContainer
var _nudge_arrow: Label
var _idle := 0.0      # seconds on the current panel with no input


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_page = ColorRect.new()
	_page.color = PAPER
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	for i: int in range(panels.size()):
		var frame := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.0, 0.0, 0.0)
		sb.border_color = BONE.darkened(0.15)
		sb.set_border_width_all(3)
		frame.add_theme_stylebox_override("panel", sb)
		frame.clip_contents = true
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(frame)
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# a light printed finish (comic_panel.gdshader): grid, dither, plates out of register
		var pm := ShaderMaterial.new()
		pm.shader = preload("res://resources/shaders/comic_panel.gdshader")
		pic.material = pm
		for ext: String in ["jpg", "png"]:          # the drawn one (jpg) wins over a placeholder
			var path := dir + "panel_%d.%s" % [i + 1, ext]
			if ResourceLoader.exists(path):
				pic.texture = load(path)
				break
		frame.add_child(pic)
		# the caption, painted onto the picture like the rest of it (no paper box: a soft dark
		# wash, as if brushed, and thin bone-white old-book italics with a soft shadow)
		var box := PanelContainer.new()
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color(0.05, 0.03, 0.02, 0.5)
		bs.set_corner_radius_all(18)
		bs.content_margin_left = 16
		bs.content_margin_right = 16
		bs.content_margin_top = 6
		bs.content_margin_bottom = 8
		bs.shadow_color = Color(0.05, 0.03, 0.02, 0.45)
		bs.shadow_size = 22
		box.add_theme_stylebox_override("panel", bs)
		box.position = Vector2(18, 14)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(box)
		var cap := Label.new()
		cap.add_theme_font_override("font", _print_font())
		cap.add_theme_font_size_override("font_size", CAPTION_SIZE)
		cap.add_theme_color_override("font_color", CAPTION_INK)
		cap.add_theme_color_override("font_shadow_color", Color(0.1, 0.05, 0.03, 1.0))   # (the letters' rusted side)
		cap.add_theme_constant_override("shadow_offset_x", 3)
		cap.add_theme_constant_override("shadow_offset_y", 4)
		cap.add_theme_constant_override("shadow_outline_size", 1)
		var ink := ShaderMaterial.new()          # cut low-poly letters, flat tones (caption_ink.gdshader)
		ink.shader = preload("res://resources/shaders/caption_ink.gdshader")
		cap.material = ink
		cap.text = panels[i][1]
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap.visible_ratio = 0.0
		box.add_child(cap)
		_panels.append(frame)
		_pics.append(pic)
		_captions.append(cap)
	# skip: an arrow in the corner, held until its ring fills (or hold Esc)
	_skip = HoldSkip.new()
	add_child(_skip)
	_skip.skipped.connect(_end)
	# the nudge: a little tag of old paper with an arrow, shown only after a while on one panel
	_nudge = PanelContainer.new()
	var ns := StyleBoxFlat.new()
	ns.bg_color = BONE
	ns.border_color = Color(0.35, 0.24, 0.15, 0.8)
	ns.set_border_width_all(1)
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_nudge.add_child(row)
	var nl := Label.new()
	nl.text = "Clic para seguir"
	nl.add_theme_font_override("font", FELL)
	nl.add_theme_font_size_override("font_size", 20)
	nl.add_theme_color_override("font_color", CAPTION_INK)
	row.add_child(nl)
	_nudge_arrow = Label.new()
	_nudge_arrow.text = "▶"
	_nudge_arrow.add_theme_font_size_override("font_size", 16)
	_nudge_arrow.add_theme_color_override("font_color", Color(0.55, 0.12, 0.05))
	row.add_child(_nudge_arrow)
	add_child(_nudge)
	# the way in: ink over the page that bleeds away from the middle (ink_wipe.gdshader)
	_wipe = ColorRect.new()
	_wipe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wm := ShaderMaterial.new()
	wm.shader = preload("res://resources/shaders/ink_wipe.gdshader")
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.seamless = true
	wm.set_shader_parameter("noise", nt)
	_wipe.material = wm
	add_child(_wipe)
	resized.connect(_layout)


## The panel where the Devil comes in (-1: none): his theme takes over from the page's.
var devil_panel := -1
const THUNDER := preload("res://assets/sfx/thunder.wav")


func play() -> void:
	if devil_panel >= 0:
		MusicDirector.play(MusicDirector.COMIC, 3.0)   # the drifter's tune, until the Devil shows up
	_layout()
	for i: int in range(_panels.size()):
		_panels[i].modulate.a = 0.0
		_captions[i].visible_ratio = 0.0
	modulate.a = 1.0
	visible = true
	_playing = true
	_index = -1
	_skip.reset()
	_time = 0.0
	# from the menu's black: the ink bleeds away from the middle of the page
	_wipe.visible = true
	var wmat := _wipe.material as ShaderMaterial
	wmat.set_shader_parameter("progress", 0.0)
	var t := create_tween()
	t.tween_method(func(v: float) -> void: wmat.set_shader_parameter("progress", v), 0.0, 1.0, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_wipe.visible = false
	_next()
	await finished


func _layout() -> void:
	var s := size
	if _skip != null:
		_skip.position = s - _skip.size - Vector2(18, 14)
	if _nudge != null:
		_nudge.reset_size()
		_nudge.position = Vector2((s.x - _nudge.size.x) * 0.5, s.y - _nudge.size.y - 18.0)
	for i: int in range(_panels.size()):
		var r: Rect2 = panels[i][0]
		_panels[i].position = r.position * s
		_panels[i].size = r.size * s
		_pics[i].size = _panels[i].size
		# the caption wraps inside the panel (at most 85 % of its width)
		var text_w := _print_font().get_string_size(_captions[i].text, HORIZONTAL_ALIGNMENT_LEFT, -1, CAPTION_SIZE).x + 8.0
		_captions[i].custom_minimum_size.x = minf(text_w, _panels[i].size.x * 0.85)
		(_captions[i].get_parent() as Control).reset_size()     # (a second line: the box grows to it)


func _next() -> void:
	if _index >= 0 and _typing < 1.0:
		_typing = 1.0                       # first press: the whole caption
		_captions[_index].visible_ratio = 1.0
		return
	_index += 1
	if _index >= _panels.size():
		_end()
		return
	_idle = 0.0
	_typing = 0.0
	var p := _panels[_index]
	if _index == devil_panel:
		# (no thunder here: the only one is when he appears in the chair, in 3D)
		MusicDirector.play(MusicDirector.DEVIL, 4.0)
	p.modulate.a = 0.0
	var start := p.position
	p.position = start + Vector2(0, 14)
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(p, "modulate:a", 1.0, 0.45)
	t.tween_property(p, "position", start, 0.45)


func _end() -> void:
	if not _playing:
		return
	_playing = false
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.5)
	await t.finished
	visible = false
	finished.emit()


func _process(delta: float) -> void:
	if not _playing:
		return
	_time += delta
	# a slow push on every panel shown so far, towards its point of interest
	for i: int in range(mini(_index + 1, _pics.size())):
		var pic := _pics[i]
		var f := _panels[i].size
		var zoom := 1.0 + 0.06 * minf(_time, 12.0) / 12.0 + 0.02 * float(i == _index)
		var focus: Vector2 = panels[i][2]
		pic.size = f * zoom
		pic.position = (f - pic.size) * focus
	if _index < 0 or _index >= _captions.size():
		return
	if _typing < 1.0:
		_typing = minf(1.0, _typing + delta * 40.0 / maxf(1.0, _captions[_index].text.length()))
		_captions[_index].visible_ratio = _typing
	# a while on this panel: the tag fades in and its arrow bobs; any input hides it (_next)
	_idle += delta
	var show := 1.0 if _idle > NUDGE_AFTER and _typing >= 1.0 else 0.0
	_nudge.modulate.a = move_toward(_nudge.modulate.a, show, delta * (1.5 if show > 0.0 else 6.0))
	_nudge.position.y = size.y - _nudge.size.y - 18.0 - absf(sin(_time * 3.0)) * 4.0      # a little hop


func _gui_input(event: InputEvent) -> void:
	if not _playing:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_next()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not _playing or not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			pass       # held, the skip arrow fills (HoldSkip); a tap does nothing
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_next()
		get_viewport().set_input_as_handled()
