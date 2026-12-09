extends SkeletonModifier3D

## The Devil's left arm when it handles the deck: a two-bone IK (shoulder, elbow, wrist) that
## takes the hand to a real place on the table (the deck, the edge of its top card) turned a
## real way, and a grip for the fingers. Applied last, over the clip and the tics.
##
## `weight` 0: the clip as it is; 1: the hand exactly at the target. Everything is blended in
## world terms (the wrist's place, the hand's turn, the elbow's side), never bone by bone, so a
## half-weight pose is still a sane arm.
##
## `point` is where `point_mode` puts the target:
##   "pinch": between the thumb tip and the index tip (picking a card up by its edge)
##   "tip": the index fingertip, the finger straight and the rest in a fist (a tap)
##   "palm":  the middle of the palm, a little off it (a deck lying in the hand)

const FINGERS := ["index", "middle", "ring", "pinky"]

var weight := 0.0
var point := Vector3.ZERO           # world
var turn := Basis.IDENTITY          # world: x = y cross z, y = the fingers, z = out of the palm
var point_mode := "palm"
var pole := Vector3(1.0, -0.7, -0.4) # world: the side the elbow goes to (out and down)
var floor_y := -INF                 # world: the elbow is kept above it (the table top)
var grip := 0.0                     # 0..1: the fingers closed round the deck's sides
var thumb_push := 0.0               # 0..1: the thumb sliding the top card off (a pitch)
var tap_curl := 1.15                # with tap_bend: how closed the other fingers are
var tap_bend := -1.0                # >= 0: degrees the index bends at its knuckle on its own (the
                                    # tap: the hand holds still, only the finger moves); the other
                                    # fingers loosely curled

var side := "L"
var _ua := -1
var _fa := -1
var _hd := -1
var _sh := -1


func _bones(sk: Skeleton3D) -> bool:
	if _hd < 0:
		_sh = sk.find_bone("shoulder." + side)
		_ua = sk.find_bone("upper_arm." + side)
		_fa = sk.find_bone("forearm." + side)
		_hd = sk.find_bone("hand." + side)
	return _ua >= 0 and _fa >= 0 and _hd >= 0 and _sh >= 0


## Where a bone sits in the hand's own frame, from the finger joints' local poses (the hand's
## turn and place don't change it).
func _in_hand(sk: Skeleton3D, bone: String) -> Vector3:
	var i := sk.find_bone(bone)
	var xf := Transform3D.IDENTITY
	while i >= 0 and i != _hd:
		xf = sk.get_bone_pose(i) * xf
		i = sk.get_bone_parent(i)
	return xf.origin


## The hand frame's offset of the target point (skeleton units, hand-local).
func local_point(sk: Skeleton3D) -> Vector3:
	if point_mode == "pinch":
		return (_in_hand(sk, "thumb4." + side) + _in_hand(sk, "index4." + side)) * 0.5
	if point_mode == "tip":
		return _in_hand(sk, "index4." + side)
	var palm := _in_hand(sk, "middle1." + side) * 0.62
	return palm + Vector3(0, 0, 0.012)


var _bend_prev := Vector3.ZERO     # the elbow's side last frame (skeleton space): it never jumps


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or weight <= 0.001 or not _bones(sk):
		_bend_prev = Vector3.ZERO
		return
	var w := clampf(weight, 0.0, 1.0)
	_tap_dt = delta
	_grip_fingers(sk, w)
	var to_sk := sk.global_transform.affine_inverse()
	var g_sh := sk.get_bone_global_pose(_sh)
	var g_ua := sk.get_bone_global_pose(_ua)
	var g_fa := sk.get_bone_global_pose(_fa)
	var g_hd := sk.get_bone_global_pose(_hd)
	var a_pos := g_ua.origin
	var b_pos := g_fa.origin
	var c_pos := g_hd.origin
	var la := a_pos.distance_to(b_pos)
	var lb := b_pos.distance_to(c_pos)
	var want_b := (to_sk.basis * turn).orthonormalized()
	var hand_b := Basis()
	var ua_b := Basis()
	var fa_b := Basis()
	# two passes: the second solves the arm again for the hand as the wrist limit left it, so the
	# fingers still reach the target (a clamped hand on the first arm's wrist missed it by cm)
	var bend_start := _bend_prev
	for it: int in range(2):
		_bend_prev = bend_start
		# the hand's turn: from the clip's toward the target's (skeleton space)
		var cur_q := g_hd.basis.orthonormalized().get_rotation_quaternion()
		var hand_q := cur_q.slerp(want_b.get_rotation_quaternion(), w)
		hand_b = Basis(hand_q)
		# the wrist: where it must be for the target point to be where it is asked
		var want_c := to_sk * point - (want_b * local_point(sk))
		var c_new := c_pos.lerp(want_c, w)
		# the elbow's side: the clip's, turned toward the pole
		var reach := c_new - a_pos
		var d := clampf(reach.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
		var dir := reach.normalized()
		var cur_bend := b_pos - a_pos
		cur_bend = (cur_bend - dir * cur_bend.dot(dir))
		var p := (to_sk.basis * pole).normalized()
		p = (p - dir * p.dot(dir))
		var bend := cur_bend.normalized().lerp(p.normalized(), w)
		if bend.length() < 0.001:
			bend = p.normalized()
		bend = bend.normalized()
		# eased from last frame's side (the clip's breathing and the tics move the clip's elbow a
		# little every frame; followed raw, the sleeve and the coat shivered)
		if _bend_prev != Vector3.ZERO:
			var pb := _bend_prev - dir * _bend_prev.dot(dir)
			if pb.length() > 0.001:
				bend = pb.normalized().slerp(bend, 1.0 - exp(-maxf(delta, 0.001) * 9.0)).normalized()
		var x := (la * la - lb * lb + d * d) / (2.0 * d)
		var h := sqrt(maxf(la * la - x * x, 0.0))
		var elbow := a_pos + dir * x + bend * h
		# the elbow off the table: the arm's plane turned round the shoulder-wrist line, the least
		# it takes, until the elbow is above the wood
		# the elbow off the table, solved exactly: the arm's plane turned round the shoulder-wrist
		# line by the least angle that puts the elbow on the wood's level (no stepping: the old 8-degree
		# steps made the elbow and the coat jump)
		var to_w := sk.global_transform
		var centre := a_pos + dir * x
		var side := dir.cross(bend).normalized()
		var y0 := (to_w * centre).y
		var ay := (to_w.basis * (bend * h)).y
		var by := (to_w.basis * (side * h)).y
		if y0 + ay < floor_y:
			var r := sqrt(ay * ay + by * by)
			var phi := atan2(by, ay)
			var th := phi
			if r > 0.0001 and absf((floor_y - y0) / r) <= 1.0:
				var dth := acos(clampf((floor_y - y0) / r, -1.0, 1.0))
				var t1 := wrapf(phi - dth, -PI, PI)
				var t2 := wrapf(phi + dth, -PI, PI)
				th = t1 if absf(t1) < absf(t2) else t2
			bend = (bend * cos(th) + side * sin(th)).normalized()
			elbow = centre + bend * h
		_bend_prev = bend
		var wrist := a_pos + dir * d
		# upper arm: turned the shortest way onto the new line to the elbow
		ua_b = _aim(g_ua.basis.orthonormalized(), (elbow - a_pos).normalized())
		# forearm: likewise, after the upper arm; then twisted halfway toward the hand's roll
		fa_b = _aim(ua_b * (g_ua.basis.orthonormalized().inverse() * g_fa.basis.orthonormalized()), (wrist - elbow).normalized())
		fa_b = _twist_toward(fa_b, hand_b * sk.get_bone_rest(_hd).basis.orthonormalized().inverse(), 0.7)   # (measured off the hand's rest on the forearm: where the forearm would be for that hand)
		# the wrist kept inside what a wrist can do (and look easy doing): whatever the target asks,
		# the hand's bend off the forearm is clamped (Ryu et al.: daily tasks need ~40 deg of flexion /
		# extension and ~20 of radial deviation; past that it reads as a broken wrist), and the roll
		# left over goes into the forearm, which is what really turns (pronation), not the wrist
		if it == 0:
			hand_b = _wrist_limit(sk, fa_b, hand_b)
		else:
			_wrist_limit(sk, fa_b, hand_b)     # (only measured: the hand stays as limited, the arm re-solved for it)
		want_b = hand_b
	# back to local rotations (parent's new global inverse times the new global)
	var ua_local := (g_sh.basis.orthonormalized().inverse() * ua_b).get_rotation_quaternion()
	var fa_local := (ua_b.inverse() * fa_b).get_rotation_quaternion()
	var hd_local := (fa_b.inverse() * hand_b).get_rotation_quaternion()
	sk.set_bone_pose_rotation(_ua, ua_local)
	sk.set_bone_pose_rotation(_fa, fa_local)
	sk.set_bone_pose_rotation(_hd, hd_local)


const WRIST_FLEX := 0.6       # rad (34 deg; 43 read as strained): flexion / extension, about the hand's x
const WRIST_DEV := 0.35       # rad (20 deg): side to side, about the hand's z
const WRIST_TWIST := 0.3      # rad (17 deg): what is left of the roll at the wrist itself
var wrist_deg := 0.0          # (probes) how far the wrist is bent this frame, after the limit
var wrist_asked_deg := 0.0    # ...and how far the target asked


func _wrist_limit(sk: Skeleton3D, fa_b: Basis, hand_b: Basis) -> Basis:
	var rest := sk.get_bone_rest(_hd).basis.orthonormalized().get_rotation_quaternion()
	var rel := (fa_b.inverse() * hand_b).get_rotation_quaternion()
	var dev := rest.inverse() * rel                     # the hand's turn off its rest on the forearm
	# swing (the bend) and twist (the roll about the bone, y)
	var tw := Quaternion(0.0, dev.y, 0.0, dev.w)
	if tw.length() < 0.0001:
		tw = Quaternion.IDENTITY
	tw = tw.normalized()
	var sw := dev * tw.inverse()
	var tw_ang := 2.0 * atan2(tw.y, tw.w)
	tw_ang = wrapf(tw_ang, -PI, PI)
	var sw_axis := Vector3(sw.x, sw.y, sw.z)
	var sw_ang := 2.0 * atan2(sw_axis.length(), sw.w)
	var v := sw_axis.normalized() * wrapf(sw_ang, -PI, PI) if sw_axis.length() > 0.00001 else Vector3.ZERO
	wrist_asked_deg = rad_to_deg(v.length())
	var e := sqrt(pow(v.x / WRIST_FLEX, 2.0) + pow(v.z / WRIST_DEV, 2.0))
	if e > 1.0:
		v /= e
	tw_ang = clampf(tw_ang, -WRIST_TWIST, WRIST_TWIST)
	wrist_deg = rad_to_deg(v.length())
	var sw2 := Quaternion(v.normalized(), v.length()) if v.length() > 0.00001 else Quaternion.IDENTITY
	var dev2 := sw2 * Quaternion(Vector3.UP, tw_ang)
	return fa_b * Basis(rest * dev2)


## `b` turned the shortest way so that its y (down the bone) is `to`.
static func _aim(b: Basis, to: Vector3) -> Basis:
	var from := b.y.normalized()
	var axis := from.cross(to)
	var s := axis.length()
	var c := from.dot(to)
	if s < 0.00001:
		return b
	return Basis(axis / s, atan2(s, c)) * b


## The forearm rolled about its own length part of the way to the hand's roll (the forearm
## turns with the wrist: without it the wrist twists like a wrung cloth).
static func _twist_toward(fa: Basis, hand: Basis, k: float) -> Basis:
	var y := fa.y.normalized()
	var hx := hand.x - y * hand.x.dot(y)
	var fx := fa.x.normalized()
	if hx.length() < 0.001:
		return fa
	hx = hx.normalized()
	var ang := atan2(fx.cross(hx).dot(y), fx.dot(hx))
	return Basis(y, ang * k) * fa


## The fingers set by the hand (the clip's loose fist let go entirely): almost straight, each
## joint closing by `grip` round the deck's edge; the thumb flat across its top, sliding
## forward when it pushes the top card off.
## The tap's index: the bend shared out over its three phalanges (the knuckle most, the tip
## least), each one following a little behind the one before it (overlapping action: the
## finger curls like a finger, not a stick hinged at the knuckle).
const TAP_SHARE := [0.55, 0.42, 0.3]
const TAP_RATE := [26.0, 19.0, 14.0]       # 1/s: the tip lags the knuckle
var _tap_j := [-1.0, -1.0, -1.0]
var _tap_dt := 0.016


func _tap_joint(k: int) -> float:
	var want: float = tap_bend * TAP_SHARE[k] + 4.0
	if _tap_j[k] < 0.0:
		_tap_j[k] = want
	_tap_j[k] = lerpf(_tap_j[k], want, 1.0 - exp(-_tap_dt * TAP_RATE[k]))
	return _tap_j[k]


func _grip_fingers(sk: Skeleton3D, w: float) -> void:
	if tap_bend < 0.0:
		_tap_j = [-1.0, -1.0, -1.0]
	for f: int in range(FINGERS.size()):
		for k: int in range(1, 4):
			var i := sk.find_bone("%s%d.%s" % [FINGERS[f], k, side])
			if i < 0:
				continue
			var g := grip
			if point_mode == "pinch" and f == 0:
				g = 0.25           # the index stays out, to pinch
			var a := deg_to_rad(4.0 + 3.0 * f + ([20.0, 45.0, 30.0][k - 1] + 6.0 * f) * g)
			if tap_bend >= 0.0:
				a = deg_to_rad(_tap_joint(k - 1)) if f == 0 else deg_to_rad(4.0 + 3.0 * f + ([20.0, 45.0, 30.0][k - 1] + 6.0 * f) * tap_curl)
			elif point_mode == "tip" and f == 0:
				# the tap: the hand flat, the index bent down at the knuckle (the rest of it
				# straight) so its tip meets the wood; the other fingers loose
				a = deg_to_rad([72.0, 8.0, 4.0][k - 1])
			var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
			var now := sk.get_bone_pose_rotation(i)
			sk.set_bone_pose_rotation(i, now.slerp(rest * Quaternion(Vector3.RIGHT, a), w))
	for k: int in range(2, 4):
		var i := sk.find_bone("thumb%d.%s" % [k, side])
		if i < 0:
			continue
		var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
		var a := deg_to_rad(10.0 - 24.0 * thumb_push)
		var now := sk.get_bone_pose_rotation(i)
		sk.set_bone_pose_rotation(i, now.slerp(rest * Quaternion(Vector3.RIGHT, a), w))
