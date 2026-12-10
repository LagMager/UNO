extends Control

## Your objects, top right, out of the way (like a card game's consumable slots): a small
## "Objetos 2/3" and one square slot per place in the inventory. Each slot: the object drawn
## big, its key, and its state at a glance (the ulti: a ring that fills with your streak; the
## mirror: a pulsing gold edge while it is up; spent: dark). Hover one: what it is and how to use
## it. Click a ready active one to use it. Drawn at full resolution (not pixelated): it is read.

signal slot_clicked(index: int)

const FONT := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
const GOLD := Color(1.0, 0.8, 0.35)
const PAPER := Color(0.93, 0.86, 0.7)
const DIM := Color(0.7, 0.62, 0.5)

## [{id, name, kind, text, how, key, ready, spent, armed, charge (0..1, -1 none)}]
var slots: Array = []
var capacity := 3
var _flash := {}
var _hover := -1
var _time := 0.0
var _shown := 0.0
## (tests: show this slot's description as if hovered)
var force_hover := -1
## An object being used: it leaves its slot, comes to the middle of the screen big, with a
## burst of light, its name and what it just did, and goes back. {id, name, line, t, slot}
var _ann := {}
const ANN_TIME := 1.7
## The objects' own pictures (Gemini, assets/ui/items): <id>.png, and per state <id>_armed.png,
## <id>_ready.png, <id>_spent.png. Missing ones: the object is drawn in code.
const ITEM_DIR := "res://assets/ui/items/"
var _tex_cache := {}


func _tex(id: String, state: String) -> Texture2D:
	var key := id + "_" + state
	if not _tex_cache.has(key):
		var path := ITEM_DIR + (id if state == "" else id + "_" + state) + ".png"
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
		if _tex_cache[key] == null and state != "":
			_tex_cache[key] = _tex(id, "")
	return _tex_cache[key]


## Show an object being used (see _ann).
func announce(id: String, item_name: String, line: String) -> void:
	var slot := -1
	for i: int in range(slots.size()):
		if str(slots[i]["id"]) == id:
			slot = i
	_ann = {"id": id, "name": item_name, "line": line, "t": 0.0, "slot": slot}
	_flash[id] = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the pictures are pixel art (40 px, like the 3D's pixels): drawn without smoothing
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_slots(list: Array, cap: int) -> void:
	slots = list
	capacity = cap


func flash(id: String) -> void:
	_flash[id] = 1.0


func _u() -> float:
	return size.y / 720.0


## Slot i on this control.
func slot_rect(i: int) -> Rect2:
	var u := _u()
	var s := 58.0 * u
	var gap := 8.0 * u
	var right := size.x - 16.0 * u
	var x := right - (capacity - i) * s - (capacity - 1 - i) * gap
	return Rect2(Vector2(x, 84.0 * u), Vector2(s, s))


func slot_at(p: Vector2) -> int:
	if slots.is_empty():
		return -1
	for i: int in range(capacity):
		if slot_rect(i).has_point(p):
			return i
	return -1


func _process(delta: float) -> void:
	_time += delta
	for k: String in _flash.keys():
		_flash[k] = maxf(float(_flash[k]) - delta * 1.6, 0.0)
	_shown = move_toward(_shown, 1.0 if not slots.is_empty() and visible else 0.0, delta * 4.0)
	if not _ann.is_empty():
		_ann["t"] = float(_ann["t"]) + delta
		if float(_ann["t"]) >= ANN_TIME:
			_ann = {}
	var h := slot_at(get_local_mouse_position()) if _shown > 0.5 else -1
	if force_hover >= 0:
		h = force_hover
	if h != _hover:
		_hover = h
	queue_redraw()


func _draw() -> void:
	if _shown <= 0.01 or slots.is_empty():
		_draw_announce(_u())          # (a Golpe total shows even with no objects)
		return
	var u := _u()
	var a := _shown
	var first := slot_rect(0)
	var head := "Objetos %d/%d" % [slots.size(), capacity]
	_text(Vector2(first.position.x, first.position.y - 8.0 * u), head, int(17 * u), Color(DIM, a))
	var hint := "Tecla I"
	var hw := FONT.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x
	_text(Vector2(slot_rect(capacity - 1).end.x - hw, first.position.y - 8.0 * u), hint, int(15 * u), Color(DIM, a * 0.8))
	for i: int in range(capacity):
		var r := slot_rect(i)
		if i >= slots.size():
			# an empty place: just its outline
			_box(r, Color(0.06, 0.04, 0.03, 0.45 * a), Color(DIM, 0.25 * a), 1.5 * u)
			continue
		var it: Dictionary = slots[i]
		var fl: float = _flash.get(it["id"], 0.0)
		var spent: bool = it.get("spent", false)
		var ready: bool = it.get("ready", false)
		var armed: bool = it.get("armed", false)
		var lift := (3.0 * u if i == _hover else 0.0) + fl * 4.0 * u * sin(_time * 30.0)
		r.position.y -= lift
		var edge := Color(0.55, 0.4, 0.25, a)
		if ready:
			edge = Color(GOLD, a * (0.7 + 0.3 * sin(_time * 5.0 + i)))
		if armed:
			edge = Color(GOLD, a * (0.6 + 0.4 * sin(_time * 9.0)))
		if spent:
			edge = Color(0.3, 0.25, 0.2, a)
		# soft glow behind a ready / used one
		var glow: float = (0.25 if ready or armed else 0.0) + fl * 0.6
		if glow > 0.0:
			for k: int in range(3):
				_box(r.grow((3.0 + k * 3.0) * u), Color(GOLD, glow * a * (0.3 - k * 0.08)), Color(0, 0, 0, 0), 0.0)
		draw_rect(Rect2(r.position + Vector2(3, 4) * u, r.size), Color(0, 0, 0, 0.45 * a))
		_box(r, Color(0.09, 0.06, 0.045, 0.92 * a), edge, 2.0 * u)
		var state := "spent" if spent else ("armed" if armed else ("ready" if ready else ""))
		_icon(str(it["id"]), r.get_center() + Vector2(0, -2.0 * u), r.size.x * 0.34, spent, a, state)
		# the ulti's charge: a ring around the slot that fills with your streak
		var charge: float = it.get("charge", -1.0)
		if charge >= 0.0 and not spent:
			var c := r.get_center()
			var rad := r.size.x * 0.47
			draw_arc(c, rad, 0.0, TAU, 40, Color(0, 0, 0, 0.5 * a), 3.0 * u)
			if charge > 0.0:
				draw_arc(c, rad, -PI * 0.5, -PI * 0.5 + TAU * minf(charge, 1.0), 40, Color(GOLD if charge >= 1.0 else Color(0.85, 0.45, 0.2), a), 3.0 * u)
		if spent:
			_messy_x(r.grow(-6.0 * u), u, a, i)
		var key: String = it.get("key", "")
		if key != "" and not spent:
			var kc := r.position + Vector2(12.0, r.size.y / u - 12.0) * u
			draw_circle(kc, 8.0 * u, Color(0.05, 0.03, 0.02, 0.95 * a))
			draw_arc(kc, 8.0 * u, 0.0, TAU, 16, Color(GOLD if ready else DIM, a), 1.5 * u)
			var kw := FONT.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x
			draw_string(FONT, kc + Vector2(-kw * 0.5, 5.0 * u), key, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u), Color(GOLD if ready else PAPER, a))
	if _hover >= 0 and _hover < slots.size() and _ann.is_empty():
		_tooltip(slots[_hover], slot_rect(_hover), u, a)
	_draw_announce(u)


func _draw_announce(u: float) -> void:
	if _ann.is_empty():
		return
	var t: float = _ann["t"]
	var id: String = _ann["id"]
	var from := slot_rect(int(_ann["slot"])).get_center() if int(_ann["slot"]) >= 0 else Vector2(size.x * 0.5, size.y * 0.85)
	var mid := Vector2(size.x * 0.5, size.y * 0.42)
	var go := clampf(t / 0.28, 0.0, 1.0)
	var back := clampf((t - (ANN_TIME - 0.38)) / 0.38, 0.0, 1.0)
	# out: an overshoot (back ease) to the middle; home: quick, shrinking into its slot
	var out_k := 1.0 + 2.70158 * pow(go - 1.0, 3) + 1.70158 * pow(go - 1.0, 2)
	var pos := from.lerp(mid, out_k).lerp(from, back * back)
	var scale := lerpf(0.35, 1.0, out_k) * lerpf(1.0, 0.3, back)
	pos.y += sin(t * 5.0) * 3.0 * u * (1.0 - back)
	var hold := clampf(go * 3.0, 0.0, 1.0) * (1.0 - back)
	# the room dims around it
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.32 * hold))
	# rays of light turning behind it
	var rays := 14
	for k: int in range(rays):
		var ang := t * 0.9 + k * TAU / rays
		var len_r := (150.0 + 30.0 * sin(t * 6.0 + k)) * u * scale
		var w_r := 0.11
		var pts := PackedVector2Array([pos, pos + Vector2.from_angle(ang - w_r) * len_r, pos + Vector2.from_angle(ang + w_r) * len_r])
		draw_colored_polygon(pts, Color(GOLD, 0.22 * hold))
	# a flash ring going out as it arrives
	var ring := clampf((t - 0.2) / 0.5, 0.0, 1.0)
	if ring > 0.0 and ring < 1.0:
		draw_arc(pos, lerpf(40.0, 190.0, ring) * u, 0.0, TAU, 48, Color(1, 0.95, 0.8, 0.7 * (1.0 - ring)), lerpf(10.0, 2.0, ring) * u)
	for k: int in range(4):
		draw_circle(pos, (95.0 - k * 14.0) * u * scale, Color(GOLD, 0.07 * hold))
	var s := 64.0 * u * scale
	draw_circle(pos, s * 1.15, Color(0.08, 0.05, 0.04, 0.85 * maxf(hold, 1.0 - back)))
	draw_arc(pos, s * 1.15, 0.0, TAU, 40, Color(GOLD, maxf(hold, 0.3)), 3.0 * u)
	_icon("bala" if id == "golpe" else id, pos, s, false, 1.0, "armed" if id == "espejo" else "ready")
	# its name and what it did, under it
	var name_fs := int(40 * u)
	var line_fs := int(24 * u)
	var ta := clampf((t - 0.15) / 0.2, 0.0, 1.0) * (1.0 - clampf(back * 2.5, 0.0, 1.0))
	if ta > 0.0:
		var nm: String = _ann["name"]
		var nw := FONT.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		var ny := mid.y + 110.0 * u
		_text(Vector2(mid.x - nw * 0.5, ny), nm, name_fs, Color(PAPER, ta))
		var ln: String = _ann["line"]
		var lw := FONT.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, line_fs).x
		_text(Vector2(mid.x - lw * 0.5, ny + 34.0 * u), ln, line_fs, Color(GOLD, ta))


## Spent: crossed out by hand, a quick messy X in red ink (two strokes that overshoot, wobble
## and go over themselves once), the same each frame.
func _messy_x(r: Rect2, u: float, a: float, seed_i: int) -> void:
	var ink := Color(0.72, 0.12, 0.08, 0.9 * a)
	var strokes := [[r.position + Vector2(-2, 3) * u, r.end + Vector2(3, -1) * u],
		[Vector2(r.end.x + 1.0 * u, r.position.y - 2.0 * u), Vector2(r.position.x - 3.0 * u, r.end.y + 2.0 * u)]]
	for k: int in range(2):
		var p0: Vector2 = strokes[k][0]
		var p1: Vector2 = strokes[k][1]
		var nrm := (p1 - p0).orthogonal().normalized()
		for pass_i: int in range(2):
			var pts := PackedVector2Array()
			var n := 9
			for j: int in range(n + 1):
				var f := float(j) / n
				var wob := sin(f * 7.0 + seed_i * 2.3 + k * 1.7 + pass_i * 2.9) * 2.2 * u
				wob += sin(f * 17.0 + seed_i + k * 4.1 + pass_i) * 0.9 * u
				pts.append(p0.lerp(p1, f) + nrm * (wob + (pass_i * 2.0 - 1.0) * 1.1 * u))
			var w := (3.4 if pass_i == 0 else 2.0) * u
			draw_polyline(pts, Color(ink, ink.a * (1.0 if pass_i == 0 else 0.7)), w, true)


## Hovered: a dark card under the slots, right-aligned, with the name, its kind, what it does and
## how to use it.
func _tooltip(it: Dictionary, r: Rect2, u: float, a: float) -> void:
	var w := 300.0 * u
	var pad := 12.0 * u
	var fs := int(17 * u)
	var lines: Array = []
	for t: String in [str(it.get("text", "")), str(it.get("how", ""))]:
		lines.append_array(_wrap(t, w - pad * 2.0, fs))
	var line_h := fs * 1.2
	var h := pad * 2.0 + 26.0 * u + lines.size() * line_h + 6.0 * u
	var x := minf(r.position.x, size.x - 16.0 * u - w)
	var box := Rect2(Vector2(x, r.end.y + 10.0 * u), Vector2(w, h))
	draw_rect(Rect2(box.position + Vector2(4, 5) * u, box.size), Color(0, 0, 0, 0.5 * a))
	_box(box, Color(0.1, 0.07, 0.05, 0.96 * a), Color(0.55, 0.4, 0.25, a), 2.0 * u)
	var y := box.position.y + pad + 18.0 * u
	_text(Vector2(box.position.x + pad, y), str(it["name"]), int(22 * u), Color(PAPER, a))
	var kind := str(it.get("kind", ""))
	var kc: Color = {"Pasiva": Color("#9fc07a"), "Activa": Color("#e0b050"), "Ulti": Color("#e06a3a")}.get(kind, DIM)
	var kw := FONT.get_string_size(kind, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u)).x
	_text(Vector2(box.end.x - pad - kw, y), kind, int(16 * u), Color(kc, a))
	y += 10.0 * u
	var n_text: int = _wrap(str(it.get("text", "")), w - pad * 2.0, fs).size()
	for k: int in range(lines.size()):
		y += line_h
		_text(Vector2(box.position.x + pad, y), lines[k], fs, Color(PAPER if k < n_text else DIM, a))


func _wrap(t: String, width: float, fs: int) -> Array:
	var out: Array = []
	var cur := ""
	for word: String in t.split(" "):
		var test := word if cur == "" else cur + " " + word
		if FONT.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width and cur != "":
			out.append(cur)
			cur = word
		else:
			cur = test
	if cur != "":
		out.append(cur)
	return out


func _text(at: Vector2, t: String, fs: int, col: Color) -> void:
	draw_string(FONT, at + Vector2(1.5, 1.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, col.a * 0.7))
	draw_string(FONT, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _box(r: Rect2, fill: Color, edge: Color, w: float) -> void:
	draw_rect(r, fill)
	if w > 0.0:
		draw_rect(r, edge, false, w)


## The object: its picture if it has one (in this state), else drawn simply.
func _icon(id: String, c: Vector2, s: float, spent: bool, a: float, state := "") -> void:
	var tex := _tex(id, state)
	if tex != null:
		var side := s * 2.4
		var fit := side / maxf(tex.get_width(), tex.get_height())
		var sz := Vector2(tex.get_width(), tex.get_height()) * fit
		draw_texture_rect(tex, Rect2(c - sz * 0.5, sz), false, Color(1, 1, 1, a) if not spent or state == "spent" else Color(0.35, 0.32, 0.3, a))
		return
	var ink := Color(0.25, 0.22, 0.2, a) if spent else Color(1, 1, 1, a)
	match id:
		"herradura":
			var iron := Color(0.62, 0.58, 0.52) * ink
			draw_arc(c + Vector2(0, -s * 0.1), s * 0.72, PI * 0.12, PI * 1.88, 24, Color(0.1, 0.08, 0.06, a), s * 0.42)
			draw_arc(c + Vector2(0, -s * 0.1), s * 0.72, PI * 0.12, PI * 1.88, 24, iron, s * 0.3)
			for k: int in range(6):
				var ang := PI * 0.25 + k * PI * 0.3
				draw_circle(c + Vector2(0, -s * 0.1) + Vector2(cos(ang), sin(ang)) * s * 0.72 * Vector2(1, 1), s * 0.05, Color(0.15, 0.1, 0.08, a))
		"espejo":
			draw_rect(Rect2(c + Vector2(-s * 0.12, s * 0.55), Vector2(s * 0.24, s * 0.45)), Color(0.45, 0.3, 0.15) * ink)
			draw_circle(c, s * 0.75, Color(0.12, 0.08, 0.05, a))
			draw_circle(c, s * 0.68, Color(0.7, 0.52, 0.25) * ink)
			draw_circle(c, s * 0.54, Color(0.55, 0.66, 0.72) * ink)
			draw_line(c + Vector2(-s * 0.3, s * 0.1), c + Vector2(s * 0.05, -s * 0.3), Color(1, 1, 1, 0.85 * a), s * 0.1)
		"bala":
			var body := Rect2(c + Vector2(-s * 0.26, -s * 0.1), Vector2(s * 0.52, s * 0.8))
			draw_rect(body.grow(s * 0.06), Color(0.1, 0.07, 0.05, a))
			draw_rect(body, Color(0.78, 0.55, 0.22) * ink)
			draw_rect(Rect2(body.position + Vector2(0, body.size.y * 0.78), Vector2(body.size.x, body.size.y * 0.1)), Color(0.5, 0.33, 0.12) * ink)
			var tip := PackedVector2Array([c + Vector2(-s * 0.26, -s * 0.1), c + Vector2(s * 0.26, -s * 0.1), c + Vector2(s * 0.1, -s * 0.62), c + Vector2(-s * 0.1, -s * 0.62)])
			draw_colored_polygon(tip, Color(0.85, 0.88, 0.93) * ink)
			draw_line(c + Vector2(-s * 0.12, -s * 0.15), c + Vector2(-s * 0.05, -s * 0.5), Color(1, 1, 1, 0.7 * a), s * 0.07)
