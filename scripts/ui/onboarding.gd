class_name Onboarding
extends Control

## How the game is played: a small worn window over the table, and in it a real picture of the
## game (captured from play, assets/tutorial/) with a few plain words under it. It lives inside
## the table stage, so the stage's pixelation goes over it too (nothing crisp).
## Click / Enter / Space: next. Right click / Left: back. Esc: skip.

signal closed

const TYPE := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const BONE := Color(0.92, 0.85, 0.7)
const DIM := Color(0.72, 0.64, 0.52)
const EMBER := Color(1.0, 0.66, 0.3)
const WOOD := Color(0.17, 0.11, 0.08)
const WOOD_DARK := Color(0.08, 0.05, 0.04)

const PAGES := [
	{"pic": "mesa", "title": "Tu turno",
		"text": "Tira una carta del mismo color o número\nque la del centro."},
	{"pic": "mazo", "title": "Si no tienes ninguna",
		"text": "Haz clic en el mazo: robas una carta\ny el turno pasa a él."},
	{"pic": "comer", "title": "Comer",
		"text": "Un +2 o un +4 hace que el otro robe: eso es comer.\nCada carta comida le quita 1 de vida."},
	{"pic": "cuanto", "title": "Cuánto se come",
		"text": "Un +2 quita 2 de vida. Un +4 quita 4: el doble.\nNo los tires por tirar: guárdalos para cuando el bote\nesté lleno, y el golpe se lo lleva también."},
	{"pic": "comodin", "title": "El comodín",
		"text": "Se tira encima de cualquier carta.\nDespués eliges el color que sigue."},
	{"pic": "uno", "title": "¡UNO!",
		"text": "Si a alguien le queda una carta, sale la campana.\nCuando arda, pulsa ESPACIO antes que él: el lento se come 2.\nSi pulsas antes de que arda, te los comes tú."},
	{"pic": "bote", "title": "El bote",
		"text": "Cada carta tirada pone 1 ficha en el bote.\nQuien haga comer al otro se lo lleva entero."},
]

## (kept for the callers: the pictures need no 3D view any more)
var duel: Node

var _page := 0
var _open := false
var _in := 0.0          # 0..1 the window coming up
var _turn := 1.0        # 0..1 the picture settling after a page turn
var _hover := ""        # "next" | "back" | ""
var _tex := {}
const HOLD_TIME := 0.8      # Space held this long skips the whole thing (a tap turns the page)
var _hold := 0.0
var _space_down := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	for p: Dictionary in PAGES:
		var path := "res://assets/tutorial/%s.png" % p["pic"]
		if ResourceLoader.exists(path):
			_tex[p["pic"]] = load(path)


func open() -> void:
	_page = 0
	_open = true
	visible = true
	move_to_front()
	_in = 0.0
	create_tween().tween_property(self, "_in", 1.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_turned()
	await closed


func is_open() -> bool:
	return _open


func close() -> void:
	if not _open:
		return
	_open = false
	var t := create_tween()
	t.tween_property(self, "_in", 0.0, 0.18)
	t.tween_callback(func() -> void:
		visible = false
		closed.emit())


func _turned() -> void:
	_turn = 0.0
	create_tween().tween_property(self, "_turn", 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _next() -> void:
	if _page >= PAGES.size() - 1:
		close()
		return
	_page += 1
	_turned()


func _back() -> void:
	if _page > 0:
		_page -= 1
		_turned()


# ------------------------------------------------------------------ layout
func _panel() -> Rect2:
	var u := size.y / 720.0
	var sz := Vector2(640, 552) * u
	return Rect2((size - sz) * 0.5 + Vector2(0, (1.0 - _in) * 40.0 * u), sz)


func _pic_rect() -> Rect2:
	var p := _panel()
	var u := size.y / 720.0
	var w := p.size.x - 56.0 * u
	return Rect2(p.position + Vector2(28, 66) * u, Vector2(w, w * 270.0 / 480.0))


func _button(which: String) -> Rect2:
	var p := _panel()
	var u := size.y / 720.0
	var w := 130.0 * u
	var h := 34.0 * u
	var y := p.end.y - h - 16.0 * u
	if which == "next":
		return Rect2(Vector2(p.end.x - w - 24.0 * u, y), Vector2(w, h))
	return Rect2(Vector2(p.end.x - 2.0 * w - 34.0 * u, y), Vector2(w, h))


func _gui_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		var at: Vector2 = event.position
		_hover = "next" if _button("next").has_point(at) else ("back" if _page > 0 and _button("back").has_point(at) else "")
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT or (_page > 0 and _button("back").has_point(event.position)):
			_back()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_next()
	accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey) or not event.pressed:
		return
	match (event as InputEventKey).keycode:
		KEY_SPACE:
			if not event.echo:
				_space_down = true      # (tap: next page on release; held: the ring fills, skip)
		KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT, KEY_D:
			_next()
		KEY_LEFT, KEY_A:
			_back()
		KEY_ESCAPE:
			close()
		_:
			return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _open and _space_down:
		if Input.is_key_pressed(KEY_SPACE):
			_hold += delta / HOLD_TIME
			if _hold >= 1.0:
				_space_down = false
				_hold = 0.0
				close()
		else:
			_space_down = false
			if _hold < 0.3:
				_next()
	if not _space_down:
		_hold = move_toward(_hold, 0.0, delta * 3.0)
	if visible:
		var full := get_viewport_rect().size
		if size != full:
			position = -get_parent().global_position if get_parent() is Control else Vector2.ZERO
			size = full
		queue_redraw()


# ------------------------------------------------------------------ drawing
## A rough-cut slab: a rectangle whose edges are a little off, like it was sawn by hand.
func _rough_rect(r: Rect2, col: Color, seed_v: float, rough: float) -> void:
	var pts := PackedVector2Array()
	var steps := 9
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for side: int in range(4):
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		for k: int in range(steps):
			var p := a.lerp(b, float(k) / steps)
			var n := (b - a).orthogonal().normalized()
			var h := sin((side * steps + k) * 12.9898 + seed_v) * 43758.5453
			h -= floorf(h)
			pts.append(p + n * (h - 0.5) * rough)
	draw_colored_polygon(pts, col)


func _draw() -> void:
	if _in <= 0.01:
		return
	var u := size.y / 720.0
	var a := clampf(_in, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55 * a))
	var p := _panel()
	# the window: a dark slab with a lighter worn face, both a little crooked
	draw_set_transform(p.get_center(), -0.008, Vector2.ONE)
	var local := Rect2(-p.size * 0.5, p.size)
	_rough_rect(local.grow(6.0 * u), Color(WOOD_DARK, a), 3.0, 7.0 * u)
	_rough_rect(local, Color(WOOD, a), 7.0, 5.0 * u)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var page: Dictionary = PAGES[_page]
	draw_string(TYPE, p.position + Vector2(30, 48) * u, page["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, int(32 * u), Color(EMBER, a))
	# the picture: the real game, set in a black mat, nudged as the page turns
	var pr := _pic_rect()
	pr.position.x += (1.0 - _turn) * 18.0 * u
	_rough_rect(pr.grow(5.0 * u), Color(0.02, 0.01, 0.01, a), 11.0 + _page, 4.0 * u)
	var tex: Texture2D = _tex.get(page["pic"], null)
	if tex != null:
		draw_texture_rect(tex, pr, false, Color(1, 1, 1, a * (0.4 + 0.6 * _turn)))
	var ty := pr.end.y + 36.0 * u
	for line: String in (page["text"] as String).split("\n"):
		# (wrapped to the slab: a long sentence ran off its right edge, cut mid-word)
		var tw := p.size.x - 60.0 * u
		var tfs := int(19 * u)
		draw_multiline_string(TYPE, Vector2(p.position.x + 30.0 * u, ty), line, HORIZONTAL_ALIGNMENT_LEFT, tw, tfs, -1, Color(BONE, a))
		ty += TYPE.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, tw, tfs).y + 4.0 * u
	var fy := _button("next").end.y - 9.0 * u
	draw_string(TYPE, Vector2(p.position.x + 30.0 * u, fy), "%d de %d" % [_page + 1, PAGES.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u), Color(DIM, 0.8 * a))
	_draw_hold(Vector2(p.position.x + 104.0 * u, fy), a, u)
	_word_button("next", "A jugar" if _page == PAGES.size() - 1 else "Seguir", a, u)
	if _page > 0:
		_word_button("back", "Atrás", a, u)


## "Mantén ESPACIO para saltar": a ring that fills while Space is held (and drains if let go),
## the words warming up with it; full, it skips.
func _draw_hold(at: Vector2, a: float, u: float) -> void:
	var k := clampf(_hold, 0.0, 1.0)
	var c := at + Vector2(9.0 * u, -5.0 * u)
	var r := 8.0 * u * (1.0 + 0.25 * k)
	draw_arc(c, r, 0.0, TAU, 20, Color(DIM, 0.5 * a), maxf(2.0 * u, 1.0))
	if k > 0.0:
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * k, 20, Color(EMBER, a), maxf(3.0 * u, 1.5))
	var txt := "Mantén ESPACIO para saltar"
	var jit := Vector2(sin(Time.get_ticks_msec() * 0.07), 0.0) * 1.5 * u * k
	draw_string(TYPE, Vector2(c.x + 16.0 * u, at.y) + jit, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u), Color(DIM, 0.8 * a).lerp(Color(EMBER, a), k))


func _word_button(which: String, text: String, a: float, u: float) -> void:
	var r := _button(which)
	var lit := _hover == which
	_rough_rect(r, Color(0.32, 0.18, 0.1, a) if lit else Color(0.24, 0.15, 0.1, a), 21.0 + r.position.x, 3.0 * u)
	var fs := int(20 * u)
	var w := TYPE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(TYPE, Vector2(r.get_center().x - w * 0.5, r.get_center().y + fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(EMBER if lit else BONE, a))
