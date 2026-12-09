extends SkeletonModifier3D

## The Devil's card hand when he has no cards left: instead of holding up an empty fan,
## his right arm eases down until the hand lies open on the table (the pose of the
## "rest_r" clip, baked in diablo_v2_duelo.blend). `want` 0: whatever the clip does (the
## fan); 1: at rest. Applied after the animation, like rival_tics.gd.

var want := 0.0
## How fast the hand leaves the table to take cards up (per second; the greet needs it quick, the
## hand swung through the table on its way to the hat). Picking up a hand: a real lift, not a snap.
var lift_rate := 1.6
var _w := 1.0   # he sits down with his hands on the table (no cards yet)
var _pose := {}   # bone index -> rotation in the rest pose


func setup(rest: Animation, sk: Skeleton3D) -> void:
	_pose.clear()
	for t: int in range(rest.get_track_count()):
		if rest.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := str(rest.track_get_path(t).get_concatenated_subnames())
		if not bone.ends_with(".R") or bone.begins_with("shoulder"):
			continue
		var i := sk.find_bone(bone)
		if i >= 0:
			_pose[i] = rest.rotation_track_interpolate(t, 0.3)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _pose.is_empty():
		return
	# slow, like putting something down (and a little quicker picking the cards up)
	# (letting go of the rest is quick: blended bone by bone over a second, the hand swung down
	# through the table on its way to the hat)
	_w = move_toward(_w, want, delta * (lift_rate if want < _w else 1.0))
	if _w <= 0.0:
		return
	var s := _w * _w * (3.0 - 2.0 * _w)
	for i: int in _pose:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(_pose[i], s))
