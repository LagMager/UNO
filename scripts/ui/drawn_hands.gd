class_name DrawnHands
extends RefCounted

## Your hands, drawn (Gemini, assets/ui/hands): one picture per pose, the forearm always coming
## in from the bottom corner on the outside. Shared by the duel (table_stage) and the shop.
## Each pose, measured on the RIGHT hand's picture: where its "grip" is (the point that goes
## where the hand is told to be: the pinch, the fingertip, the palm) and the sleeve's bottom edge
## (carried on down off the screen from there). The left hand is the same picture mirrored.

const DIR := "res://assets/ui/hands/"
## 7/12/2026: every pose drawn as a PAIR (the player's own left and right hands, first person,
## backs toward him, thumbs inward, no fingernails), each side its own drawing: nothing is
## mirrored any more (a mirrored sprite came out as the wrong hand). Cut with
## Idea videojuego/herramientas/recortar_par.py; the nails cleaned with quitar_unas.py.
const POSES := {
	# holding the fan's corner: the user's favourite (the first Gemini pair), its thumbnails
	# patched over with glove leather (parchar_unas.py); anchors as tuned before
	"grip": {"l": ["hand_grip_left.png", Vector2(404, 92), [Vector2(0, 360), Vector2(300, 512)]],
		"r": ["hand_grip_right.png", Vector2(60, 92), [Vector2(164, 512), Vector2(464, 360)]]},
	# thumb and index together (taking a card): the first pinch drawing. It is a LEFT hand (thumb
	# on the right, seen from behind): it was being used as the right one, the hand "al revés".
	# The right is its mirror. Thumbnail patched.
	"pinch": {"l": ["hand_pinch_left.png", Vector2(308, 74), [Vector2(0, 512), Vector2(248, 512)]],
		"r": ["hand_pinch_right.png", Vector2(18, 74), [Vector2(78, 512), Vector2(326, 512)]]},
	# all poses from the first drawings only (one glove style), their nails patched over
	# (parchar_unas.py), each cut as the hand it really is and mirrored for the other one
	"point": {"l": ["hand_point_left.png", Vector2(248, 164), [Vector2(1, 512), Vector2(268, 512)]],
		"r": ["hand_point_right.png", Vector2(97, 164), [Vector2(77, 512), Vector2(344, 512)]]},
	"fist": {"l": ["hand_fist_left.png", Vector2(275, 150), [Vector2(0, 512), Vector2(304, 512)]],
		"r": ["hand_fist_right.png", Vector2(138, 150), [Vector2(109, 512), Vector2(413, 512)]]},
	"open": {"l": ["hand_open_left.png", Vector2(261, 168), [Vector2(0, 512), Vector2(232, 512)]],
		"r": ["hand_open_right.png", Vector2(183, 168), [Vector2(212, 512), Vector2(444, 512)]]},
	"throw": {"l": ["hand_throw_left.png", Vector2(281, 165), [Vector2(1, 512), Vector2(254, 512)]],
		"r": ["hand_throw_right.png", Vector2(136, 165), [Vector2(163, 512), Vector2(416, 512)]]},
	# the objects' poses (9/12, Gemini, the grip pair as reference): a revolver up for the silver
	# bullet, the pocket mirror held up, the horseshoe raised like a shield
	"gun": {"l": ["hand_gun_left.png", Vector2(307, 167), [Vector2(3, 512), Vector2(228, 512)]],
		"r": ["hand_gun_right.png", Vector2(187, 168), [Vector2(266, 512), Vector2(491, 512)]]},
	"mirror": {"l": ["hand_mirror_left.png", Vector2(269, 146), [Vector2(2, 512), Vector2(195, 512)]],
		"r": ["hand_mirror_right.png", Vector2(97, 146), [Vector2(172, 512), Vector2(365, 512)]]},
	"horseshoe": {"l": ["hand_horseshoe_left.png", Vector2(321, 177), [Vector2(3, 512), Vector2(268, 512)]],
		"r": ["hand_horseshoe_right.png", Vector2(145, 177), [Vector2(199, 512), Vector2(463, 512)]]},
}

## The objects' poses (the ultis), until their Gemini pairs are in POSES: each one borrows a
## drawn pose (a pose in POSES always wins: drop the pair in and it is used).
##  "gun": finger gun, the silver bullet. "mirror": a pocket mirror held up. "horseshoe": a
##  horseshoe held up by its middle.
const STAND_INS := {"gun": "point", "mirror": "open", "horseshoe": "fist"}

static var _tex := {}


static func has_pose(pose: String) -> bool:
	return POSES.has(pose) or STAND_INS.has(pose)


## The picture, the grip and the sleeve's edge for a pose, for this side (mirrored for the left).
static func data(pose: String, side: int) -> Dictionary:
	if not POSES.has(pose):
		pose = STAND_INS.get(pose, "grip")
	var e: Array = POSES[pose]["l" if side < 0 else "r"]
	var key := pose + ("L" if side < 0 else "R")
	if not _tex.has(key):
		_tex[key] = load(DIR + str(e[0]))
	return {"tex": _tex[key], "grip": e[1], "sleeve": e[2]}


## From the picture's pixels to the screen: its grip on `at`, turned (part of the way: a wrist,
## not a stick) so its forearm heads toward the shoulder, `height` screen pixels per 512 of picture.
static func xf(pose: String, side: int, at: Vector2, shoulder: Vector2, height: float, extra_rot := 0.0, scale_mul := 1.0) -> Transform2D:
	var d := data(pose, side)
	var g: Vector2 = d["grip"]
	var sl: Array = d["sleeve"]
	var sleeve_mid: Vector2 = ((sl[0] as Vector2) + (sl[1] as Vector2)) * 0.5
	var native := (sleeve_mid - g).angle()
	var want := (shoulder - at).angle()
	var sc := height / 512.0 * scale_mul
	# turned (almost all the way) so the forearm heads for the shoulder: the sleeve then carries
	# on straight, no kink at the wrist
	var rot := angle_difference(native, want) * 0.85 + extra_rot
	return Transform2D(rot, Vector2(sc, sc), 0.0, at) * Transform2D(0.0, -g)


static func draw_hand(ci: CanvasItem, pose: String, side: int, xform: Transform2D, tint := Color.WHITE) -> void:
	ci.draw_set_transform_matrix(xform)
	ci.draw_texture(data(pose, side)["tex"], Vector2.ZERO, tint)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static var _sleeve_col := {}


## The sleeve's colour where the picture cuts it (so the part drawn on matches it).
static func sleeve_color(pose: String, side: int) -> Color:
	# one coat for every pose: the grip's sleeve (some sprites' cut edges sampled a light grey,
	# which drew a grey block under the raised hands)
	pose = "grip"
	var key := pose + str(side)
	if not _sleeve_col.has(key):
		# (sampled and then darkened to the coat's shadow: the flat strip has no folds or ink,
		# so at the sprite's own value it read as a pale grey block)
		_sleeve_col[key] = _sample_sleeve(pose, side).darkened(0.45)
	return _sleeve_col[key]


static func _sample_sleeve(pose: String, side: int) -> Color:
	var key := "raw" + pose + str(side)
	if not _sleeve_col.has(key):
		var d := data(pose, side)
		var img := (d["tex"] as Texture2D).get_image()
		var sl: Array = d["sleeve"]
		var col := Color(0.2, 0.15, 0.11)
		if img != null:
			if img.is_compressed():
				img.decompress()
			var acc := Color(0, 0, 0, 0)
			var n := 0
			for k: int in range(1, 8):
				var p: Vector2 = (sl[0] as Vector2).lerp(sl[1] as Vector2, k / 8.0) + Vector2(0, -14)
				var px := img.get_pixel(clampi(int(p.x), 0, img.get_width() - 1), clampi(int(p.y), 0, img.get_height() - 1))
				if px.a > 0.5:
					acc += px
					n += 1
			if n > 0:
				col = Color(acc.r / n, acc.g / n, acc.b / n)
		_sleeve_col[key] = col
	return _sleeve_col[key]


## The sleeve: from the picture's cut edge on down, off the screen, straight along the drawn
## forearm, in its colour, with the ink line down both sides.
static func draw_sleeve(ci: CanvasItem, pose: String, side: int, xform: Transform2D, _toward: Vector2, length: float, _col: Color) -> void:
	var d := data(pose, side)
	var sl: Array = d["sleeve"]
	var g: Vector2 = d["grip"]
	var a: Vector2 = xform * (sl[0] as Vector2)
	var b: Vector2 = xform * (sl[1] as Vector2)
	var dir := xform.basis_xform(((sl[0] as Vector2) + (sl[1] as Vector2)) * 0.5 - g).normalized()
	var down := dir * length
	var inset := xform.basis_xform(Vector2(0, -8))      # a hair inside the picture: no seam
	var col := sleeve_color(pose, side)
	ci.draw_colored_polygon(PackedVector2Array([a + inset, b + inset, b + down, a + down]), col)
	var ink := Color(0.06, 0.04, 0.03)
	var w := maxf(xform.get_scale().x * 9.0, 2.0)
	ci.draw_line(a + inset, a + down, ink, w, true)
	ci.draw_line(b + inset, b + down, ink, w, true)
