extends SkeletonModifier3D

## Small nervous tics on top of the rival's animation: a slow wander of the head
## plus, every few seconds, a short sudden jerk that is held and then let go.
## As a SkeletonModifier3D its changes are applied after the animation each frame
## and never accumulate into the stored pose.

var _time := 0.0
var _tic := Vector3.ZERO
var _vel := Vector3.ZERO
var _target := Vector3.ZERO
var _wait := 3.0
var _hold := 0.0
var _rng := RandomNumberGenerator.new()
## The Devil: no nervous jerks. Slow, small turns of the head, far apart (he has all the time
## in the world).
var calm := false
## Calm too: the head (and the hat on it) hangs on a spring behind what the clip does, so it lags
## the body's moves and overshoots a little before it settles (follow-through: the hat has weight),
## and the chest breathes, slowly.
var _lag := Quaternion.IDENTITY      # the head's global rotation as shown
var _lag_vel := Vector3.ZERO         # its angular velocity (axis * radians per second)
var _lag_ready := false
## While his hand holds his hat (the greeting): no lag and no tics on the head, or the hat would
## slip out from under his fingers. Fades back in afterwards.
var still := false
var _free := 1.0
## His free hand's fingers: a relaxed curl and a slow drumming of their own, each a little out
## of step (the hand moved a lot but the fingers stayed straight). Halved while he holds a card.
var holding := false
var _hold_w := 1.0
## His card hand, when it lies on the table with no cards: the same relaxed, living fingers.
var rest_right := false
var _rest_w := 0.0
const FINGERS := ["index", "middle", "ring", "pinky"]
const LAG_STIFF := 70.0
## Calm: his body goes with his hand (overlap). `reach` is where his left hand is going (world,
## INF = nowhere): the spine turns toward it and leans in when it is far. `look` is what he looks
## at (world, INF = you): the neck and head turn to it. Both ride under-damped springs, the head
## slower than the trunk, so the hand leads, the body follows and the head (and the hat on it)
## arrives last and settles.
var reach := Vector3.INF
var look := Vector3.INF
## Where "looking at you" is (the camera): looking there adds no turn.
var gaze_home := Vector3(0.0, 1.34, 1.5)
var _trunk := Vector2.ZERO       # yaw, lean (radians) as shown
var _trunk_vel := Vector2.ZERO
var _gaze := Vector2.ZERO        # yaw, pitch
var _gaze_vel := Vector2.ZERO
const TRUNK_STIFF := 26.0
const TRUNK_DAMP := 7.5           # under critical (10.2): it swings a little past and comes back
const GAZE_STIFF := 34.0
const GAZE_DAMP := 9.0
const LAG_DAMP := 9.0                # under critical (2*sqrt(70) = 16.7): a small overshoot


func _ready() -> void:
	_rng.randomize()


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_time += delta
	_wait -= delta
	if _hold > 0.0:
		_hold -= delta
		if _hold <= 0.0:
			_target = Vector3.ZERO
	elif _wait <= 0.0:
		_wait = _rng.randf_range(3.0, 8.0) * (2.0 if calm else 1.0)
		_hold = _rng.randf_range(0.5, 1.4) * (2.5 if calm else 1.0)
		_target = Vector3(_rng.randf_range(-0.07, 0.05), _rng.randf_range(-0.1, 0.1), _rng.randf_range(-0.12, 0.12)) * (0.45 if calm else 1.0)
	# critically damped spring: the jerk is quick but never snaps, the release is slow
	var stiffness := (40.0 if _hold > 0.0 else 5.0) * (0.08 if calm else 1.0)
	var damping := 2.0 * sqrt(stiffness)
	_vel += (stiffness * (_target - _tic) - damping * _vel) * delta
	_tic += _vel * delta
	var slow := 0.4 if calm else 1.0
	var wander := Vector3(sin(_time * 0.37 * slow) * 0.015, sin(_time * 0.23 * slow + 1.0) * 0.025, sin(_time * 0.29 * slow + 2.0) * 0.02) * (0.6 if calm else 1.0)
	var t := (_tic + wander) * _free
	_free = move_toward(_free, 0.0 if still else 1.0, delta * (6.0 if still else 1.2))
	if calm:
		_attend(sk, delta)
		_follow_through(sk, delta)
		_fingers(sk, delta)
	for pair: Array in [["head", 0.6], ["neck", 0.4]]:
		var i := sk.find_bone(pair[0])
		if i >= 0:
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion.from_euler(t * float(pair[1])))


func _attend(sk: Skeleton3D, delta: float) -> void:
	var chest := sk.find_bone("chest")
	var head := sk.find_bone("head")
	if chest < 0 or head < 0:
		return
	var to_world := sk.global_transform
	var chest_w := to_world * sk.get_bone_global_pose(chest).origin
	var head_w := to_world * sk.get_bone_global_pose(head).origin
	# the trunk: turned toward the hand's goal, leaning in the farther it is
	var want_trunk := Vector2.ZERO
	if reach != Vector3.INF:
		var d := reach - chest_w
		var flat := Vector2(d.x, d.z).length()
		want_trunk.x = clampf(atan2(d.x, d.z), -0.9, 0.9) * 0.3 * smoothstep(0.06, 0.22, flat)
		want_trunk.y = clampf((flat - 0.3) * 0.55, 0.0, 0.2) + clampf(-d.y - 0.25, 0.0, 0.3) * 0.25
	_trunk_vel += ((want_trunk - _trunk) * TRUNK_STIFF - _trunk_vel * TRUNK_DAMP) * delta
	_trunk += _trunk_vel * delta
	# the gaze: what he looks at, against looking at you
	var want_gaze := Vector2.ZERO
	if look != Vector3.INF:
		var d2 := look - head_w
		# (a point right under his chin has no stable "left or right": the turn fades out there)
		want_gaze = _angles(d2) - _angles(gaze_home - head_w)
		want_gaze.x *= smoothstep(0.08, 0.25, Vector2(d2.x, d2.z).length())
		# a glance down, never a bow: his hat brim must not hide his face
		want_gaze = Vector2(clampf(want_gaze.x, -0.6, 0.6), clampf(want_gaze.y, -0.3, 0.22))
	want_gaze -= Vector2(_trunk.x, _trunk.y * 0.6)     # (the trunk already turned some of it)
	_gaze_vel += ((want_gaze - _gaze) * GAZE_STIFF - _gaze_vel * GAZE_DAMP) * delta
	_gaze += _gaze_vel * delta
	var b := to_world.basis.get_rotation_quaternion()
	for pair: Array in [["spine1", 0.4], ["chest", 0.6]]:
		_turn_bone(sk, sk.find_bone(pair[0]), b, _trunk * float(pair[1]))
	for pair: Array in [["neck", 0.4], ["head", 0.6]]:
		_turn_bone(sk, sk.find_bone(pair[0]), b, _gaze * float(pair[1]))


## Yaw (around up, 0 = facing +Z, toward you) and pitch (+ = down) of a direction.
static func _angles(d: Vector3) -> Vector2:
	return Vector2(atan2(d.x, d.z), atan2(-d.y, Vector2(d.x, d.z).length()))


## Turns a bone in world terms (yaw around up, then a nod/lean around the side axis).
func _turn_bone(sk: Skeleton3D, i: int, world_rot: Quaternion, yaw_pitch: Vector2) -> void:
	if i < 0 or yaw_pitch.length() < 0.0001:
		return
	var qw := Quaternion(Vector3.UP, yaw_pitch.x) * Quaternion(Vector3.RIGHT, yaw_pitch.y)
	var qs := world_rot.inverse() * qw * world_rot          # the same turn in skeleton space
	var parent := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var g := pg * sk.get_bone_pose_rotation(i)
	sk.set_bone_pose_rotation(i, (pg.inverse() * qs * g).normalized())


func _follow_through(sk: Skeleton3D, delta: float) -> void:
	var head := sk.find_bone("head")
	var chest := sk.find_bone("chest")
	if head < 0:
		return
	# breathing: the chest rises and settles, about one breath every four and a half seconds
	if chest >= 0:
		var b := sin(_time * TAU * 0.22) * deg_to_rad(1.2)
		sk.set_bone_pose_rotation(chest, sk.get_bone_pose_rotation(chest) * Quaternion(Vector3.RIGHT, b))
	var parent := sk.get_bone_parent(head)
	var parent_g := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var want := parent_g * sk.get_bone_pose_rotation(head)
	if not _lag_ready:
		_lag = want
		_lag_ready = true
	# a damped spring from the shown rotation to the animated one (in axis-angle)
	var diff := want * _lag.inverse()
	if diff.w < 0.0:
		diff = -diff
	var angle := 2.0 * acos(clampf(diff.w, -1.0, 1.0))
	var axis := Vector3(diff.x, diff.y, diff.z)
	var err := axis.normalized() * angle if axis.length() > 0.00001 else Vector3.ZERO
	_lag_vel += (err * LAG_STIFF - _lag_vel * LAG_DAMP) * delta
	var step := _lag_vel * delta
	if step.length() > 0.00001:
		_lag = (Quaternion(step.normalized(), step.length()) * _lag).normalized()
	# never far behind (a hard snap in a clip must not leave the head twisted)
	if (want * _lag.inverse()).get_angle() > 0.6:
		_lag = want.slerp(_lag, 0.5)
	if _free < 1.0:
		_lag = want.slerp(_lag, _free)
		_lag_vel *= _free
	sk.set_bone_pose_rotation(head, parent_g.inverse() * _lag)


func _fingers(sk: Skeleton3D, delta: float) -> void:
	_hold_w = move_toward(_hold_w, 0.5 if holding else 1.0, delta * 3.0)
	_rest_w = move_toward(_rest_w, 1.0 if rest_right else 0.0, delta * 1.5)
	_curl_hand(sk, "L", _hold_w, 0.0)
	if _rest_w > 0.0:
		_curl_hand(sk, "R", _rest_w, 2.1)


## A hand at ease: the fingers curled a little (the little finger most) and drumming slowly,
## each a little out of step with the next.
func _curl_hand(sk: Skeleton3D, side: String, w: float, phase: float) -> void:
	for f: int in range(FINGERS.size()):
		var curl := deg_to_rad(16.0 + 5.0 * f)
		var beat := sin(_time * 1.6 + f * 0.85 + phase)
		var drum := deg_to_rad(11.0) * maxf(0.0, beat) * (0.55 + 0.45 * sin(_time * 0.37 + f + phase))
		for k: int in range(1, 4):
			var i := sk.find_bone("%s%d.%s" % [FINGERS[f], k, side])
			if i < 0:
				continue
			var a := (curl + drum) * (1.0 if k > 1 else 0.7) * w
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(Vector3.RIGHT, a))
	var th := sk.find_bone("thumb2." + side)
	if th >= 0:
		sk.set_bone_pose_rotation(th, sk.get_bone_pose_rotation(th) * Quaternion(Vector3.RIGHT, deg_to_rad(10.0) * w))
