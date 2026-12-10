extends VBoxContainer

## The duel's corner: your life as a scrap of paper with tally marks scratched in ink (four
## bundles of five), the number big over them, and what his next shot will take. When you are
## hit the scrap jumps and the lost marks are slashed out in red; with little left the number
## throbs. The rival's own count sits on a darker scrap in the other corner.
## (The old text labels are still filled in, hidden: the tests and the summaries read them.)

@onready var status_label: Label = $StatusLabel
@onready var progress_label: Label = $ProgressLabel
@onready var pile_label: Label = $PileLabel

const Encounter = preload("res://scripts/game/encounter.gd")
const RYE := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const FELL := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")
const PAPER := Color(0.88, 0.82, 0.68)
const INK := Color(0.09, 0.06, 0.05)
const RED := Color(0.68, 0.08, 0.04)
const TAG := Vector2(300, 132)

var _tag: Control
var _rival_tag: Control
var _hp := -1
var _max := 20
var _shown_hp := 20.0       # eased toward _hp: the marks are slashed one by one
var _hurt := 0.0            # 1 right after a hit, fades
var _time := 0.0
var _next_shot := 0
var _in_rounds := 0
var _round := 1
var _rival_name := ""
var _rival_hp := 0
var _rival_hurt := 0.0
var _finished := ""


func _ready() -> void:
	for l: Label in [status_label, progress_label, pile_label]:
		l.visible = false
	_tag = Control.new()
	_tag.custom_minimum_size = TAG + Vector2(20, 20)
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.draw.connect(_draw_tag)
	add_child(_tag)
	_tag.visible = false     # (your life is the chips on the table now: table_stage writes their count)
	_rival_tag = Control.new()
	_rival_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rival_tag.top_level = true
	_rival_tag.draw.connect(_draw_rival)
	add_child(_rival_tag)
	_rival_tag.visible = false    # (no numbers on screen: the table tells it)


## Where the life scrap is on screen (the tutorial frames it).
func life_rect() -> Rect2:
	return Rect2(_tag.global_position + Vector2(10, 10), TAG)


func render_hud(session: RefCounted) -> void:
	var encounter = session.encounter
	status_label.text = session.status_text()
	progress_label.text = session.progress_text()
	pile_label.text = "Carta arriba: %s  |  Color activo: %s  |  Mazo: %d" % [
		encounter.card_label(encounter.top_card()),
		encounter.active_color_name(),
		encounter.draw_pile.size()
	]
	var hp: int = maxi(encounter.player_health, 0)
	_max = maxi(Encounter.STARTING_HEALTH, hp)
	if _hp >= 0 and hp < _hp:
		_hurt = 1.0
	if _hp < 0 or hp > _hp:
		_shown_hp = hp
	_hp = hp
	var rival_hp: int = encounter.enemy_health
	if rival_hp < _rival_hp and _rival_name == str(encounter.enemy_profile()["name"]):
		_rival_hurt = 1.0
	_rival_hp = rival_hp
	_rival_name = str(encounter.enemy_profile()["name"])
	_next_shot = encounter.next_attack_damage()
	var interval: int = encounter.enemy_profile()["attack_interval"]
	_in_rounds = interval - (encounter.completed_rounds % interval)
	_round = encounter.completed_rounds + 1
	_finished = ""
	if encounter.phase == Encounter.PHASE_FINISHED:
		_finished = "VICTORIA" if encounter.result == "Victory" else "DERROTA"
	_tag.queue_redraw()
	_rival_tag.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_hurt = move_toward(_hurt, 0.0, delta * 1.4)
	_rival_hurt = move_toward(_rival_hurt, 0.0, delta * 1.6)
	if _shown_hp > _hp:
		_shown_hp = maxf(_shown_hp - delta * 9.0, _hp)
	var low := _hp >= 0 and _hp <= 5
	# the scrap jumps when hit, and shivers when you are nearly done
	var jolt := _hurt * _hurt * 14.0 + (1.6 if low else 0.0)
	_tag.position.x = sin(_time * 53.0) * jolt
	_tag.rotation = -0.03 + sin(_time * 41.0) * 0.02 * _hurt
	_tag.pivot_offset = TAG * 0.5
	_tag.queue_redraw()
	_rival_tag.size = Vector2(300, 70)
	_rival_tag.position = Vector2(30, 22) + Vector2(sin(_time * 47.0), 0) * _rival_hurt * 10.0
	_rival_tag.rotation = 0.0
	_rival_tag.queue_redraw()


## A torn edge: the scrap's outline with a ragged right side and bottom.
func _scrap(rect: Rect2, seed_k: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := 14
	for i: int in range(steps + 1):
		pts.append(rect.position + Vector2(rect.size.x * i / steps, sin(i * 3.1 + seed_k) * 1.5))
	for i: int in range(1, steps):
		pts.append(rect.position + Vector2(rect.size.x + sin(i * 2.3 + seed_k) * 4.0, rect.size.y * i / steps))
	for i: int in range(steps, -1, -1):
		pts.append(rect.position + Vector2(rect.size.x * i / steps, rect.size.y + sin(i * 4.7 + seed_k) * 3.5))
	return pts


func _draw_tag() -> void:
	if _hp < 0:
		return
	var c := _tag
	var r := Rect2(Vector2(10, 10), TAG)
	var shape := _scrap(r, 1.0)
	var shadow := PackedVector2Array()
	for p: Vector2 in shape:
		shadow.append(p + Vector2(5, 6))
	c.draw_colored_polygon(shadow, Color(0, 0, 0, 0.5))
	c.draw_colored_polygon(shape, PAPER.lerp(Color(1, 0.55, 0.45), _hurt * 0.5))
	var closed := shape.duplicate()
	closed.append(shape[0])
	c.draw_polyline(closed, INK, 2.0, true)
	# a pin
	c.draw_circle(r.position + Vector2(16, 14), 5.0, Color(0.3, 0.27, 0.24))
	c.draw_circle(r.position + Vector2(15, 13), 2.0, Color(0.7, 0.65, 0.6))
	# VIDA and the number
	c.draw_string(RYE, r.position + Vector2(30, 30), "VIDA", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
	var low := _hp <= 5
	var num_col := RED if low or _hurt > 0.2 else INK
	var size := 46 + int(_hurt * 16.0) + (int(3.0 + 3.0 * sin(_time * 7.0)) if low else 0)
	var num := str(_hp)
	var w := RYE.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(RYE, r.position + Vector2(TAG.x - 22 - w, 52), num, HORIZONTAL_ALIGNMENT_LEFT, -1, size, num_col)
	# the tallies: bundles of five, the fifth across; lost ones slashed out in red
	var x0 := r.position.x + 30.0
	var y0 := r.position.y + 62.0
	var h := 26.0
	var shown := ceili(_shown_hp)
	for i: int in range(_max):
		var group := i / 5
		var k := i % 5
		var gx := x0 + group * 62.0
		var wob := sin(i * 7.31) * 1.5
		var alive := i < shown
		var col := INK if alive else Color(INK, 0.22)
		if k < 4:
			var px := gx + k * 10.0
			c.draw_line(Vector2(px + wob, y0), Vector2(px - wob * 0.5, y0 + h), col, 3.0, true)
		else:
			c.draw_line(Vector2(gx - 5, y0 + h - 4), Vector2(gx + 37, y0 + 4), col, 3.0, true)
		if not alive:
			var px := gx + (k * 10.0 if k < 4 else 16.0)
			c.draw_line(Vector2(px - 6, y0 + 4), Vector2(px + 6, y0 + h - 4), RED, 3.0, true)
	# his next shot
	var line := "Su disparo: -%d %s" % [_next_shot, "esta ronda" if _in_rounds <= 1 else "en %d rondas" % _in_rounds]
	if not _finished.is_empty():
		line = _finished
	c.draw_string(FELL, r.position + Vector2(30, TAG.y - 14), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, RED if _in_rounds <= 1 else Color(INK, 0.8))
	c.draw_string(FELL, r.position + Vector2(TAG.x - 92, TAG.y - 14), "Ronda %d" % _round, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(INK, 0.65))


## The rival: his name and his life in the corner, no box (the scene is the frame).
func _draw_rival() -> void:
	if _rival_name.is_empty():
		return
	var c := _rival_tag
	var name := _rival_name.to_upper()
	var bone := Color(0.9, 0.82, 0.66)
	c.draw_string_outline(RYE, Vector2(0, 24), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 8, INK)
	c.draw_string(RYE, Vector2(0, 24), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, bone)
	var size := 34 + int(_rival_hurt * 14.0)
	var num := str(_rival_hp)
	var col := Color(1.0, 0.45, 0.28).lerp(Color.WHITE, _rival_hurt)
	c.draw_string_outline(RYE, Vector2(0, 64), num, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, INK)
	c.draw_string(RYE, Vector2(0, 64), num, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	var w := RYE.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string_outline(FELL, Vector2(w + 10, 62), "de vida", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, INK)
	c.draw_string(FELL, Vector2(w + 10, 62), "de vida", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(bone, 0.75))
