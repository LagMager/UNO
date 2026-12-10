class_name DevilLive
extends SkeletonModifier3D

## The Devil's live layer, on top of his baked Mixamo clips (um_devil.glb), like the
## shopkeeper's (shopkeeper_face.gd): never accumulates into the animated pose.
## - while he waits: slow deep breaths, his head tips from one side to the other now and then,
##   and his index taps the felt, twice, slowly;
## - `amused` 0..1 (set when you come in): his head cocks, his hand says "come here", slowly,
##   and his shoulders rise and fall with a laugh that makes no sound.
## Axes are the rig's (Y up, +Z his front, +X his left), turned into the skeleton's space.

var amused := 0.0

var _rng := RandomNumberGenerator.new()
var _to_skel := Basis.IDENTITY
var _bones := {}
var _time := 0.0
var _drum_wait := 2.0
var _drum_t := -1.0
var _tilt := 0.0
var _tilt_to := 0.0
var _tilt_wait := 3.0
var _amused_now := 0.0


func _ready() -> void:
	_rng.randomize()


func _bone(suffix: String) -> int:
	if not _bones.has(suffix):
		var sk := get_skeleton()
		_bones[suffix] = -1
		for i: int in range(sk.get_bone_count()):
			if sk.get_bone_name(i).ends_with("_" + suffix) or sk.get_bone_name(i) == suffix:
				_bones[suffix] = i
				break
		_to_skel = Forastero.rig_to_skel(sk).basis
	return _bones[suffix]


## Turn a bone about an axis of the rig (as he stands: X his left, Y up, Z his front).
func _turn(sk: Skeleton3D, suffix: String, rig_axis: Vector3, angle: float) -> void:
	var i := _bone(suffix)
	if i < 0 or absf(angle) < 0.0001:
		return
	# the bone's posed global frame, so the turn is about the axis as it stands now
	var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	var axis := (_to_skel * rig_axis).normalized()
	var local := g.inverse() * Quaternion(axis, angle) * g
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * local)


## Turn a bone about an axis given in the skeleton's space (e.g. a line through two joints).
func _turn_skel(sk: Skeleton3D, suffix: String, axis: Vector3, angle: float) -> void:
	var i := _bone(suffix)
	if i < 0 or absf(angle) < 0.0001 or axis.length() < 0.0001:
		return
	var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	var local := g.inverse() * Quaternion(axis.normalized(), angle) * g
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * local)


func _pos(sk: Skeleton3D, suffix: String) -> Vector3:
	var i := _bone(suffix)
	return sk.get_bone_global_pose(i).origin if i >= 0 else Vector3.ZERO


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or delta <= 0.0:
		return
	delta = minf(delta, 0.05)
	_time += delta
	_amused_now = move_toward(_amused_now, amused, delta * 0.8)
	# the head: tips slowly from one side to the other now and then; cocked when you come in
	_tilt_wait -= delta
	if _tilt_wait <= 0.0:
		_tilt_wait = _rng.randf_range(3.5, 6.0)
		_tilt_to = _rng.randf_range(-0.14, 0.14) if _rng.randf() < 0.7 else 0.0
	var want := lerpf(_tilt_to, 0.22, _amused_now)
	_tilt = lerpf(_tilt, want, 1.0 - exp(-delta * 1.8))
	_turn(sk, "Head", Vector3(0, 0, 1), _tilt)
	_turn(sk, "Neck", Vector3(0, 0, 1), _tilt * 0.4)
	# breathing: slow, deep, the shoulders with it
	var breath := sin(_time * 1.3)
	_turn(sk, "Spine2", Vector3(1, 0, 0), -0.025 * breath)
	# the knuckle line of the right hand: a finger or the hand turns about it
	var knuckles := _pos(sk, "RightHandIndex1") - _pos(sk, "RightHandPinky1")
	if _amused_now < 0.05:
		# waiting: one slow tap of the index on the felt now and then
		_drum_wait -= delta
		if _drum_t < 0.0 and _drum_wait <= 0.0:
			_drum_t = 0.0
		if _drum_t >= 0.0:
			_drum_t += delta
			if _drum_t > 1.6:
				_drum_t = -1.0
				_drum_wait = _rng.randf_range(2.5, 5.0)
			else:
				var lift := absf(sin(_drum_t / 1.6 * PI * 2.0))   # up, down; up, down: two slow taps
				_turn_skel(sk, "RightHandIndex1", knuckles, -0.45 * lift)
				_turn_skel(sk, "RightHandIndex2", knuckles, -0.25 * lift)
	else:
		# you came in: "come here", slowly, three times; and a laugh that only moves his shoulders
		var t := _time * 1.1
		var beckon := clampf(sin(t * TAU * 0.5), 0.0, 1.0) * _amused_now
		_turn_skel(sk, "RightHand", knuckles, 0.5 * beckon)
		for f: String in ["RightHandIndex1", "RightHandMiddle1"]:
			_turn_skel(sk, f, knuckles, 0.6 * beckon)
		var laugh := (0.5 + 0.5 * sin(_time * 5.5)) * _amused_now * 0.5
		_turn(sk, "LeftShoulder", Vector3(0, 0, 1), 0.05 * laugh)
		_turn(sk, "RightShoulder", Vector3(0, 0, 1), -0.05 * laugh)
		_turn(sk, "Head", Vector3(1, 0, 0), 0.04 * laugh)
