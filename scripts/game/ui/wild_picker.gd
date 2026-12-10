class_name WildPicker
extends Control

## Choosing a Wild's color: a UI over everything (the cards included). The Wild rises in
## front of your face in 3D (DuelView.wild_show); this layer dims the table and lays four
## painted tin chips across the screen, one per color, with the name under each. The one
## under the mouse grows and trembles and stains the card. Right click (or Esc) puts it back.

signal color_chosen(color: Card.CardColor)
signal cancelled

const COLORS := [Card.CardColor.RED, Card.CardColor.YELLOW, Card.CardColor.GREEN, Card.CardColor.BLUE]
const NAMES := ["Rojo", "Amarillo", "Verde", "Azul"]
const TINTS := [Color("#c0392b"), Color("#e2b33c"), Color("#3f9b4f"), Color("#2f6fb8")]
const INK := Color("#120d0b")
const PAPER := Color("#efe2c4")
const FELL := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
const R := 46.0          # chip radius
const GAP := 150.0       # between chip centers

var duel: Node   # DuelView
var _locked := true
var _hover := -1
var _open := 0.0           # 0..1 the layer fading/popping in
var _pop: Array[float] = [0.0, 0.0, 0.0, 0.0]     # each chip's own pop-in (staggered)
var _grow: Array[float] = [1.0, 1.0, 1.0, 1.0]
var _chosen := -1
var _time := 0.0
var _shake := Vector2.ZERO
var _shake_wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 50      # over the hand and the table


## from: the Wild's rect in the hand (global), hand_index: its position in the hand.
func open(from: Rect2 = Rect2(), hand_index: int = -1) -> void:
	visible = true
	_locked = true
	_hover = -1
	_chosen = -1
	_open = 0.0
	for i: int in range(4):
		_pop[i] = 0.0
		_grow[i] = 1.0
	move_to_front()
	var start := from.get_center() if from.size != Vector2.ZERO else Vector2(size.x * 0.5, size.y - 90)
	duel.wild_show(start - duel.get_global_rect().position, hand_index)
	var pts: Array = []
	for i: int in range(4):
		pts.append(global_position + _center(i) - duel.get_global_rect().position)
	duel.wild_tokens_show(pts, NAMES, TINTS)
	create_tween().tween_property(self, "_open", 1.0, 0.25)
	for i: int in range(4):
		var t := create_tween()
		t.tween_interval(0.12 + i * 0.07)
		t.tween_method(func(v: float) -> void: _pop[i] = v, 0.0, 1.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.45).timeout
	_locked = false


func _center(i: int) -> Vector2:
	return Vector2(size.x * 0.5 + (i - 1.5) * GAP, size.y * 0.6)


func _pick(at: Vector2) -> int:
	for i: int in range(4):
		if at.distance_to(_center(i)) < R * 1.25:
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	accept_event()
	if _locked or not (event is InputEventMouse):
		return
	var at := (event as InputEventMouse).position
	if event is InputEventMouseMotion:
		var h := _pick(at)
		if h != _hover:
			_hover = h
			duel.wild_hover(_hover)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var h := _pick(at)
			if h >= 0:
				_choose(h)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and not _locked and event.is_action_pressed("ui_cancel"):
		_cancel()


func _cancel() -> void:
	_locked = true
	duel.wild_cancel()
	await _close()
	cancelled.emit()


func _choose(i: int) -> void:
	_locked = true
	_chosen = i
	duel.wild_choose(i)
	# the chosen chip slams forward, the others drop away
	var t := create_tween()
	t.tween_method(func(v: float) -> void: _grow[i] = v, 1.35, 1.7, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.3).timeout
	await _close()
	color_chosen.emit(COLORS[i])


func _close() -> void:
	var t := create_tween()
	t.tween_property(self, "_open", 0.0, 0.18)
	await t.finished
	duel.wild_tokens_hide()
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	for i: int in range(4):
		if i == _chosen:
			continue
		var want := 1.3 if i == _hover else (0.86 if _hover >= 0 else 1.0)
		if _chosen >= 0:
			want = 0.0
		_grow[i] = lerpf(_grow[i], want, 1.0 - exp(-delta * 16.0))
	# the hovered chip trembles: it snaps to a new offset at uneven intervals
	_shake_wait -= delta
	if _shake_wait <= 0.0:
		_shake_wait = _rng.randf_range(0.03, 0.08)
		_shake = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 2.5
	duel.wild_tokens_update(_hover, _chosen, delta)
	queue_redraw()


func _draw() -> void:
	if _open <= 0.0:
		return
	# the table dims: everything but the choice steps back (the chips and words are 3D: DuelView)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.3 * _open))


## A painted tin chip: a notched dark rim, the paint, a worn inner ring and a glint.
func _chip(c: Vector2, r: float, tint: Color, lit: bool, a: float) -> void:
	draw_circle(c + Vector2(4, 6), r * 1.05, Color(0, 0, 0, 0.45 * a))
	for k: int in range(14):
		var ang := k * TAU / 14.0 + _time * (0.6 if lit else 0.0)
		draw_circle(c + Vector2(cos(ang), sin(ang)) * r * 0.97, r * 0.17, Color(INK, a))
	draw_circle(c, r, Color(INK, a))
	draw_circle(c, r * 0.9, Color(PAPER.darkened(0.25), a))
	var paint := tint.lightened(0.12) if lit else tint
	draw_circle(c, r * 0.8, Color(paint.darkened(0.3), a))
	draw_circle(c, r * 0.72, Color(paint, a))
	draw_arc(c, r * 0.5, 0.0, TAU, 32, Color(paint.darkened(0.35), a), 2.0)
	draw_arc(c, r * 0.6, PI * 1.1, PI * 1.6, 12, Color(1, 1, 1, 0.4 * a), 3.0)
