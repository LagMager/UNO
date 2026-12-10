class_name BackdropLayers
extends Node3D

## The painted half of the menu's view: cards set at their distance in front of the porch
## camera, so when the camera breathes or follows the mouse each one shifts by its own
## amount (parallax). From far to near:
## far ridges, mist, nearer ridges, more mist, a crag spire framing the right, a bolt when
## the lightning strikes, low mist over the bluff, then, right
## in front of you, a dead mesquite branch hanging from the corner.
## The 3D (the funnel, the porch, the Forastero, the souls) sits among them.
## The textures are painted by tools/paint_menu_layers.py (engraving and anime: flat tones,
## hatching, an ink line, a warm rim).

const DIR := "res://assets/textures/menu/layers/"
const LAYER := preload("res://resources/shaders/menu_layer.gdshader")
const ADD := preload("res://resources/shaders/menu_layer_add.gdshader")

var _cam_pos := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _tan_h := 0.5
var _tan_w := 0.9
var _flash_mats: Array[ShaderMaterial] = []
var _near_mats: Array[ShaderMaterial] = []     # only in the porch view: they'd cross other shots
var _bolt: MeshInstance3D
var _bolt_mat: ShaderMaterial
var _bolt_at := Vector3.ZERO
var _near_fade := 1.0
var _near_to := 1.0


## Lays the cards out for a camera at `pos` looking at `look` (vertical fov in degrees).
func build(pos: Vector3, look: Vector3, fov: float, aspect: float, vortex: Vector3) -> void:
	_cam_pos = pos
	_fwd = (look - pos).normalized()
	_right = _fwd.cross(Vector3.UP).normalized()
	_up = _right.cross(_fwd).normalized()
	_tan_h = tan(deg_to_rad(fov * 0.5))
	_tan_w = _tan_h * aspect
	# name, distance, screen x of the centre, texture v anchored at screen y, width (screens), scroll, repeat
	_card("far_ridge.png", 560.0, 0.5, 0.72, 0.41, 2.8, Vector2(0, 0), 1.4)
	_card("mist_far.png", 470.0, 0.5, 0.74, 0.44, 2.6, Vector2(0.0025, 0), 1.2)
	_card("mid_ridge.png", 330.0, 0.5, 0.82, 0.47, 2.5, Vector2(0, 0), 1.2)
	_card("crag_spire.png", 140.0, 0.97, 1.0, 0.66, 0.42, Vector2.ZERO, 1.0)
	# the bolt, when the lightning strikes
	_bolt_mat = ShaderMaterial.new()
	_bolt_mat.shader = ADD
	_bolt_mat.set_shader_parameter("tex", load(DIR + "bolt.png"))
	_bolt_mat.set_shader_parameter("tint", Color(1, 1, 1, 1))
	_bolt_mat.set_shader_parameter("soft_edges", 0.0)
	_bolt_mat.set_shader_parameter("fade", 0.0)
	_bolt = _world_card(_bolt_mat, vortex + Vector3(0, 40, 0), Vector2(36.0, 72.0), 0.0)
	_bolt_at = _bolt.position
	# right in front of you
	var branch := _card("branch_fg.png", 3.0, 0.89, 0.0, -0.03, 0.45, Vector2.ZERO, 1.0)
	branch.set_shader_parameter("sway", 0.09)
	branch.set_shader_parameter("sway_speed", 0.6)
	branch.set_shader_parameter("pivot", Vector2(1.0, 0.0))
	branch.set_shader_parameter("repeat_x", 1.0)
	_near_mats.append(branch)


## A card facing the camera at distance d: centre at screen x `sx`; the texture's row `v` sits
## at screen y `sy`; `width` in screen widths. Returns its material.
func _card(file: String, d: float, sx: float, v: float, sy: float, width: float, scroll: Vector2, repeat: float) -> ShaderMaterial:
	var tex: Texture2D = load(DIR + file)
	var w := width * 2.0 * d * _tan_w
	var h := w * float(tex.get_height()) / float(tex.get_width()) / repeat
	var frame_h := 2.0 * d * _tan_h
	var x := (sx - 0.5) * 2.0 * d * _tan_w
	# where row v lands, then the centre is half a card from it
	var y_at := (0.5 - sy) * frame_h
	var y := y_at + (v - 0.5) * h
	var m := ShaderMaterial.new()
	m.shader = LAYER
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("scroll", scroll)
	m.set_shader_parameter("repeat_x", repeat)
	m.set_shader_parameter("tint", Color(0.5, 0.46, 0.52))     # night: the painted land is dim
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	q.subdivide_width = 8
	q.subdivide_depth = 8
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var at := _cam_pos + _fwd * d + _right * x + _up * y
	mi.global_transform = Transform3D(Basis(_right, _up, -_fwd), at)
	_flash_mats.append(m)
	return m


func _world_card(m: ShaderMaterial, at: Vector3, size: Vector2, tilt: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var f := (_cam_pos - at)
	f.y = 0.0
	f = f.normalized()
	var r := Vector3.UP.cross(f).normalized()
	mi.global_transform = Transform3D(Basis(r, Vector3.UP, f).rotated(f, tilt), at)
	return mi


## The near cards only show in the porch view.
func show_near(on: bool) -> void:
	_near_to = 1.0 if on else 0.0


func update(delta: float, flash: float) -> void:
	_near_fade = move_toward(_near_fade, _near_to, delta * 2.5)
	for m: ShaderMaterial in _near_mats:
		m.set_shader_parameter("fade", _near_fade)
	for m: ShaderMaterial in _flash_mats:
		m.set_shader_parameter("flash", flash)
	if flash > 0.25 and float(_bolt_mat.get_shader_parameter("fade")) < 0.05:
		_bolt_mat.set_shader_parameter("flip", 1.0 if randf() < 0.5 else 0.0)
		_bolt.position = _bolt_at + _right * randf_range(-25.0, 25.0) + Vector3(0, randf_range(-10.0, 10.0), 0)
	_bolt_mat.set_shader_parameter("fade", clampf(flash * 1.6, 0.0, 1.0))
