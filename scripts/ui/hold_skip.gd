class_name HoldSkip
extends Control

## A skip arrow for cutscenes: an arrow in a ring, bottom or top corner of the screen. Hold it
## (mouse button on it, or the Space bar) and the ring fills; full, it skips. Let go and the
## ring drains back, so a stray click or tap never skips by accident.

signal skipped

const BONE := Color(0.92, 0.85, 0.7)
const EMBER := Color(1.0, 0.45, 0.15)
const RADIUS := 26.0
const HOLD_TIME := 0.9          # seconds held to skip
const LABEL_FONT := preload("res://assets/fonts/SpecialElite-Regular.ttf")

var label := "Mantén Espacio para saltar"
var _fill := 0.0
var _mouse_held := false
var _hover := false
var _done := false


func _ready() -> void:
	custom_minimum_size = Vector2(RADIUS * 2.0 + 8.0, RADIUS * 2.0 + 8.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(func() -> void: _hover = true)
	mouse_exited.connect(func() -> void:
		_hover = false
		_mouse_held = false)


## Ready to be held again (a new cutscene).
func reset() -> void:
	_fill = 0.0
	_done = false
	_mouse_held = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_held = event.pressed
		accept_event()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _done:
		return
	var held := _mouse_held or Input.is_key_pressed(KEY_SPACE)
	_fill = move_toward(_fill, 1.0 if held else 0.0, delta / HOLD_TIME * (1.0 if held else 2.5))
	if _fill >= 1.0:
		_done = true
		skipped.emit()
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var ink := Color(0.06, 0.04, 0.03, 0.75)
	draw_circle(c, RADIUS, ink)
	# the ring: dim all round, filling in ember as it is held
	draw_arc(c, RADIUS - 3.0, 0.0, TAU, 48, Color(BONE, 0.35 if not _hover else 0.55), 3.0, true)
	if _fill > 0.0:
		draw_arc(c, RADIUS - 3.0, -PI * 0.5, -PI * 0.5 + TAU * _fill, 48, EMBER, 4.0, true)
	# the arrow: a double chevron, pointing on
	var col := BONE.lerp(EMBER, _fill)
	# two chevrons 9 px wide, side by side, centred in the ring (from -9 to +9 around it)
	for k: int in range(2):
		var x := c.x - 9.0 + k * 9.0
		var pts := PackedVector2Array([Vector2(x, c.y - 9.0), Vector2(x + 9.0, c.y), Vector2(x, c.y + 9.0)])
		draw_polyline(pts, col, 3.5, true)
	# its label, always there, to its left
	var f := LABEL_FONT
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(f, Vector2(c.x - RADIUS - 12.0 - w, c.y + 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(BONE, 0.85).lerp(EMBER, _fill))
