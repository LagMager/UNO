class_name MenuLedger
extends Control
## The menu's two panels, Load Game and Settings: a page of an old cantina ledger laid over the
## dimmed scene (the scene stays the mood behind it; the page is plain and legible, like the
## pause and save screens of the westerns it borrows from). It only shows things and says what
## was chosen: the menu does the rest.

signal load_chosen(slot: int)       # load this run (or, overwriting, throw it away: confirmed)
signal back
signal volume_changed(v: float)
signal music_changed(v: float)
signal fullscreen_set(on: bool)
signal ticked                       # a row or a button hovered: for a little sound

const SERIF := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
const SERIF_I := preload("res://assets/fonts/IMFellEnglish-Italic.ttf")
const PAPER_SHADER := preload("res://resources/shaders/ledger_paper.gdshader")
const PIXEL_SHADER := preload("res://resources/shaders/ledger_pixel.gdshader")
const ROUND := "res://assets/models/menu/umbral/um_cartridge.glb"
const PHONO := "res://assets/models/menu/umbral/um_phonograph.glb"

const PAPER := Color(0.88, 0.82, 0.68)
const INK := Color(0.16, 0.1, 0.06)
const FADED := Color(0.36, 0.27, 0.19)
const RED := Color(0.55, 0.12, 0.05)
const CARD_W := 700.0

var is_open := false
var confirming := false

var _dim: ColorRect
var _card: PanelContainer
var _paper_mat: ShaderMaterial
var _body: VBoxContainer
var _title: Label
var _lead: Label
var _rows: VBoxContainer
var _footer: HBoxContainer
var _confirm: VBoxContainer
var _confirm_text: Label
var _pending := -1
var _overwrite := false
var _caps: FontVariation
var _sliders := {}          # "volume"/"music" -> [HSlider, Label]
var _screen_btns: Array[Button] = []
var _header: CenterContainer      # a little 3D thing over the title (the phonograph, in Settings)
var _spinners: Array[Node3D] = []  # the tokens' models, turning slowly


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_caps = FontVariation.new()
	_caps.base_font = SERIF
	_caps.spacing_glyph = 4
	# the scene behind, darkened most at the edges (a vignette, not a grey sheet)
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP     # (clicks outside the page do nothing)
	var dm := ShaderMaterial.new()
	var ds := Shader.new()
	ds.code = "shader_type canvas_item;\nvoid fragment(){ vec2 d = UV - 0.5; COLOR = vec4(0.0, 0.0, 0.0, 0.38 + dot(d, d) * 1.3); }"
	dm.shader = ds
	_dim.material = dm
	add_child(_dim)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(CARD_W, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.border_color = Color(0.25, 0.15, 0.08)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_card.add_theme_stylebox_override("panel", sb)
	_paper_mat = ShaderMaterial.new()
	_paper_mat.shader = PAPER_SHADER
	_card.material = _paper_mat
	add_child(_card)
	# a second rule inside the border: the ledger's printed frame
	var frame := PanelContainer.new()
	var fs := StyleBoxFlat.new()
	fs.draw_center = false
	fs.border_color = Color(0.3, 0.19, 0.1, 0.7)
	fs.set_border_width_all(1)
	fs.content_margin_left = 40
	fs.content_margin_right = 40
	fs.content_margin_top = 26
	fs.content_margin_bottom = 24
	frame.add_theme_stylebox_override("panel", fs)
	frame.use_parent_material = false
	_card.add_child(frame)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 6)
	frame.add_child(_body)
	_header = CenterContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_header)
	_title = _label(_caps, 40, INK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(_title)
	_lead = _label(SERIF_I, 22, FADED.darkened(0.2))
	_lead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_lead)
	_body.add_child(_rule(true))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 0)
	_body.add_child(_rows)
	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 14)
	_confirm.visible = false
	_body.add_child(_confirm)
	_confirm_text = _label(SERIF, 24, INK)
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm.add_child(_confirm_text)
	var yes_no := HBoxContainer.new()
	yes_no.alignment = BoxContainer.ALIGNMENT_CENTER
	yes_no.add_theme_constant_override("separation", 26)
	_confirm.add_child(yes_no)
	yes_no.add_child(_stamp("Borrar", true, func() -> void:
		var i := _pending
		_pending = -1
		load_chosen.emit(i)))
	yes_no.add_child(_stamp("Cancelar", false, cancel_confirm))
	_body.add_child(_rule(false))
	_footer = HBoxContainer.new()
	_body.add_child(_footer)
	_footer.alignment = BoxContainer.ALIGNMENT_CENTER
	_footer.add_child(_link("Volver (Esc)", func() -> void: back.emit()))
	# the page on the scene's coarse pixel grid, lightly (drawn last, over the page)
	var grid := ColorRect.new()
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gm := ShaderMaterial.new()
	gm.shader = PIXEL_SHADER
	grid.material = gm
	add_child(grid)



# ------------------------------------------------------------------ opening
## Load Game. `rows`: one per slot, {num, title, detail, empty}. `overwrite`: every slot is
## taken and the new run needs one: a row is the run to throw away (asked first).
func show_saves(rows: Array, overwrite: bool) -> void:
	_overwrite = overwrite
	_clear_rows()
	_title.text = "CARGAR PARTIDA" if not overwrite else "NO HAY ESPACIO"
	_lead.text = "Elige una partida guardada." if not overwrite \
		else "Las tres casillas están ocupadas. Elige cuál reemplazar."
	for i: int in range(rows.size()):
		if i > 0:
			_rows.add_child(_rule(false, 0.35))
		_rows.add_child(_save_row(i, rows[i]))
	_open()


func show_settings(volume: float, music: float, fullscreen: bool) -> void:
	_overwrite = false
	_clear_rows()
	_title.text = "AJUSTES"
	_lead.text = ""
	_header.add_child(_token(PHONO, Vector2(120, 110), false, 0.35))
	_rows.add_child(_slider_row("volume", "Volumen", volume))
	_rows.add_child(_rule(false, 0.35))
	_rows.add_child(_slider_row("music", "Música", music))
	_rows.add_child(_rule(false, 0.35))
	_rows.add_child(_screen_row(fullscreen))
	_open()


func close() -> void:
	if not is_open:
		return
	is_open = false
	confirming = false
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 0.0, 0.16)
	tw.tween_property(_card, "position:y", _card.position.y + 14.0, 0.16).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		if not is_open:
			visible = false)


## The question "throw this one away?" answered no: back to the three rows.
func cancel_confirm() -> void:
	confirming = false
	_pending = -1
	_confirm.visible = false
	_rows.visible = true
	_lead.visible = _lead.text != ""
	_footer.visible = true
	_fit()


func _open() -> void:
	is_open = true
	confirming = false
	_pending = -1
	_confirm.visible = false
	_rows.visible = true
	_lead.visible = _lead.text != ""
	_footer.visible = true
	visible = true
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.reset_size()
	await get_tree().process_frame
	_card.reset_size()
	var at := Vector2((size.x - _card.size.x) * 0.5, (size.y - _card.size.y) * 0.5 - 10.0)
	_card.pivot_offset = _card.size * 0.5
	_paper_mat.set_shader_parameter("card_size", _card.size)
	# laid down on the table: from a hair lower and turned, settling flat (quick, a little past)
	modulate.a = 0.0
	_card.position = at + Vector2(0, 26)
	_card.rotation_degrees = -2.2
	_card.scale = Vector2.ONE * 0.97
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.2)
	tw.tween_property(_card, "position", at, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "rotation_degrees", 0.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# the rows written in one after the other
	var k := 0
	for r: Node in _rows.get_children():
		var c := r as Control
		c.modulate.a = 0.0
		tw.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(0.12 + k * 0.05)
		k += 1


func _clear_rows() -> void:
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_sliders.clear()
	_screen_btns.clear()
	for c: Node in _header.get_children():
		_header.remove_child(c)
		c.queue_free()
	_spinners.clear()


# ------------------------------------------------------------------ the rows
func _save_row(i: int, info: Dictionary) -> Control:
	var empty: bool = info.get("empty", true)
	var b := _row_button()
	var can := _overwrite or not empty
	b.disabled = not can
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 18)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 10
	line.offset_right = -10
	b.add_child(line)
	var num := _label(SERIF, 46, RED if not empty else FADED)
	num.text = str(info.get("num", ""))
	num.custom_minimum_size = Vector2(62, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(_token(ROUND, Vector2(46, 72), empty, float(i) * 1.7))
	line.add_child(num)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -2)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var title := _label(SERIF, 28, INK if not empty else FADED)
	title.text = str(info.get("title", ""))
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(title)
	var detail := _label(SERIF_I, 19, FADED.darkened(0.25))
	detail.text = str(info.get("detail", ""))
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(detail)
	# the right column: when it was saved; pointed at, what clicking does (in the same place)
	var side := Control.new()
	side.custom_minimum_size = Vector2(112, 0)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(side)
	var when := _label(SERIF_I, 19, FADED.darkened(0.25))
	when.text = str(info.get("when", ""))
	when.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	when.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	side.add_child(when)
	var act := _label(_caps, 18, RED if _overwrite else INK)
	act.text = "" if not can else ("BORRAR" if _overwrite else "CARGAR")
	act.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	act.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	act.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	act.modulate.a = 0.0
	side.add_child(act)
	if empty and not _overwrite:
		b.modulate.a = 0.62
	b.mouse_entered.connect(func() -> void:
		if b.disabled:
			return
		ticked.emit()
		var tw := create_tween().set_parallel()
		tw.tween_property(when, "modulate:a", 0.0, 0.1)
		tw.tween_property(act, "modulate:a", 1.0, 0.12))
	b.mouse_exited.connect(func() -> void:
		var tw := create_tween().set_parallel()
		tw.tween_property(when, "modulate:a", 1.0, 0.16)
		tw.tween_property(act, "modulate:a", 0.0, 0.16))
	b.pressed.connect(func() -> void:
		if _overwrite:
			_ask(i, info)
		else:
			load_chosen.emit(i))
	return b


func _ask(i: int, info: Dictionary) -> void:
	_pending = i
	confirming = true
	_confirm_text.text = "¿Borrar la partida %s (%s)?\nNo se puede deshacer." % [info.get("num", ""), info.get("title", "")]
	_rows.visible = false
	_lead.visible = false
	_footer.visible = false
	_confirm.visible = true
	_confirm.modulate.a = 0.0
	create_tween().tween_property(_confirm, "modulate:a", 1.0, 0.18)
	_fit()


## The page shrunk or grown to what it now holds, kept in the middle.
func _fit() -> void:
	_card.reset_size()
	await get_tree().process_frame
	_card.reset_size()
	_card.pivot_offset = _card.size * 0.5
	_paper_mat.set_shader_parameter("card_size", _card.size)
	var at := Vector2((size.x - _card.size.x) * 0.5, (size.y - _card.size.y) * 0.5 - 10.0)
	create_tween().tween_property(_card, "position", at, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _slider_row(key: String, name: String, value: float) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 66)
	row.add_theme_constant_override("separation", 20)
	var l := _label(SERIF, 28, INK)
	l.text = name
	l.custom_minimum_size = Vector2(130, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(0, 30)
	s.focus_mode = Control.FOCUS_NONE
	_style_slider(s)
	row.add_child(s)
	var v := _label(SERIF, 26, INK)
	v.custom_minimum_size = Vector2(70, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.text = "%d %%" % roundi(value * 100.0)
	row.add_child(v)
	_sliders[key] = [s, v]
	s.value_changed.connect(func(x: float) -> void:
		v.text = "%d %%" % roundi(x * 100.0)
		if key == "volume":
			volume_changed.emit(x)
		else:
			music_changed.emit(x))
	return row


func _screen_row(fullscreen: bool) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 66)
	row.add_theme_constant_override("separation", 20)
	var l := _label(SERIF, 28, INK)
	l.text = "Pantalla"
	l.custom_minimum_size = Vector2(130, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 0)
	pair.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pair)
	for k: int in range(2):
		var on := k == 1
		var b := Button.new()
		b.text = "Completa" if on else "Ventana"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 42)
		b.add_theme_font_override("font", SERIF)
		b.add_theme_font_size_override("font_size", 22)
		for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var lit := st in ["pressed", "hover_pressed"]
			var x := StyleBoxFlat.new()
			x.bg_color = INK if lit else Color(INK, 0.1 if st == "hover" else 0.0)
			x.border_color = INK
			x.set_border_width_all(2)
			x.corner_radius_top_left = 4 if k == 0 else 0
			x.corner_radius_bottom_left = 4 if k == 0 else 0
			x.corner_radius_top_right = 4 if k == 1 else 0
			x.corner_radius_bottom_right = 4 if k == 1 else 0
			b.add_theme_stylebox_override(st, x)
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_color_override("font_pressed_color", PAPER)
		b.add_theme_color_override("font_hover_pressed_color", PAPER)
		_clean(b)
		b.button_pressed = on == fullscreen
		b.pressed.connect(func() -> void:
			for o: Button in _screen_btns:
				o.set_pressed_no_signal(o == b)
			fullscreen_set.emit(on))
		b.mouse_entered.connect(func() -> void: ticked.emit())
		_screen_btns.append(b)
		pair.add_child(b)
	return row


# ------------------------------------------------------------------ the pieces
func _label(font: Font, px: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	_clean(l)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Ink on paper: no outline and no drop shadow (the game's theme gives labels both).
func _clean(c: Control) -> void:
	c.add_theme_constant_override("outline_size", 0)
	c.add_theme_constant_override("shadow_outline_size", 0)
	c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	c.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))


## A printed rule across the page; `fancy`: with a diamond in the middle, under the title.
func _rule(fancy: bool, alpha := 0.75) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 16 if fancy else 9)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var y := c.size.y * 0.5
		var col := Color(0.3, 0.19, 0.1, alpha)
		if not fancy:
			c.draw_line(Vector2(0, y), Vector2(c.size.x, y), col, 1.0)
			return
		var m := c.size.x * 0.5
		c.draw_line(Vector2(0, y - 2), Vector2(m - 16, y - 2), col, 1.0)
		c.draw_line(Vector2(0, y + 2), Vector2(m - 16, y + 2), col, 1.0)
		c.draw_line(Vector2(m + 16, y - 2), Vector2(c.size.x, y - 2), col, 1.0)
		c.draw_line(Vector2(m + 16, y + 2), Vector2(c.size.x, y + 2), col, 1.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(m, y - 7), Vector2(m + 9, y), Vector2(m, y + 7), Vector2(m - 9, y)]), RED))
	return c


func _row_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 84)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var plain := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.45, 0.2, 0.08, 0.1)
	hover.border_color = RED
	hover.border_width_left = 4
	var down := hover.duplicate() as StyleBoxFlat
	down.bg_color = Color(0.45, 0.2, 0.08, 0.2)
	b.add_theme_stylebox_override("normal", plain)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("disabled", plain)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


## A plain underlined-on-hover link (the footer's "Volver").
func _link(text: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", SERIF)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", RED)
	b.add_theme_color_override("font_pressed_color", RED)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_clean(b)
	b.pressed.connect(act)
	b.mouse_entered.connect(func() -> void: ticked.emit())
	return b


## A stamped button: `hard` inked red (the one that can't be undone), else outlined.
func _stamp(text: String, hard: bool, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(170, 48)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", SERIF)
	b.add_theme_font_size_override("font_size", 24)
	var base := RED if hard else INK
	for st: String in ["normal", "hover", "pressed"]:
		var x := StyleBoxFlat.new()
		x.set_corner_radius_all(4)
		x.border_color = base
		x.set_border_width_all(2)
		x.bg_color = base if hard else Color(base, 0.0)
		if st == "hover":
			x.bg_color = base.lightened(0.12) if hard else Color(base, 0.12)
		elif st == "pressed":
			x.bg_color = base.darkened(0.2) if hard else Color(base, 0.22)
		b.add_theme_stylebox_override(st, x)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fc := PAPER if hard else INK
	for k: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, fc)
	_clean(b)
	b.pressed.connect(act)
	b.mouse_entered.connect(func() -> void: ticked.emit())
	return b


func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.3, 0.19, 0.1, 0.25)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = RED
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _knob(22, INK, PAPER)
	s.add_theme_icon_override("grabber", knob)
	s.add_theme_icon_override("grabber_highlight", _knob(26, RED, PAPER))
	s.mouse_entered.connect(func() -> void: ticked.emit())


## A round brass-tack knob: a ring of `ring` round a `fill` middle.
func _knob(px: int, ring: Color, fill: Color) -> ImageTexture:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := (px - 1) * 0.5
	for y: int in range(px):
		for x: int in range(px):
			var d := Vector2(x - c, y - c).length()
			var a := clampf(c - d + 0.5, 0.0, 1.0)
			var col := ring if d > c - 4.0 else fill
			if d < c - 7.0:
				col = ring
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ the 3D tokens
## A small 3D model in its own little world, rendered at low resolution (chunky pixels, like the
## scene) and turning slowly: a round by each save (an empty case lying down for an empty slot),
## the phonograph over Settings.
func _token(path: String, box: Vector2, lying: bool, phase: float) -> Control:
	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = box
	holder.stretch = true
	holder.stretch_shrink = 3
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	holder.add_child(vp)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	var model := (load(path) as PackedScene).instantiate() as Node3D
	pivot.add_child(model)
	if lying:
		var bullet := model.find_child("bullet", true, false) as Node3D
		if bullet != null:
			bullet.visible = false
		model.rotation = Vector3(0, 0, PI * 0.5)
	# framed by its bounds: centred on the pivot, the camera back far enough for its height
	var aabb := _bounds(model)
	model.position -= aabb.get_center()
	var span := maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z) * box.y / box.x)
	if lying:
		span *= 0.7                 # (a case on its side is short: closer, so it reads)
	var cam := Camera3D.new()
	cam.fov = 30.0
	var eye := Vector3(0, span * 0.35, span * 2.1)
	cam.transform = Transform3D(Basis.looking_at(-eye), eye)
	vp.add_child(cam)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.78, 0.5)
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-35, 40, 0)
	vp.add_child(key)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.42, 0.3)
	env.environment.ambient_light_energy = 0.7
	vp.add_child(env)
	pivot.rotation.y = phase
	pivot.set_meta("lying", lying)
	_spinners.append(pivot)
	return holder


## Its bounds in its parent's space (before it is in the tree: from the local transforms).
func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b := _local_xform(n, mi) * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return n.transform * out


func _local_xform(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != root:
		if at is Node3D:
			t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


func _process(delta: float) -> void:
	for p: Node3D in _spinners:
		if is_instance_valid(p):
			p.rotation.y += delta * (0.35 if p.get_meta("lying") else 0.9)
