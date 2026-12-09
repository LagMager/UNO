class_name Forastero
extends Node3D

## The Forastero on the porch: his model (Tripo, rigged in Mixamo) and what he does with it:
## idle_smoke (loop: Mixamo's "Smoking"), walk (Mixamo "Walking", in place), turn (Mixamo "Right
## Turn", in place, its yaw taken out), push, walk
## (loop, in place: this node moves him), push, draw_shoot. Retargeted in Blender with
## Idea videojuego/herramientas/blender_mcp/umbral/mx_lib.py.
## The cigar is built here, in his right hand, so it can be flicked away.
## Facing: +Z of this node is his front.

signal arrived

const MODEL := preload("res://assets/models/menu/umbral/um_forastero.glb")
const GUN := preload("res://assets/models/revolver.glb")
const SCALE := 210.0                    # the rig is 0.93 tall in its own units: 1.95 m
const WALK_SPEED := 1.21                # Mixamo "Walking": 0.81 rig units (1.7 m) every 1.4 s
const MOUTH_AT := Vector3(0.0, 0.7867, 0.0449)   # his mouth, in the rig's space
# the cigar in his left hand: its mouth end at his lips on the deepest drag of the clip, the lit
# end out from his face (measured in Blender on that frame, kept in the hand's rest frame)
# the cigar in his right hand: its mouth end at his lips on the drag of Mixamo's "Smoking" (frame
# 252), the lit end out from his face (measured in Blender, in the hand's rest frame, rig units)
const CIGAR_HAND := Transform3D(Basis(Vector3(-0.4802, -0.2068, 0.8524), Vector3(-0.7923, 0.5193, -0.3203),
	Vector3(-0.3764, -0.8292, -0.4132)), Vector3(-0.4531, 0.6908, -0.0310))
const CIGAR_LEN := 0.07                 # 15 cm (rig units)
const CIGAR_R := 0.0045                 # 2 cm thick: a cigar you can see from the porch
const SMOKE_SHADER := preload("res://resources/shaders/toon_smoke.gdshader")
## idle_smoke (Mixamo "Smoking", 18 s): the hand at his mouth in these windows (seconds); the
## smoke comes out just after each
const DRAGS := [[3.5, 4.1], [8.1, 8.7]]
const TURN_RATE := 2.6                  # rad/s at most, turning while he walks
const TURN_CLIP := 31.0 / 30.0          # Mixamo "Right Turn": 95 degrees in about a second
const TURN_CLIP_DEG := 95.6
const SMOKE_FROM := 7.3                 # idle_smoke, smoking on: ONLY the hand at his mouth (the drag); the clip's
                                        # gestures before and after it are never played: the arm comes up
                                        # from his side and goes back down by a long cross-fade
const SMOKE_TO := 8.0    # (re-measured 7/12/2026 frame by frame: the hand is at his mouth 7.3-8.0;
                        # 6.0-7.25 both hands are at his face, lighting it)
const SMOKE_REPS := 1
const SMOKE_SPEED := 0.3                 # a long, slow drag (about 2.3 s at his lips)
                                        # same pose: no jump); the start of the clip is him lighting it
const DROP_AT := 11.25                  # idle_smoke: the arm out to the side, the butt let go...
const STEP_ON := 12.7                   # ...and here his right boot comes down on it
# where that boot lands (Mixamo "Smoking", frame 378: the right toe at (-0.16, 0, 0.18) in the rig),
# in his own space: the butt falls there, so he steps right on it
const BUTT_AT := Vector3(-0.33, 0.012, 0.34)
const STEP_TIME := 0.7                  # half a walk cycle

var anim: AnimationPlayer
var skel: Skeleton3D
var steps: Callable                     # called on each footfall
var gun: Node3D
var look_target: Variant = null      # (his clips look where they look; kept for the menu's calls)

var walk_speed := WALK_SPEED           # (slower for a slow walk; the clip slows with it)
var _goal: Variant = null
var _turning := false
var _acting := ""                       # a one-shot clip playing (nothing interrupts it)
var _turn_from := 0.0
var _turn_t := 0.0
var _turn_dur := 1.0
var _butt: Node3D                       # the one he threw, on the ground
var _step_t2 := 0.0
var _rest_switch := 10.0                # standing about: now one idle, now the other
## The menu: he never puts the cigar out. He smokes, stands a few seconds with it still lit in his
## hand, and smokes again (the smoke clip is cut before the part where he drops it and steps on it).
var smoke_forever := false
## (7/12/2026: the smoking is out, the user gave up on that clip. He just stands, idle2 on a
## loop: arms loose, no cigar.)
const NO_SMOKE := true
## Standing about (NO_SMOKE): ONE frame of idle2, held (idle_hold: the frame where his hips are
## most centred), and ForasteroLive on top: breathing, his weight now on one leg now the other,
## the head never quite still. (9/12: idle2 looped, even slowed, swung him from side to side like
## a pendulum: "no se ve natural".)
const BREATH_FROM := 0.2
const BREATH_TO := 0.55
const BREATH_SPEED := 0.12
const IDLE_SPEED := 0.4
var _settling := false
var _model: Node3D
var _live: ForasteroLive
var _breath_t := 0.0
var _breathe_left := 20.0
var _prev_t := 0.0
var _smoke_rep := 0
var _smoke_hold := 0.0     # smoking on: seconds left standing with the cigar down before the next drag
var _yaw := 0.0
var _yaw_to := 0.0
var _cigar: Node3D
var TIP := Vector3.ZERO                 # the lit end, in the cigar's own space
var _cigar_home: Transform3D
var _cigar_att: BoneAttachment3D
var _ember: OmniLight3D
var _coal: MeshInstance3D
var _coal_mat: StandardMaterial3D
var _smoke: CPUParticles3D
var _puff: CPUParticles3D
var _last_t := 0.0
var _flash: OmniLight3D
var _step_t := 0.0
var _seq := 0


func _ready() -> void:
	var m := MODEL.instantiate() as Node3D
	m.scale = Vector3.ONE * SCALE
	add_child(m)
	_model = m
	# the Tripo material came metallic (1.0): under the lanterns he shone like a chrome toy.
	# Worn cloth and leather instead: shaded as before, only without the metal
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		for i: int in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null:
				mat = mat.duplicate() as StandardMaterial3D
				mat.metallic = 0.0
				mat.roughness = 0.72                 # worn leather and cloth: a soft sheen, no chrome
				mat.metallic_specular = 0.35
				mat.albedo_color = Color(0.85, 0.8, 0.76)
				mi.set_surface_override_material(i, mat)
	skel = m.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	anim = m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip: String in ["idle", "idle2", "walk"]:
		if anim.has_animation(clip):
			anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	for clip: String in ["idle_smoke", "turn", "push", "draw_shoot"]:
		if anim.has_animation(clip):
			anim.get_animation(clip).loop_mode = Animation.LOOP_NONE
	# a twin of the smoking clip: to start the next drag he cross-fades from one copy into the
	# other (a clip cannot fade into itself), so the loop never jumps
	if anim.has_animation("idle_smoke"):
		var src := anim.get_animation("idle_smoke")
		var lib := anim.get_animation_library(anim.find_animation_library(src))
		if lib != null and not lib.has_animation("idle_smoke_b"):
			lib.add_animation("idle_smoke_b", src.duplicate())
		# the rest between smokes: the idle's arms (down at his sides) on the smoking clip's
		# legs and hips, held still where the drag ends: blending from one to the other the
		# feet stay planted (the idle stands differently: the boots slid about)
		# (idle2's arms: hanging loose, the cigar hand a little forward. The plain idle's hand
		# hangs open against his thigh and read as him digging in his pocket)
		var rest_src := "idle2" if anim.has_animation("idle2") else "idle"
		if lib != null and anim.has_animation(rest_src) and not lib.has_animation("idle_rest"):
			var rest := anim.get_animation(rest_src).duplicate() as Animation
			for i: int in range(rest.get_track_count()):
				var path := str(rest.track_get_path(i))
				if not (path.contains("Hips") or path.contains("Leg") or path.contains("Foot") or path.contains("Toe")):
					continue
				var j := src.find_track(rest.track_get_path(i), rest.track_get_type(i))
				if j < 0:
					continue
				var v: Variant = null
				match rest.track_get_type(i):
					Animation.TYPE_POSITION_3D:
						v = src.position_track_interpolate(j, SMOKE_TO)
					Animation.TYPE_ROTATION_3D:
						v = src.rotation_track_interpolate(j, SMOKE_TO)
					Animation.TYPE_SCALE_3D:
						v = src.scale_track_interpolate(j, SMOKE_TO)
				if v == null:
					continue
				for k: int in range(rest.track_get_key_count(i) - 1, -1, -1):
					rest.track_remove_key(i, k)
				rest.track_insert_key(i, 0.0, v)
			rest.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation("idle_rest", rest)
	_make_idle_hold()
	_live = ForasteroLive.new()
	_live.amount = 0.0
	skel.add_child(_live)
	_build_cigar()
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.45)
	_flash.omni_range = 9.0
	_flash.light_energy = 0.0
	add_child(_flash)
	if NO_SMOKE:
		_cigar.visible = false
		_smoke.emitting = false
		_stand(_idle_clip(), 0.0)
	else:
		play("idle_smoke", 0.0)
		if smoke_forever:
			anim.seek(SMOKE_FROM, true)     # already smoking: never seen lighting it
			_last_t = SMOKE_FROM
	anim.animation_finished.connect(_on_clip_done)


## From the rig's space as measured in Blender (Y up, +Z front) to this skeleton's: the export
## may hand the skeleton over Y up or Z up (then the Armature node turns it back).
static func rig_to_skel(sk: Skeleton3D) -> Transform3D:
	var head := -1
	for i: int in range(sk.get_bone_count()):
		if sk.get_bone_name(i).ends_with("Head"):
			head = i
	if head < 0 or sk.get_bone_global_rest(head).origin.y > 0.4:
		return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO)


func _bone(suffix: String) -> int:
	for i: int in range(skel.get_bone_count()):
		var n := skel.get_bone_name(i)
		if n == suffix or n.ends_with(":" + suffix) or n.ends_with("_" + suffix):
			return i
	return -1


func _build_cigar() -> void:
	var hand := _bone("RightHand")
	_cigar_att = BoneAttachment3D.new()
	_cigar_att.bone_idx = hand
	skel.add_child(_cigar_att)
	# the cigar runs along +Z: mouth end at the origin, lit end at TIP
	_cigar = Node3D.new()
	_cigar_att.add_child(_cigar)
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.32, 0.18, 0.09)
	leaf.roughness = 0.9
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = CIGAR_R * 0.92
	cm.bottom_radius = CIGAR_R
	cm.height = CIGAR_LEN * 0.94
	cm.radial_segments = 8
	cm.rings = 1
	body.mesh = cm
	body.material_override = leaf
	body.rotation.x = PI * 0.5               # the cylinder's Y onto +Z
	body.position = Vector3(0, 0, CIGAR_LEN * 0.47)
	_cigar.add_child(body)
	var ash := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = CIGAR_R * 0.85
	am.bottom_radius = CIGAR_R * 0.9
	am.height = CIGAR_LEN * 0.08
	am.radial_segments = 8
	am.rings = 1
	ash.mesh = am
	var asm := StandardMaterial3D.new()
	asm.albedo_color = Color(0.45, 0.43, 0.41)
	ash.material_override = asm
	ash.rotation.x = PI * 0.5
	ash.position = Vector3(0, 0, CIGAR_LEN * 0.97)
	_cigar.add_child(ash)
	var to_skel := rig_to_skel(skel)
	_cigar_home = skel.get_bone_global_rest(hand).affine_inverse() * to_skel * CIGAR_HAND
	TIP = Vector3(0, 0, CIGAR_LEN * 1.01)
	_cigar.transform = _cigar_home
	# the smoke he lets out after each drag, from his mouth
	var head := _bone("Head")
	var mouth := BoneAttachment3D.new()
	mouth.bone_idx = head
	skel.add_child(mouth)
	_puff = CPUParticles3D.new()
	_puff.transform = skel.get_bone_global_rest(head).affine_inverse() * to_skel * Transform3D(Basis(), MOUTH_AT + Vector3(0, -0.005, 0.02))
	_puff.one_shot = true
	_puff.emitting = false
	_puff.amount = 12
	_puff.lifetime = 2.4
	_puff.explosiveness = 0.25
	_puff.local_coords = false
	mouth.add_child(_puff)
	var tip := TIP
	_ember = OmniLight3D.new()
	_ember.light_color = Color(1.0, 0.45, 0.15)
	_ember.omni_range = 0.25
	_ember.light_energy = 0.6
	_ember.position = tip
	_cigar.add_child(_ember)
	_coal = MeshInstance3D.new()
	var cs := CylinderMesh.new()             # the lit end: a ring of coal round the ash
	cs.top_radius = CIGAR_R * 0.95
	cs.bottom_radius = CIGAR_R * 0.95
	cs.height = CIGAR_LEN * 0.03
	cs.radial_segments = 8
	cs.rings = 1
	_coal.mesh = cs
	_coal_mat = StandardMaterial3D.new()
	_coal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coal_mat.albedo_color = Color(1.0, 0.45, 0.1)
	_coal.material_override = _coal_mat
	_coal.rotation.x = PI * 0.5
	_coal.position = Vector3(0, 0, CIGAR_LEN * 0.925)
	_coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cigar.add_child(_coal)
	_smoke = CPUParticles3D.new()
	_smoke.amount = 7
	_smoke.lifetime = 2.2
	_smoke.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	var sm := ShaderMaterial.new()
	sm.shader = SMOKE_SHADER
	q.material = sm
	_smoke.mesh = q
	_smoke.direction = Vector3(0.2, 1, 0.1)
	_smoke.spread = 15.0
	_smoke.gravity = Vector3(0.03, 0.06, 0)
	_smoke.initial_velocity_min = 0.04
	_smoke.initial_velocity_max = 0.1
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 3.0))
	_smoke.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_smoke.color_ramp = g
	_smoke.position = tip
	_cigar.add_child(_smoke)
	_puff.mesh = q
	_puff.direction = Vector3(0, 0.1, 1)       # out of his mouth, forward (the bone's frame)
	_puff.spread = 18.0
	_puff.gravity = Vector3(0.02, 0.08, 0)
	_puff.initial_velocity_min = 0.25
	_puff.initial_velocity_max = 0.45
	_puff.damping_min = 0.3
	_puff.damping_max = 0.5
	var pc := Curve.new()
	pc.add_point(Vector2(0, 0.6))
	pc.add_point(Vector2(1, 5.0))
	_puff.scale_amount_curve = pc
	var pg := Gradient.new()
	pg.set_color(0, Color(1, 1, 1, 1))
	pg.set_color(1, Color(1, 1, 1, 0))
	_puff.color_ramp = pg


# ------------------------------------------------------------------ what he is told to do
## What he does when he is doing nothing: smoke (while he has one lit) or just stand.
func _rest_clip() -> String:
	if NO_SMOKE:
		return _idle_clip()
	return "idle_smoke" if _cigar.visible else "idle"


## His one way of standing about now: idle2 (arms loose) held on one frame; the plain idle if missing.
func _idle_clip() -> String:
	if anim.has_animation("idle_hold"):
		return "idle_hold"
	return "idle2" if anim.has_animation("idle2") else "idle"


## idle2 frozen on its most centred frame (the hips nearest their average left-right place over
## the clip): a still stance for ForasteroLive to bring alive. A clip of its own so the walk and
## the turn still fade into it as before.
func _make_idle_hold() -> void:
	var src_name := "idle2" if anim.has_animation("idle2") else "idle"
	if not anim.has_animation(src_name):
		return
	var src := anim.get_animation(src_name)
	var lib := anim.get_animation_library(anim.find_animation_library(src))
	if lib == null or lib.has_animation("idle_hold"):
		return
	var hip := -1
	for i: int in range(src.get_track_count()):
		if src.track_get_type(i) == Animation.TYPE_POSITION_3D and str(src.track_get_path(i)).ends_with("Hips"):
			hip = i
	var at := src.length * 0.5
	if hip >= 0:
		var n := 60
		var xs: Array[Vector3] = []
		var mean := Vector3.ZERO
		for k: int in range(n):
			var v: Vector3 = src.position_track_interpolate(hip, src.length * k / n)
			xs.append(v)
			mean += v / n
		var best := INF
		for k: int in range(n):
			var d := Vector2(xs[k].x - mean.x, xs[k].z - mean.z).length()
			if d < best:
				best = d
				at = src.length * k / n
	var hold := src.duplicate() as Animation
	for i: int in range(hold.get_track_count()):
		var v: Variant = null
		match hold.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				v = src.position_track_interpolate(i, at)
			Animation.TYPE_ROTATION_3D:
				v = src.rotation_track_interpolate(i, at)
			Animation.TYPE_SCALE_3D:
				v = src.scale_track_interpolate(i, at)
		if v == null:
			continue
		for k: int in range(hold.track_get_key_count(i) - 1, -1, -1):
			hold.track_remove_key(i, k)
		hold.track_insert_key(i, 0.0, v)
	hold.length = 1.0
	hold.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation("idle_hold", hold)


## A one-shot (the push): it plays through; no turn or rest clip cuts in. Walking may follow it.
func act(clip: String, blend := 0.25) -> void:
	if not anim.has_animation(clip):
		return
	_acting = clip
	_turning = false
	anim.speed_scale = 1.0
	anim.play(clip, blend)
	anim.seek(0.0, true)


func _on_clip_done(clip: StringName) -> void:
	if clip == _acting:
		_acting = ""
	if clip == "idle_smoke":
		# done smoking: he stands a while (one idle or the other); no new one straight away
		_stand(["idle", "idle2"].pick_random(), 0.8)
	if clip == "push":
		play("walk" if _goal != null else _rest_clip(), 0.35)


## The butt leaves his fingers: it tumbles to the ground in front of him and lies there, the
## coal dying out.
func _drop_cigar() -> void:
	if _butt != null:
		_butt.queue_free()
	_butt = _cigar.duplicate() as Node3D
	get_parent().add_child(_butt)
	var from := _cigar.global_transform
	_butt.global_transform = from
	_cigar.visible = false
	_smoke.emitting = false
	var land := global_transform * BUTT_AT
	land.y = global_position.y + 0.012
	var lie := Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5) * Basis().scaled(from.basis.get_scale())
	var start := from.origin
	var arc := func(k: float) -> void:
		if not is_instance_valid(_butt):
			return
		var p := start.lerp(land, k)
		p.y = lerpf(start.y, land.y, k * k) + sin(k * PI) * 0.12
		_butt.global_transform = Transform3D(from.basis.slerp(lie, k), p)
	var tw := create_tween()
	tw.tween_method(arc, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for n: Node in _butt.find_children("*", "CPUParticles3D", true, false):
		(n as CPUParticles3D).emitting = false


## His boot comes down on the butt: the coal goes out, a last thread of smoke.
func _step_on_butt() -> void:
	if _butt == null or not is_instance_valid(_butt):
		return
	for n: Node in _butt.find_children("*", "OmniLight3D", true, false):
		create_tween().tween_property(n, "light_energy", 0.0, 0.25)
	for n: Node in _butt.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var m := mi.material_override as StandardMaterial3D
		if m != null and m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			var dead := m.duplicate() as StandardMaterial3D        # the coal: black
			dead.albedo_color = Color(0.08, 0.07, 0.06)
			mi.material_override = dead
	var last := _puff.duplicate() as CPUParticles3D
	get_parent().add_child(last)
	last.global_position = _butt.global_position + Vector3(0, 0.02, 0)
	last.direction = Vector3(0, 1, 0)
	last.initial_velocity_min = 0.05
	last.initial_velocity_max = 0.12
	last.amount = 6
	last.restart()
	get_tree().create_timer(4.0).timeout.connect(last.queue_free)



func play(clip: String, blend := 0.25) -> void:
	if clip == "idle_smoke" and _smoking():
		return
	if anim.has_animation(clip) and (anim.current_animation != clip or not anim.is_playing()):
		anim.play(clip, blend)
		if clip == "idle_smoke" and smoke_forever:
			# (never from the top: the start of the clip is him lighting it, both hands at his
			# face; with one always lit he comes in at the drag)
			anim.seek(SMOKE_FROM, true)
			_last_t = SMOKE_FROM
			_smoke_hold = 0.0


func _smoking() -> bool:
	return anim.current_animation in ["idle_smoke", "idle_smoke_b"]


## True while he is still turning to where he was told to face.
func is_turning() -> bool:
	return absf(wrapf(_yaw_to - _yaw, -PI, PI)) > 0.06


func place(p: Vector3, yaw_: float) -> void:
	global_position = p
	_yaw = yaw_
	_yaw_to = yaw_
	rotation.y = yaw_
	_goal = null


func face_yaw(y: float) -> void:
	_yaw_to = y


func face_point(p: Vector3) -> void:
	var d := p - global_position
	_yaw_to = atan2(d.x, d.z)


func walk_to(p: Vector3) -> void:
	_goal = p
	_turning = false
	if _acting == "":
		play("walk", 0.45)
	await arrived


func stop() -> void:
	if _goal != null:
		_goal = null
		arrived.emit()


func is_walking() -> bool:
	return _goal != null


## Back as he stands at rest: smoking, nothing in his hands.
func reset() -> void:
	_seq += 1
	_turning = false
	_acting = ""
	walk_speed = WALK_SPEED
	anim.speed_scale = 1.0
	_goal = null
	holster_gun()
	if _butt != null:
		_butt.queue_free()
		_butt = null
	_stand(_idle_clip() if NO_SMOKE else ("idle_smoke" if smoke_forever else ["idle", "idle2", "idle_smoke"].pick_random()), 0.2)


## One of his three ways of standing about: smoking, the plain idle, or leaning back as after a
## smoke (that one a little slower). Each lasts a while; then another, never the same twice.
func _stand(clip: String, blend := 0.8) -> void:
	_rest_switch = randf_range(8.0, 13.0) if smoke_forever else randf_range(9.0, 15.0)
	anim.speed_scale = 0.75 if clip == "idle2" else 1.0
	if NO_SMOKE:
		_cigar.visible = false
		_smoke.emitting = false
		anim.play(clip, blend)
		anim.speed_scale = 1.0 if clip == "idle_hold" else IDLE_SPEED
		_settling = false
		_breathe_left = randf_range(18.0, 24.0)
		_rest_switch = 9999.0
		return
	if clip == "idle_smoke":
		if not (smoke_forever and _cigar.visible):
			light_up()
		else:
			_last_t = 0.0
	elif smoke_forever:
		if not _cigar.visible:
			light_up()       # the same cigar, still lit in his hand
	else:
		_cigar.visible = false
		_smoke.emitting = false
	anim.play(clip, blend)
	if clip == "idle_smoke":
		# (forever: from just before the second drag; the start of the clip is him lighting it)
		anim.seek(SMOKE_FROM if smoke_forever else 0.0, true)
		_smoke_hold = 0.0
		_last_t = anim.current_animation_position


func _next_stand() -> void:
	if NO_SMOKE:
		_rest_switch = 9999.0          # (one idle, looping: nothing to switch to)
		return
	if smoke_forever:
		_stand("idle_smoke", 1.5)      # back to the cigar: the arm comes up as it fades in
		return
	var others := ["idle", "idle2", "idle_smoke"].filter(func(c: String) -> bool: return c != anim.current_animation)
	_stand(others.pick_random())


func has_cigar() -> bool:
	return _cigar.visible


func cigar_tip() -> Vector3:
	return _cigar.global_transform * TIP


## The cigar leaves his mouth: returns where its lit end was (the menu throws a butt from there).
func flick() -> Vector3:
	var at := cigar_tip()
	_cigar.visible = false
	_smoke.emitting = false
	return at


func light_up() -> void:
	_last_t = 0.0
	_step_t2 = 0.0
	_cigar.visible = true
	_cigar.transform = _cigar_home
	_smoke.emitting = true


## The shot at the sky: he crouches, draws with the left hand, aims up and fires.
## Returns when the shot goes off.
func draw_and_fire() -> void:
	var s := _seq
	play("draw_shoot", 0.1)
	await get_tree().create_timer(9.0 / 30.0).timeout
	if s != _seq:
		return
	_show_gun()
	await get_tree().create_timer(16.0 / 30.0).timeout
	if s != _seq:
		return
	_flash.global_position = gun.global_transform * Vector3(0, 0.088, -0.33)
	_flash.light_energy = 8.0


func _show_gun() -> void:
	if gun == null:
		var att := BoneAttachment3D.new()
		att.bone_idx = _bone("LeftHand")
		skel.add_child(att)
		gun = GUN.instantiate() as Node3D
		att.add_child(gun)
		# the grip in the palm, the barrel along the fingers: in the rig's units (1/SCALE of the world)
		gun.scale = Vector3.ONE * (0.75 / (SCALE * 0.01))
		gun.rotation = Vector3(-PI * 0.5, 0, 0)
		gun.position = Vector3(0, 0.03, 0.01) / (SCALE * 0.01)
	gun.visible = true


func holster_gun() -> void:
	if gun != null:
		gun.visible = false


# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if _goal != null:
		var to: Vector3 = (_goal as Vector3) - global_position
		to.y = 0.0
		var d := to.length()
		if d < 0.04:
			global_position = Vector3((_goal as Vector3).x, global_position.y, (_goal as Vector3).z)
			_goal = null
			anim.speed_scale = 1.0
			if _acting == "":
				play(_rest_clip(), 0.5)
			arrived.emit()
		else:
			_yaw_to = atan2(to.x, to.z)
			# he walks into the turn: slower while he is still coming round, so the path curves
			var face := cos(clampf(wrapf(_yaw_to - _yaw, -PI, PI), -PI * 0.5, PI * 0.5))
			global_position += to / d * minf(d, walk_speed * delta * lerpf(0.25, 1.0, face))
			if _acting == "":
				anim.speed_scale = walk_speed / WALK_SPEED
			_step_t += delta
			if _step_t >= STEP_TIME * WALK_SPEED / walk_speed:
				_step_t = 0.0
				if steps.is_valid():
					steps.call()
	# turning. Walking, he steers toward where he goes. Standing, a turn is one movement: Mixamo's
	# turn plays (its steps) and his body comes round with it on the same smooth curve, as long
	# as the angle needs; small corrections just ease round.
	var off := wrapf(_yaw_to - _yaw, -PI, PI)
	if _goal != null:
		# steering while walking: eases in and out, no faster than a man turns
		_yaw += clampf(off * 3.0, -TURN_RATE, TURN_RATE) * delta
	elif _acting != "":
		_yaw = lerp_angle(_yaw, _yaw_to, 1.0 - exp(-delta * 4.0))
	elif _turning:
		_turn_t += delta
		var k := clampf(_turn_t / _turn_dur, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		_yaw = lerp_angle(_turn_from, _yaw_to, k)
		if _turn_t >= _turn_dur:
			_turning = false
			_yaw = _yaw_to
			anim.speed_scale = 1.0
			play(_rest_clip(), 0.6)
	elif absf(off) > 0.35:
		_turning = true
		_turn_from = _yaw
		_turn_t = 0.0
		_turn_dur = clampf(TURN_CLIP * sqrt(absf(rad_to_deg(off)) / TURN_CLIP_DEG), 0.8, 1.5)
		play("turn", 0.5)
		anim.seek(0.0, true)
		anim.speed_scale = TURN_CLIP / _turn_dur
	else:
		_yaw = lerp_angle(_yaw, _yaw_to, 1.0 - exp(-delta * 4.0))
	rotation.y = _yaw
	# standing about: after a while he changes how he stands (the smoke ends on its own)
	if _goal == null and not _turning and _acting == "" and anim.current_animation in ["idle", "idle2", "idle_rest", "idle_hold"]:
		_rest_switch -= delta
		if _rest_switch <= 0.0:
			_next_stand()
	var still := NO_SMOKE and _goal == null and not _turning and _acting == "" and anim.current_animation == _idle_clip()
	if still and anim.current_animation != "idle_hold":
		anim.speed_scale = IDLE_SPEED
	if _live != null:
		# standing still he comes alive (eased in, so the walk settles into it); moving, the
		# clips have him
		_live.amount = move_toward(_live.amount, 1.0 if still else 0.0, delta * (0.7 if still else 3.0))
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, delta * 60.0)
	if _cigar.visible:
		var glow := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.013)
		# the drag: the ember brightens while the hand is at his mouth; then the smoke comes out
		if _smoking():
			var t := anim.current_animation_position
			for w: Array in DRAGS:
				# the drag: the coal flares and lights up the underside of his hat
				var into := smoothstep(float(w[0]) - 0.3, float(w[0]) + 0.2, t) * (1.0 - smoothstep(float(w[1]) - 0.1, float(w[1]) + 0.4, t))
				# (smoking on: only a soft glow; a big flare at his mouth read as him lighting it again)
				glow = maxf(glow, 1.0 + (0.7 if smoke_forever else 3.0) * into)
				if _last_t < float(w[1]) + 0.25 and t >= float(w[1]) + 0.25:
					_puff.restart()
			if smoke_forever and _goal == null and _acting == "" and not _turning:
				# the loop (7/12/2026, as he asked): 1) the hand up to his mouth and the drag,
				# 2) a slow fade into the idle, arms DOWN, resting with the cigar at his side for
				# a few seconds (the idle block below counts them), then the fade back up (_stand)
				anim.speed_scale = SMOKE_SPEED
				if t >= SMOKE_TO:
					_smoke_rep += 1
					if _smoke_rep < SMOKE_REPS:
						# another drag: fade into the twin copy, back at the hand rising
						var other := "idle_smoke_b" if anim.current_animation == "idle_smoke" else "idle_smoke"
						anim.play(other, 0.6)
						anim.seek(SMOKE_FROM, true)
						t = SMOKE_FROM
					else:
						_smoke_rep = 0
						_puff.restart()          # the smoke out, as the hand comes down
						anim.speed_scale = 1.0
						anim.play("idle_rest" if anim.has_animation("idle_rest") else "idle", 1.5)
						_rest_switch = randf_range(4.0, 6.5)
			elif _last_t < DROP_AT and t >= DROP_AT:
				_drop_cigar()
			_last_t = t
		_ember.light_energy = 0.5 * glow
		_ember.omni_range = 0.3 + 0.12 * glow
		_coal_mat.albedo_color = Color(1.0, 0.4, 0.08) * (0.8 + 0.6 * glow)
	# his boot comes down on the butt he threw
	if anim.current_animation == "idle_smoke" and not _cigar.visible:
		var t2 := anim.current_animation_position
		if _step_t2 < STEP_ON and t2 >= STEP_ON:
			_step_on_butt()
		_step_t2 = t2
