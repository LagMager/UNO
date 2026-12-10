class_name ForasteroLive
extends SkeletonModifier3D

## The stranger standing about in the menu, alive on top of ONE held frame of his idle (9/12:
## the idle clip looped swung him from side to side, "no se ve natural"):
## - breathing: the chest rises and opens, the shoulders with it, out a little longer than in;
## - his weight: it rests on one leg, and every so often he shifts it to the other, slowly,
##   the hips one way, the chest and head a little the other (they keep him upright);
## - his head never quite still: small, slow, uneven drifts (two rhythms that never line up).
## Never accumulates into the pose: each frame starts from the held frame.
## Axes are the rig's (Y up, +Z his front, +X his left), turned into the skeleton's space.

## 0..1: how much of this is on (off while he walks, turns or acts).
var amount := 1.0

var _rng := RandomNumberGenerator.new()
var _to_skel := Basis.IDENTITY
var _bones := {}
var _time := 0.0
var _weight := 0.0          # -1 on his right leg .. 1 on his left
var _weight_from := 0.0
var _weight_to := 0.0
var _shift_t := 1.0         # 0..1 through a shift (1: settled)
var _shift_wait := 6.0


func _ready() -> void:
	_rng.randomize()
	_weight = _rng.randf_range(-0.6, 0.6)
	_weight_to = _weight
	_time = _rng.randf_range(0.0, 10.0)


func _bone(suffix: String) -> int:
	if not _bones.has(suffix):
		var sk := get_skeleton()
		_bones[suffix] = -1
		for i: int in range(sk.get_bone_count()):
			if sk.get_bone_name(i).ends_with("_" + suffix) or sk.get_bone_name(i) == suffix or sk.get_bone_name(i).ends_with(":" + suffix):
				_bones[suffix] = i
				break
		_to_skel = Forastero.rig_to_skel(sk).basis
	return _bones[suffix]


func _turn(sk: Skeleton3D, suffix: String, rig_axis: Vector3, angle: float) -> void:
	var i := _bone(suffix)
	if i < 0 or absf(angle) < 0.00005:
		return
	var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	var axis := (_to_skel * rig_axis).normalized()
	var local := g.inverse() * Quaternion(axis, angle) * g
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * local)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or amount <= 0.001:
		return
	var dt := get_process_delta_time() if is_inside_tree() else 0.016
	_time += dt
	# the weight: rests, then now and then a slow shift onto the other leg (eased in and out)
	if _shift_t < 1.0:
		_shift_t = minf(_shift_t + dt / 2.2, 1.0)
		var e := _shift_t * _shift_t * (3.0 - 2.0 * _shift_t)
		_weight = lerpf(_weight_from, _weight_to, e)
	else:
		_shift_wait -= dt
		if _shift_wait <= 0.0:
			_shift_wait = _rng.randf_range(7.0, 14.0)
			_weight_from = _weight
			# mostly to the other side, never all the way; sometimes only a small resettle
			var side := -signf(_weight) if absf(_weight) > 0.15 else (1.0 if _rng.randf() < 0.5 else -1.0)
			_weight_to = side * _rng.randf_range(0.35, 0.8) if _rng.randf() < 0.75 else _weight * 0.6
			_shift_t = 0.0
	var a := amount
	# breathing: ~4.6 s, in on a smooth curve, out a little longer (a softened sine)
	var ph := fmod(_time / 4.6, 1.0)
	var b := sin(PI * pow(ph, 0.8))      # 0 -> 1 -> 0, the peak a bit early
	_turn(sk, "Spine1", Vector3(1, 0, 0), -0.018 * b * a)
	_turn(sk, "Spine2", Vector3(1, 0, 0), -0.022 * b * a)
	_turn(sk, "LeftShoulder", Vector3(0, 0, 1), -0.03 * b * a)
	_turn(sk, "RightShoulder", Vector3(0, 0, 1), 0.03 * b * a)
	_turn(sk, "Neck", Vector3(1, 0, 0), 0.012 * b * a)
	# the weight on one leg: the hips drop to that side, the chest and head lean back over
	var w := _weight * a
	_turn(sk, "Hips", Vector3(0, 0, 1), 0.035 * w)
	_turn(sk, "Hips", Vector3(0, 1, 0), 0.03 * w)
	_turn(sk, "Spine", Vector3(0, 0, 1), -0.022 * w)
	_turn(sk, "Spine2", Vector3(0, 0, 1), -0.014 * w)
	_turn(sk, "LeftUpLeg", Vector3(0, 0, 1), -0.035 * w)
	_turn(sk, "RightUpLeg", Vector3(0, 0, 1), -0.035 * w)
	_turn(sk, "LeftLeg", Vector3(1, 0, 0), 0.05 * maxf(-w, 0.0))      # the free knee bends a little
	_turn(sk, "RightLeg", Vector3(1, 0, 0), 0.05 * maxf(w, 0.0))
	# the head: small slow drifts, two rhythms that never line up
	var yaw := (sin(_time * 0.37) * 0.6 + sin(_time * 0.23 + 1.3) * 0.4) * 0.05
	var pitch := (sin(_time * 0.29 + 2.1) * 0.5 + sin(_time * 0.17) * 0.5) * 0.025
	_turn(sk, "Head", Vector3(0, 1, 0), yaw * a)
	_turn(sk, "Head", Vector3(1, 0, 0), pitch * a)
	_turn(sk, "Head", Vector3(0, 0, 1), -0.02 * w)
