class_name DuelView
extends SubViewportContainer

## The duel as a real 3D scene, seen from the player's chair: one camera, so the
## wall, floor, table, chair, cards and the rival all share the same perspective.
## Rendered live at the window resolution. The rival is a rigged stickman whose
## animations (made in Blender) are blended by the AnimationPlayer, so switching
## from one to another never pops.
## Units are meters. The rival sits at -Z (behind the table), the camera at +Z.

signal rival_event(name: String)

const CardViewScript = preload("res://scripts/game/card_view.gd")
const RIVAL_SCENE := preload("res://assets/models/rival.glb")
## Who sits across the table, by kind (see set_rival).
const RIVALS := {
	"tahur": preload("res://assets/models/rival.glb"),
	"gila": preload("res://assets/models/yorkie.glb"),
	# the Devil (Tripo + Mixamo, his clips carried over from the Gila's; diablo_v2_duelo.blend)
	"diablo": preload("res://assets/models/devil.glb"),
}
const TABLE_SCENE := preload("res://assets/models/table_set.glb")
const WALL_TEX := preload("res://assets/textures/saloon_wall.jpg")
const FLOOR_TEX := preload("res://assets/textures/floor_planks.png")
const OUTLINE := preload("res://resources/shaders/outline.gdshader")

const TABLE_TOP := 0.782
const PILE := Vector3(0.0, TABLE_TOP, 0.3)
const DECK := Vector3(0.27, TABLE_TOP, 0.28)
const CARD_SIZE := Vector2(0.088, 0.124)
const CAMERA_AT := Vector3(0.0, 1.34, 1.5)
const LOOK_AT := Vector3(0.0, 0.84, 0.05)
const BLEND := 0.5     # (longer cross-fades between his clips: no cut transitions)
const PIXEL_SHRINK := 2   # the 3D is rendered at 1/2 of the screen and shown with visible pixels
const WOOD_TEX := preload("res://assets/textures/wood_grain.png")
const FABRIC_TEX := preload("res://assets/textures/fabric_noise.png")
const GRIME_TEX := preload("res://assets/textures/grime.png")
const FIDGETS := ["check", "check", "smoke", "stare", "impatient"]
## Event times (seconds) inside each clip, from the Blender keys at 30 fps.
const EVENTS := {
	"play": {"grab": 6.0 / 30.0, "release": 31.0 / 30.0},
	"draw": {"grab": 11.0 / 30.0, "tuck": 34.0 / 30.0},
	"shoot": {"draw": 14.0 / 30.0, "fire": 30.0 / 30.0, "twirl": 58.0 / 30.0, "twirl_end": 59.0 / 30.0, "holster": 60.0 / 30.0},
	"smoke": {"exhale": 33.0 / 30.0},
	"play_toss": {"grab": 5.0 / 30.0, "release": 16.0 / 30.0},
	"play_place": {"grab": 7.0 / 30.0, "release": 31.0 / 30.0},
}
## The Mixamo rivals' own clips: the hands arrive a few frames later.
const EVENTS_MIXAMO := {
	"play_toss": {"grab": 8.0 / 30.0, "release": 19.0 / 30.0},
	"play_place": {"grab": 10.0 / 30.0, "release": 34.0 / 30.0},
	"draw": {"grab": 14.0 / 30.0, "tuck": 37.0 / 30.0},
	"play_free": {"grab": 17.0 / 30.0, "release": 27.0 / 30.0},
	"play_free_place": {"grab": 17.0 / 30.0, "release": 36.0 / 30.0},
	"shoot": {"draw": 17.0 / 30.0, "fire": 33.0 / 30.0, "twirl": 61.0 / 30.0, "twirl_end": 62.0 / 30.0, "holster": 63.0 / 30.0},
}
const ACTIVE_COLORS := {
	Card.CardColor.RED: Color("#d2402f"),
	Card.CardColor.YELLOW: Color("#e2a83a"),
	Card.CardColor.GREEN: Color("#5aa04a"),
	Card.CardColor.BLUE: Color("#3f78c8"),
}

var viewport: SubViewport
var camera: Camera3D
var _world: Node3D
var _rival: Node3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _fan: Node3D
var _held: Node3D
var _gun: Node3D
var _flash: OmniLight3D
var _pile_root: Node3D
var _deck_root: Node3D
var _ring: MeshInstance3D
var _hand_count := 5
var _current := "idle"
var _clip_time := 0.0
var _fidget_wait := 7.0
var _gun_mode := 0        # 0 hidden, 1 aimed at the player, 2 twirling
var _held_visible := false
var _rng := RandomNumberGenerator.new()
var _toon_cache := {}
var _smoke: GPUParticles3D
var _hat_collider: GPUParticlesCollisionSphere3D
var _ember_local := Transform3D.IDENTITY
# camera director: base framing, an optional focus target blended in, sway and shake
var _focus_w := 0.0
var _focus_pos := CAMERA_AT
var _focus_look := LOOK_AT
var _shake := 0.0
var _time := 0.0
var _eyes: Node3D
var _eye_local := Transform3D.IDENTITY
var _eye_open := 1.0          # 1 normal, <1 squint, >1 wide
var _blink_wait := 2.5
var _grin := 1.0             # 0 closed, 1 normal, >1 wide
## Material name -> color, to dress the same stickman as someone else.
var tint_overrides := {}
## Idle gestures this character picks from.
var fidgets: Array = FIDGETS
var _dt := 0.016
var _hand_vel := Vector3.ZERO
var _last_hand := Vector3.ZERO


func _ready() -> void:
	_noise.frequency = 1.0
	_noise.seed = randi()
	_setup_view()
	_build_environment()
	_build_room()
	_build_table()
	_build_rival()
	_build_smoke()
	_build_cards()


## The pixelated SubViewport every 3D scene of the game is drawn into.
func _setup_view() -> void:
	_rng.randomize()
	stretch = true
	stretch_shrink = PIXEL_SHRINK
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var dither := ShaderMaterial.new()
	dither.shader = preload("res://resources/shaders/pixel_dither.gdshader")
	material = dither
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.own_world_3d = true
	add_child(viewport)
	_world = Node3D.new()
	viewport.add_child(_world)


# ------------------------------------------------------------------ scene
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#070403")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#5a5650")
	env.ambient_light_energy = 0.06
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_bloom = 0.05
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.03
	env.volumetric_fog_albedo = Color("#b8b4ac")
	env.volumetric_fog_anisotropy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)

	camera = Camera3D.new()
	camera.fov = 50.0
	camera.cull_mask = 0xFFFFF & ~HAND_CARDS_LAYER
	_world.add_child(camera)
	camera.look_at_from_position(CAMERA_AT, LOOK_AT)
	# the cards in your hands, rendered on their own by a twin camera into a transparent layer
	# that table_stage puts ABOVE your drawn hands (the fingers go behind the cards they hold)
	cards_viewport = SubViewport.new()
	cards_viewport.transparent_bg = true
	cards_viewport.msaa_3d = Viewport.MSAA_DISABLED
	cards_viewport.world_3d = viewport.find_world_3d()
	cards_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(cards_viewport)
	_cards_cam = Camera3D.new()
	_cards_cam.cull_mask = HAND_CARDS_LAYER
	cards_viewport.add_child(_cards_cam)

	# one hard lamp straight above the table: the table and the rival pop out of the dark
	_build_lamp()
	# a weak top light on the rival: his silhouette reads, the room stays black
	var dealer := SpotLight3D.new()
	dealer.light_color = Color("#ffe2b8")
	dealer.light_energy = 1.1
	dealer.spot_range = 2.4
	dealer.spot_angle = 22.0
	dealer.spot_angle_attenuation = 1.4
	_world.add_child(dealer)
	dealer.look_at_from_position(Vector3(0.0, 2.1, 0.35), Vector3(0.0, 0.95, -0.2))
	var rim := SpotLight3D.new()
	rim.light_color = Color("#9fb2c8")
	rim.light_energy = 1.4
	rim.spot_range = 2.5
	rim.spot_angle = 30.0
	_world.add_child(rim)
	rim.look_at_from_position(Vector3(0.35, 1.7, -1.1), Vector3(0.0, 0.95, -0.2))
	var fill := OmniLight3D.new()
	fill.light_color = Color("#d8c8b0")
	fill.light_energy = 0.35
	fill.omni_range = 2.2
	fill.position = Vector3(0.0, 1.3, 1.2)
	_world.add_child(fill)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ff9a5c")
	sun.light_energy = 0.1
	sun.shadow_enabled = true
	sun.light_volumetric_fog_energy = 2.5
	_world.add_child(sun)
	sun.look_at_from_position(Vector3(2.4, 2.6, -1.6), Vector3(0.0, 0.7, 0.4))

	_flash = OmniLight3D.new()
	_flash.light_color = Color("#ffd27a")
	_flash.light_energy = 0.0
	_flash.omni_range = 2.5
	_world.add_child(_flash)


func _build_room() -> void:
	var wall := MeshInstance3D.new()
	var q := QuadMesh.new()
	var w := 6.4
	q.size = Vector2(w, w * WALL_TEX.get_height() / WALL_TEX.get_width())
	wall.mesh = q
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = WALL_TEX
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.albedo_color = Color(0.2, 0.17, 0.155)  # the room sinks into shadow
	wall.material_override = wm
	wall.position = Vector3(0.0, q.size.y * 0.5, -1.6)
	_world.add_child(wall)

	var floor := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(10, 10)
	floor.mesh = p
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = FLOOR_TEX
	fm.uv1_scale = Vector3(5.2, 5.2, 1)
	fm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	fm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	fm.roughness = 1.0
	floor.material_override = fm
	floor.position = Vector3(0, 0, 3.4)
	_world.add_child(floor)


func _toon(source: Material, outline: float, unshaded_black := false) -> Material:
	var key := [source, outline, unshaded_black]
	if _toon_cache.has(key):
		return _toon_cache[key]
	if source is BaseMaterial3D and source.resource_name == "tx_devil":
		# the Devil: his own shader (the shadow pooling in his face, the grin kept white)
		_devil_mat = ShaderMaterial.new()
		_devil_mat.shader = DEVIL_SHADE
		_devil_mat.set_shader_parameter("albedo_tex", source.albedo_texture)
		# the teeth come from the original (noisy) texture; the colour from the clean bake
		_devil_mat.set_shader_parameter("teeth_tex", DEVIL_TEETH)
		_devil_mat.set_shader_parameter("grime_tex", GRIME_TEX)
		_devil_mat.set_shader_parameter("fabric_tex", FABRIC_TEX)
		if outline > 0.0:
			# a thick ink line measured on screen (his rig's units made a grown hull unreliable)
			var oo := ShaderMaterial.new()
			oo.shader = preload("res://resources/shaders/outline_px.gdshader")
			oo.set_shader_parameter("width", 2.0)
			_devil_mat.next_pass = oo
		_toon_cache[key] = _devil_mat
		return _devil_mat
	var m := StandardMaterial3D.new()
	if source is BaseMaterial3D:
		m.albedo_color = source.albedo_color
		m.albedo_texture = source.albedo_texture
		var n := source.resource_name
		if tint_overrides.has(source.resource_name):
			m.albedo_color = tint_overrides[source.resource_name]
		var tex: Texture2D = null
		var gain := 1.15
		if n.begins_with("tx_"):
			# a model with its own painted texture (made small in Blender): keep it,
			# with hard pixels, a little darker
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.albedo_color = Color(0.82, 0.78, 0.76)
		elif n.begins_with("wood"):
			tex = WOOD_TEX
			gain = 2.1
		elif n.contains("hat"):
			tex = FABRIC_TEX
		elif not n.contains("ink") and not n.contains("ember"):
			tex = GRIME_TEX
		if tex != null:
			m.albedo_texture = tex
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(3.0, 3.0, 3.0)
			var base: Color = tint_overrides.get(source.resource_name, source.albedo_color)
			m.albedo_color = Color(base.r * gain, base.g * gain, base.b * gain)
	if unshaded_black:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color("#141010")
	else:
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.roughness = 1.0
	if outline > 0.0:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("grow", outline)
		m.next_pass = o
	_toon_cache[key] = m
	return m


func _stylize(root: Node, outline: float) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s: int in range(mi.mesh.get_surface_count()):
			var src := mi.get_active_material(s)
			var black := src != null and src.resource_name == "stickman"
			if src != null and src.resource_name.contains("ember"):
				var ember := StandardMaterial3D.new()
				ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				ember.albedo_color = Color("#ff8a3a")
				ember.emission_enabled = true
				ember.emission = Color("#ff6a1a")
				ember.emission_energy_multiplier = 4.0
				mi.set_surface_override_material(s, ember)
				continue
			# the inside of the Gila's mouth (lining with inward normals, teeth, tongue): no
			# outline, or the hull would draw black streaks inside the mouth
			var inner := src != null and src.resource_name in ["mouth_in", "teeth", "tongue"]
			mi.set_surface_override_material(s, _toon(src, 0.0 if black or inner else outline, black))


func _build_table() -> void:
	var t := TABLE_SCENE.instantiate()
	_world.add_child(t)
	_stylize(t, 0.0045)
	_build_chips(t)


var rival_kind := "tahur"
var _mixamo := false     # rigged in Mixamo with our own clips: one-hand plays, own timings
var _fist_reach := 0.11  # wrist to the middle of the closed hand
var _brute_light: SpotLight3D   # his skin is charcoal: a low warm light from the front keeps him readable
var _tail_light: SpotLight3D    # the Gila's tail, beside the chair


## Changes who sits across the table (see RIVALS): "tahur" (the cold card sharp, smokes)
## or one of the Mixamo-rigged rivals.
func set_rival(kind: String) -> void:
	if not RIVALS.has(kind) or kind == rival_kind:
		return
	rival_kind = kind
	_mixamo = kind != "tahur"
	_fist_reach = 0.06
	_gun_scale = 0.8 if kind == "gila" else (0.95 if kind == "diablo" else 0.75)   # Gila: 29 cm; the Devil's hands are huge
	if _rival != null:
		_world.remove_child(_rival)
		_rival.queue_free()
	_build_rival()
	if _brute_light != null:
		_brute_light.queue_free()
		_brute_light = null
	if _mixamo:
		_brute_light = SpotLight3D.new()
		_brute_light.light_color = Color("#ffd2a0")
		_brute_light.light_energy = 1.0 if kind == "gila" else 0.7
		_brute_light.spot_range = 2.6
		_brute_light.spot_angle = 24.0
		_brute_light.spot_angle_attenuation = 1.2
		_world.add_child(_brute_light)
		_brute_light.look_at_from_position(Vector3(0.15, 1.2, 0.9), Vector3(0.0, 1.0, -0.15))
	if _tail_light != null:
		_tail_light.queue_free()
		_tail_light = null
	if kind == "gila":
		# his tail rises beside the chair, out of the front light's cone: a narrow, dim
		# warm light just for it, so its silhouette reads in the dark
		_tail_light = SpotLight3D.new()
		_tail_light.light_color = Color("#ffc890")
		_tail_light.light_energy = 1.4
		_tail_light.spot_range = 2.4
		_tail_light.spot_angle = 17.0
		_tail_light.spot_angle_attenuation = 1.4
		_world.add_child(_tail_light)
		_tail_light.look_at_from_position(Vector3(-0.15, 1.3, 0.55), Vector3(-0.57, 0.78, -0.42))
	_build_lizard_eyes()
	var smokes := kind == "tahur"
	if smokes:
		fidgets = FIDGETS
	elif kind == "diablo":
		# the Devil has all the time in the world: he leans in, stares, cracks his knuckles
		# (no "stare": its hand-to-the-brim goes up past his huge hat, the arm into the sky)
		fidgets = ["lean", "check", "knuckles", "neck", "impatient", "lean"]
	else:
		# the Gila, a predator: long stares, the tail doing the talking
		fidgets = ["tail_curl", "stare", "check", "impatient", "knuckles", "neck", "lean", "tail_curl", "stare"]
	if _smoke != null:
		_smoke.visible = smokes
		_smoke.emitting = smokes


var _tics: SkeletonModifier3D
var _fan_rising := false   # he is calling cards into an empty hand: it lifts off the table for them
var _rest_hand = null   # (devil_rest_hand.gd) the Devil: his card hand rests when he has none


const DEVIL_SHADE := preload("res://resources/shaders/devil_shade.gdshader")
const DEVIL_TEETH := preload("res://assets/models/devil_teeth.png")
var _devil_mat: ShaderMaterial
var _talk_left := 0.0
var _talk := 0.0


## The Devil talks for this long (devil_shade.gdshader `talk`; his grin keeps still now:
## jaw_drop and talk_glow are 0, the hook stays for later).
func talk_for(seconds: float) -> void:
	_talk_left = maxf(_talk_left, seconds)


func _update_devil_talk(delta: float) -> void:
	if _devil_mat == null:
		return
	_talk_left = maxf(_talk_left - delta, 0.0)
	var want := 0.0
	if _talk_left > 0.0:
		# syllables: two out-of-step waves, never quite the same twice
		want = clampf(0.55 + 0.35 * sin(_time * 13.0) + 0.25 * sin(_time * 7.3 + 1.7), 0.0, 1.0)
	_talk = lerpf(_talk, want, 1.0 - exp(-delta * 18.0))
	_devil_mat.set_shader_parameter("talk", _talk)


## The Gila's hands: the Devil's clips were carried over from his, so they hold cards the same way.
func _gila_rig() -> bool:
	return rival_kind == "gila" or rival_kind == "diablo"


func _build_rival() -> void:
	_rival = (RIVALS[rival_kind] as PackedScene).instantiate()
	_world.add_child(_rival)
	# the Devil: a thin outline (a thick one turned his ragged coat into a mess of black lines)
	# the Devil: a thick ink line, so he reads as a drawing in 3D
	_stylize(_rival, 0.005 if rival_kind == "diablo" else 0.006)
	_skeleton = _rival.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _rival.find_children("*", "AnimationPlayer", true, false)[0]
	var idle := _anim.get_animation(_anim_name("idle"))
	idle.loop_mode = Animation.LOOP_LINEAR
	_anim.animation_finished.connect(_on_anim_finished)
	_tics = preload("res://scripts/game/ui/rival_tics.gd").new()
	_tics.set("calm", rival_kind == "diablo")
	_skeleton.add_child(_tics)
	_rest_hand = null
	if rival_kind == "diablo" and _anim.has_animation(_anim_name("rest_r")):
		# with no cards left his card hand lies on the table (devil_rest_hand.gd)
		_rest_hand = preload("res://scripts/game/ui/devil_rest_hand.gd").new()
		_skeleton.add_child(_rest_hand)
		_rest_hand.setup(_anim.get_animation(_anim_name("rest_r")), _skeleton)
		# the tics after it: their finger curl goes on top of the hand laid on the table
		_skeleton.move_child(_tics, -1)
	_arm = null
	_arm_fn = Callable()
	_deck_in_hand = false
	_gun_mode = 0
	_gun_in_hand = false
	_gun_size = GUN_SIZE_TABLE
	if rival_kind == "diablo":
		_gun_mode = 3      # his revolver lies on the table, by his left hand
		# last of all: his left hand on the deck (devil_card_arm.gd), over the clip and the tics
		_arm = preload("res://scripts/game/ui/devil_card_arm.gd").new()
		_skeleton.add_child(_arm)
		_arm.floor_y = TABLE_TOP + 0.06
		# what rides his hands (the cards, the deck) is placed once every modifier has run: the
		# skeleton gives its bones back as the clip left them afterwards, and anything placed
		# from those (in _process) sat where the hand would have been without the IK
		_arm.modification_processed.connect(_after_modifiers)
	_anim.speed_scale = 1.0
	_play("idle", 0.0)


func _anim_name(clip: String) -> String:
	for n: String in _anim.get_animation_list():
		if n == clip or n.ends_with("/" + clip):
			return n
	return clip


func _card_node(face: Texture2D, back: Texture2D) -> Node3D:
	var root := Node3D.new()
	for side: int in [0, 1]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = CARD_SIZE
		mi.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_texture = face if side == 0 else back
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		m.roughness = 1.0
		mi.material_override = m
		if side == 1:
			mi.rotation.y = PI
		mi.position.z = 0.0006 if side == 0 else -0.0006
		root.add_child(mi)
	return root


func _lying(card: Node3D) -> void:
	card.rotation = Vector3(-PI * 0.5, 0.0, 0.0)


func _build_cards() -> void:
	_pile_root = Node3D.new()
	_pile_root.position = PILE
	_world.add_child(_pile_root)
	_deck_root = Node3D.new()
	_deck_root.position = DECK
	_world.add_child(_deck_root)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.1
	torus.outer_radius = 0.108
	_ring.mesh = torus
	_ring.position = PILE + Vector3(0, 0.001, 0)
	_ring.scale = Vector3(1, 0.05, 1)
	_world.add_child(_ring)
	_fan = Node3D.new()
	_world.add_child(_fan)
	_held = _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
	_held.visible = false
	_world.add_child(_held)
	_gun = _make_gun()
	_gun.visible = false
	_world.add_child(_gun)
	set_hand_count(5)


## The revolver (Tripo model, optimized in Blender: modelos_tripo/revolver/). Its origin
## is the middle of the palm on the grip, the barrel runs along -Z and the top is +Y;
## 0.365 m long, sized for the Gila's big hands (others use it at _gun_scale 0.75).
const REVOLVER := preload("res://assets/models/revolver.glb")
const GUN_MUZZLE := Vector3(0.0, 0.088, -0.33)
var _gun_scale := 0.75


func _make_gun() -> Node3D:
	var g := REVOLVER.instantiate() as Node3D
	_stylize(g, 0.003)
	return g


# ------------------------------------------------------------------ per frame
var _speed_target := 1.0
var _speed_wait := 0.0


## table_stage sets it while the rival gathers his first hand.
var dealing := false


func _update_tempo(delta: float) -> void:
	if rival_kind == "diablo":
		# the Devil is never in a hurry: slower than the others, and an even pace (the
		# quick and slow beats made him look mechanical)
		# (while he deals himself his cards he is brisk: a dealer's hands, not a show)
		# (the greeting at its own pace: slowed down, the hat tip dragged)
		var pace := 1.4 if dealing else (1.05 if _current == "greet" else 0.92)
		_anim.speed_scale = lerpf(_anim.speed_scale, pace, 1.0 - exp(-delta * 4.0))
		return
	_speed_wait -= delta
	if _speed_wait <= 0.0:
		_speed_wait = _rng.randf_range(0.12, 0.45)
		var r := _rng.randf()
		if r < 0.16:
			_speed_target = _rng.randf_range(1.25, 1.45)  # a quicker beat
		elif r < 0.28:
			_speed_target = _rng.randf_range(0.5, 0.7)    # slows for a beat
		else:
			_speed_target = _rng.randf_range(0.92, 1.12)
	# eased, so a change of pace never shows up as a stutter
	_anim.speed_scale = lerpf(_anim.speed_scale, _speed_target, 1.0 - exp(-delta * 4.0))


const HAND_CARDS_LAYER := 1 << 10
var cards_viewport: SubViewport
var _cards_cam: Camera3D


static func _to_hand_layer(n: Node) -> void:
	for mi: Node in n.find_children("*", "VisualInstance3D", true, false):
		(mi as VisualInstance3D).layers = HAND_CARDS_LAYER
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = HAND_CARDS_LAYER


func _sync_cards_cam() -> void:
	if _cards_cam == null:
		return
	if cards_viewport.size != viewport.size:
		cards_viewport.size = viewport.size
	_cards_cam.global_transform = camera.global_transform
	_cards_cam.fov = camera.fov
	_cards_cam.near = camera.near
	_cards_cam.far = camera.far


func _process(delta: float) -> void:
	_dt = maxf(delta, 0.0001)
	_update_tempo(delta)
	_clip_time += delta * _anim.speed_scale
	_time += delta
	_update_arm()
	if _arm == null:
		_place_props()
	_apply_stage_hidden()
	_update_camera(delta)
	_update_lamp(delta)
	_update_tower(delta)
	_update_wild(delta)
	_update_fx(delta)
	_update_lizard_eyes(delta)
	_update_devil_talk(delta)
	_update_brimstone(delta)
	_update_deck_hover()
	_update_uno_sign(delta)
	_update_fuse(delta)
	_update_notes3d(delta)
	if _tics != null:
		_tics.set("still", _current == "greet")    # his hand on the hat: the head goes with it exactly
		_tics.set("holding", _held_visible)
		_tics.set("rest_right", _rest_hand != null and _rest_hand.want > 0.5)
	if _rest_hand != null:
		# empty-handed and not busy with a card: the hand goes down to the table
		# (when he calls cards with an empty hand it already rises to meet them: 9/12, it went
		# straight into the grip as the first card arrived)
		_rest_hand.want = 1.0 if _hand_count == 0 and not _held_visible and _current != "greet" and not _fan_rising else 0.0
		_rest_hand.lift_rate = 6.0 if _current == "greet" else 1.6
	if _smoke != null and _smoke.visible:
		var head := _skeleton.find_bone("head")
		var head_xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(head)
		_smoke.global_position = (head_xf * _ember_local).origin
	if _current == "smoke" and not _puffed and _clip_time >= EVENTS["smoke"]["exhale"]:
		_puffed = true
		_puff()
	if _current == "idle" and not dealing and not _deck_in_hand and not _arm_busy and not _gun_in_hand:
		_fidget_wait -= delta
		if _fidget_wait <= 0.0:
			_fidget_wait = _rng.randf_range(5.0, 11.0)
			_play(fidgets[_rng.randi() % fidgets.size()])


func _bone_pos(bone: String) -> Vector3:
	var i := _skeleton.find_bone(bone)
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(i).origin


func _facing_camera(at: Vector3) -> Basis:
	var t := Transform3D.IDENTITY.looking_at(camera.global_position - at, Vector3.UP)
	return t.basis.rotated(t.basis.y, PI)  # card front away from the player: we see its back


## Middle of a closed fist: down the hand bone from the wrist (the brute's hands are big).
func _fist_center(bone: String) -> Vector3:
	var i := _skeleton.find_bone(bone)
	var xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(i)
	return xf.origin + xf.basis.y.normalized() * _fist_reach


func _ev(clip: String, key: String) -> float:
	if _mixamo and EVENTS_MIXAMO.has(clip):
		return EVENTS_MIXAMO[clip][key]
	return EVENTS[clip][key]


## Which hand holds the card being played or drawn ("L" or "R").
var _held_side := "L"


## Where a hand with real fingers pinches a card: between the thumb tip and the index.
## Hands without finger bones fall back to the middle of the fist.
func _pinch(side: String) -> Vector3:
	if _gila_rig():
		# long lizard fingers: the card is held between the very tips (measured in
		# Blender: thumb tip against the index tip, ~1 cm, right on the deck card)
		return (_bone_pos("thumb4." + side) + _bone_pos("index4." + side)) * 0.5
	if _skeleton.find_bone("index2." + side) >= 0:
		return (_bone_pos("thumb3." + side) + _bone_pos("index2." + side)) * 0.5
	return _fist_center("hand." + side)


## Inside a closed hand: between the fingers' middle joints and the thumb.
func _fist_grip(side: String) -> Vector3:
	var fingers := (_bone_pos("index2." + side) + _bone_pos("middle2." + side) + _bone_pos("ring2." + side) + _bone_pos("pinky2." + side)) * 0.25
	return fingers.lerp(_bone_pos("thumb3." + side), 0.35)


func _place_props() -> void:
	# fan of cards in the rival's left hand (screen left): we see the backs
	var fan_at := _bone_pos("hand.R") + Vector3(0, 0, 0.02)
	if _mixamo:
		# the fan comes out of the middle of the fist, its bottom hidden
		# behind the knuckles (so it reads as held, not stuck on)
		fan_at = _fist_center("hand.R") + Vector3(-0.03, 0.035, 0.0)
		if _skeleton.find_bone("index2.R") >= 0:
			# real fingers: the cards sit in the pinch between thumb tip and index,
			# a little behind the fingers so they wrap the bottom edge
			var pinch := _pinch("R")
			fan_at = pinch - (camera.global_position - pinch).normalized() * 0.008 - Vector3.UP * 0.02
		if _gila_rig():
			# (8/11) held in the web between thumb and index: the cards' bottom sits
			# halfway between his thumb tip (his side of the cards) and his curled
			# fingers (our side), so the cards are really pinched between them
			# (gila_probe.py fan_web_at; it used to sit inside the closed fist)
			var web := (_bone_pos("index1.R") + _bone_pos("thumb2.R")) * 0.5
			var fing := (_bone_pos("index2.R") + _bone_pos("index3.R") + _bone_pos("middle2.R")) / 3.0
			var tc := (CAMERA_AT - web).normalized()
			fan_at = web + tc * ((fing + _bone_pos("thumb4.R")) * 0.5 - web).dot(tc)
	# the Mixamo rivals hold the fan tipped out to their side, away from the face
	_fan.global_transform = Transform3D(_facing_camera(fan_at).rotated(Vector3.FORWARD, -0.3 if _mixamo else 0.0), fan_at)
	var n := _fan.get_child_count()
	for i: int in range(n):
		var c := _fan.get_child(i) as Node3D
		var u := 0.0 if n == 1 else float(i) / (n - 1) - 0.5
		c.rotation = Vector3(0, 0, -u * 0.9)
		# the Devil: real size, the same card in the fan, in his fingers and on the pile
		# (a bigger fan made the card shrink as it left his hand)
		c.scale = Vector3.ONE * (1.0 if rival_kind == "diablo" else 0.8)
		# (round the card's own z, the same way it tilts: the cards meet at the bottom, in his
		# fingers, and open at the top; turning them round -z had the fan upside down)
		c.position = Vector3(0, 0, 0.0015 * i).rotated(Vector3.BACK, -u * 0.9) + Vector3(0, CARD_SIZE.y * (0.42 if _mixamo else 0.38) * (1.1 if rival_kind == "diablo" else 1.0), 0).rotated(Vector3.BACK, -u * 0.9)
	var hand := _bone_pos("hand." + _held_side)
	_hand_vel = _hand_vel.lerp((hand - _last_hand) / _dt, 1.0 - exp(-_dt * 14.0))
	_last_hand = hand
	_held.visible = _held_visible
	if _held_visible:
		_held.global_transform = _held_now()
	_gun.visible = _gun_mode != 0
	if _gun_mode == 1:
		var side := _held_side
		if _gila_rig():
			# held for real: fixed in his hand (grip in the hollow of the fingers, index
			# on the trigger, thumb along the frame), so it never slides through the fist.
			# The clip aims the hand; measured in Blender (gila_probe.py)
			_gun.global_transform = _gun_grip(side)
			_flash.position = _gun.global_transform * GUN_MUZZLE
		elif _skeleton.find_bone("index1." + side) >= 0:
			# gripped like a real revolver: the barrel runs along the hand, out past the
			# knuckles, and the butt goes down into the closed fingers. It aims wherever
			# the hand aims (the clip points the hand at the player).
			var wrist := _bone_pos("hand." + side)
			var knuckles := (_bone_pos("index1." + side) + _bone_pos("pinky1." + side)) * 0.5
			var grip := wrist.lerp(knuckles, 0.75)
			# the wrist bends to aim: mostly at the player, a little along the hand
			var fwd := ((knuckles - wrist).normalized() * 0.3 + (camera.global_position - grip).normalized() * 0.7).normalized()
			# the hand is on its edge: the gun's top is the index side, the butt goes
			# down through the closed fingers
			var top := _bone_pos("index1." + side) - _bone_pos("pinky1." + side)
			var up := (top - fwd * top.dot(fwd)).normalized()
			grip += up * 0.03
			_gun.global_transform = Transform3D(Basis.looking_at(fwd, up).scaled(Vector3.ONE * _gun_scale), grip)
		else:
			var aim := Transform3D.IDENTITY.looking_at(camera.global_position - hand, Vector3.UP)
			_gun.global_transform = Transform3D(aim.basis.scaled(Vector3.ONE * _gun_scale), hand)
	elif _gun_mode == 2:
		var span: float = _ev("shoot", "twirl_end") - _ev("shoot", "twirl")
		var u := clampf((_clip_time - _ev("shoot", "twirl")) / span, 0.0, 1.0)
		var spin := (1.0 - pow(1.0 - u, 2.0)) * TAU * 2.0
		var b := Basis(Vector3.UP, PI * 0.5).rotated(Vector3.FORWARD, 0.0) * Basis(Vector3.RIGHT, spin)
		_gun.global_transform = Transform3D(b.scaled(Vector3.ONE * _gun_scale), hand)
	if _gun_mode == 3:
		_gun.global_transform = _gun_held_xf() if _gun_in_hand else _gun_rest_xf()
		_flash.position = _gun.global_transform * GUN_MUZZLE
	elif not (_gun_mode == 1 and _gila_rig()):
		_flash.position = hand + Vector3(0, 0.02, 0.15)


## The Gila's revolver, fixed in his hand. A frame built from the joints only
## (F: wrist to knuckles, S: toward the index, N = F x S), the same math as
## gila_probe.py in Blender; GILA_GUN_GRIP = (along F, along S, along N, pitch, roll).
const GILA_GUN_GRIP := [0.1171, 0.0797, 0.045, 0.0, 12.76]   # refit for _gun_scale 0.8


func _gun_grip(side: String) -> Transform3D:
	var wrist := _bone_pos("hand." + side)
	var i1 := _bone_pos("index1." + side)
	var p1 := _bone_pos("pinky1." + side)
	var f := ((i1 + p1) * 0.5 - wrist).normalized()
	var s := i1 - p1
	s = (s - f * s.dot(f)).normalized()
	var n := f.cross(s)
	var pitch := deg_to_rad(GILA_GUN_GRIP[3])
	var roll := deg_to_rad(GILA_GUN_GRIP[4])
	var fwd := (f * cos(pitch) + n * sin(pitch)).normalized()
	var up := (s - fwd * s.dot(fwd)).normalized().rotated(fwd, roll)
	var o := wrist + f * GILA_GUN_GRIP[0] + s * GILA_GUN_GRIP[1] + n * GILA_GUN_GRIP[2]
	return Transform3D(Basis.looking_at(fwd, up).scaled(Vector3.ONE * _gun_scale), o)


# ------------------------------------------------------------------ the card in the rival's hand
var _held_show := false          # true: he shows you its face
var _held_from := Transform3D()   # where the card was when he took it (fan or deck)
var _held_take := 1.0             # 0..1 from _held_from into his fingers
var _held_tuck := -1.0            # 0..1 from his fingers into the fan (-1: not tucking)


## Pinched between the fingers of his left hand: it sticks out past the fingers,
## follows the forearm and the wrist, and trails the hand a little when it moves.
func _held_pose() -> Transform3D:
	var hand := _bone_pos("hand." + _held_side)
	var along := (hand - _bone_pos("forearm." + _held_side)).normalized()
	var up := along.lerp(Vector3.UP, 0.45).normalized()
	var to_cam := (camera.global_position - hand).normalized()
	var z := to_cam if _held_show else -to_cam
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	var b := Basis(x, y, z)
	# air drag: the top of the card lags behind the hand's motion
	var v := _hand_vel.limit_length(1.5)
	b = b.rotated(x, clampf(-v.y * 0.22 + v.z * 0.12, -0.35, 0.35))
	b = b.rotated(z, clampf(v.x * 0.25, -0.3, 0.3))
	if _mixamo:
		# held up out of the fist: its lower part is inside his fingers
		if rival_kind == "diablo":
			# the Devil: a steady card (along his forearm, facing the camera), in the pinch,
			# without the air drag (the hand's speed is noisy frame to frame and made it
			# shake). The Gila's pinch axis (thumb tip to index tip) swings with his curled
			# fingers and spun the card around while he took it
			# (shown: turned half round about its long axis, so its FACE is what you see)
			var cb := Basis(x, y, z) * Basis(Vector3.UP, PI * _held_turn)
			var standing := Transform3D(cb, _pinch(_held_side) + y * CARD_SIZE.y * 0.42 - to_cam * 0.006)
			if _held_flat <= 0.0:
				return standing
			# held the way a card is dealt: lying along the fingers, face down against them,
			# the near end pinched between the thumb and the index
			var hb := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("hand." + _held_side))).basis.orthonormalized()
			# (along the straight index, out past the finger tips, on the palm's side: pinched
			# between the thumb under it and the index over it)
			var fy := (_bone_pos("index4." + _held_side) - _bone_pos("index1." + _held_side)).normalized().lerp(hb.y, 0.3).normalized()
			var fz := -hb.z            # (its back toward the back of the hand: face down)
			var fx := fy.cross(fz).normalized()
			fz = fx.cross(fy).normalized()
			var lying := Transform3D(Basis(fx, fy, fz), _pinch(_held_side) + fy * CARD_SIZE.y * 0.4 + hb.z * 0.006)
			return standing.interpolate_with(lying, _smooth(_held_flat))
		if _gila_rig():
			# (8/11) the card sits IN the pinch: its plane runs between the thumb tip and
			# the index tip (60 % the pinch axis, 40 % facing the camera so it still
			# reads) and it comes out of the fingers along their direction, the way a
			# pinched card really hangs (it used to stand up facing the camera above the
			# tips whatever the fingers did). Same math as gila_probe.py held().
			var s := _held_side
			var t4 := _bone_pos("thumb4." + s)
			var i4 := _bone_pos("index4." + s)
			var tips := (t4 + i4) * 0.5
			var front := -(camera.global_position - tips).normalized()
			if _held_show:
				front = -front
			var axis := (i4 - t4).normalized()
			if axis.dot(front) < 0.0:
				axis = -axis
			var gz := (axis * 0.6 + front * 0.4).normalized()
			var fdir := (i4 - _bone_pos("index2." + s)).normalized()
			var gy := fdir.lerp(Vector3.UP, 0.3)
			gy = (gy - gz * gy.dot(gz)).normalized()
			var gx := gy.cross(gz).normalized()
			var gb := Basis(gx, gy, gz)
			gb = gb.rotated(gx, clampf(-v.y * 0.15 + v.z * 0.08, -0.2, 0.2))
			return Transform3D(gb, tips + gy * CARD_SIZE.y * 0.38)
		# its bottom edge in the pinch, the rest standing out of the hand
		return Transform3D(b, _pinch(_held_side) + y * CARD_SIZE.y * 0.42 - to_cam * 0.006)
	return Transform3D(b, hand + along * 0.035 + y * CARD_SIZE.y * 0.28 + to_cam * 0.01)


func _held_now() -> Transform3D:
	var xf := _held_pose()
	if _held_take < 1.0:
		if _held_attach:
			# (8/11) stuck to the fingers from the moment they touch it: the card keeps
			# where it was relative to the hand and only settles into the pinch while
			# the hand moves on (it used to slide through the air into the fingers)
			xf = xf * _held_rel.interpolate_with(Transform3D.IDENTITY, _smooth(_held_take))
		else:
			xf = _held_from.interpolate_with(xf, _smooth(_held_take))
	if _placing:
		# laying it down: as the hand comes down the card turns face up and lies flat
		# on the wood under his finger tips (no flight to the pile: it is slid there)
		# (the Devil's hand only reaches the pile at frame 36 of his clip)
		var k := _smooth((_clip_time - 22.0 / 30.0) / (9.0 / 30.0))
		if rival_kind == "diablo":
			k = _smooth((_clip_time - 29.0 / 30.0) / (7.0 / 30.0))
		if k > 0.0:
			var tips := (_bone_pos("thumb4.L") + _bone_pos("index4.L")) * 0.5
			var flat := Transform3D(_place_rest.basis, Vector3(tips.x, TABLE_TOP + 0.004, tips.z))
			xf = xf.interpolate_with(flat, k)
	if _held_tuck >= 0.0 and _fan.get_child_count() > 0:
		var slot := _same_side((_fan.get_child(_fan.get_child_count() - 1) as Node3D).global_transform, xf)
		xf = xf.interpolate_with(slot, _smooth(_held_tuck))
	return xf


static func _smooth(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)


## He takes a card: it slides out of where it was into his fingers.
var _held_attach := false        # the card rides on the fingers from the touch (fingered rigs)
var _held_turn := 0.0            # the Devil: 0..1 his held card turns round to show you its face
var _held_flat := 0.0            # the Devil: 0..1 his held card lies along his fingers (dealt, not shown)
var _held_rel := Transform3D.IDENTITY
var _placing := false            # laying the card flat on the table (play_free_place)
var _place_rest := Transform3D.IDENTITY


## The cards in his fan and on the deck have a back on both sides: of the two ways to hold
## one, the nearer to how `to` is turned (or the card would spin half a turn and flash its face).
static func _same_side(xf: Transform3D, to: Transform3D) -> Transform3D:
	if xf.basis.z.dot(to.basis.z) < 0.0:
		xf.basis = xf.basis * Basis(Vector3.UP, PI)
	return xf


func _take_card(from: Transform3D, face: Texture2D, reveal: bool, dur: float) -> void:
	var hp := _held_pose_post if _arm != null else _held_pose()
	from = _same_side(from, hp)
	_held_from = from
	_held_show = reveal
	_set_held_face(face)
	_held_attach = _gila_rig()
	if _held_attach:
		_held_rel = hp.affine_inverse() * from
		dur = maxf(dur, 0.34)
	_held_take = 0.0
	_held_tuck = -1.0
	_held_visible = true
	_held.global_transform = from
	var t := create_tween()
	t.tween_property(self, "_held_take", 1.0, dur)


# ------------------------------------------------------------------ cards on the table
var _pile_pose := {}   # card instance id -> [yaw, offset]: each card keeps how it fell


func _pile_local(card: Card, slot: int) -> Transform3D:
	var id := card.get_instance_id()
	if not _pile_pose.has(id):
		_pile_pose[id] = [_rng.randf_range(-0.42, 0.42), Vector2(_rng.randf_range(-0.012, 0.012), _rng.randf_range(-0.01, 0.01))]
	var pose: Array = _pile_pose[id]
	var off: Vector2 = pose[1]
	var b := Basis(Vector3.UP, pose[0]) * Basis(Vector3.RIGHT, -PI * 0.5)
	return Transform3D(b, Vector3(off.x, 0.002 + slot * 0.0015, off.y))


## Exactly where a card that lands now will rest on the pile.
func pile_landing(card: Card) -> Transform3D:
	var slot := mini(_pile_root.get_child_count(), 2)
	return Transform3D(Basis.IDENTITY, PILE) * _pile_local(card, slot)


## Slides a card that lies on the table onto the pile, flat on the wood: pushed, it
## starts quick and drags to a stop (no flight).
func _slide_to_pile(node: Node3D, card: Card, start: Transform3D) -> void:
	var rest := pile_landing(card)
	var p0 := Vector3(start.origin.x, TABLE_TOP + 0.004, start.origin.z)
	var q0 := start.basis.orthonormalized().get_rotation_quaternion()
	var q1 := rest.basis.get_rotation_quaternion()
	var s0 := start.basis.get_scale()
	var dur := clampf(p0.distance_to(rest.origin) * 2.2, 0.14, 0.4)
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		var e := 1.0 - pow(1.0 - u, 2.6)   # pushed, then friction
		var p := p0.lerp(rest.origin, e)
		p.y = lerpf(p0.y, rest.origin.y, e)
		var b := Basis(q0.slerp(q1, e)).scaled_local(s0.lerp(Vector3.ONE, e))
		node.global_transform = Transform3D(b, p), 0.0, 1.0, dur)
	await t.finished
	_rest_on_pile(node, card)
	land_fx(card)


## The card that just landed stays on the pile as it fell (until the table redraws the pile):
## freed on touchdown, the card under it showed through for a moment, so a color card seemed to
## turn into the Wild beneath it while his hand finished the gesture.
func _rest_on_pile(node: Node3D, card: Card) -> void:
	var local := _pile_local(card, mini(_pile_root.get_child_count(), 2))
	node.get_parent().remove_child(node)
	_pile_root.add_child(node)
	node.transform = local


## Flies a card from where it is to its place on the pile: it leaves with the
## speed of the hand that let it go, flips over in the air, lands and slides a bit.
func _fly_to_pile(node: Node3D, card: Card, start: Transform3D, launch: Vector3, duration: float, spin: float, frisbee := false) -> void:
	_sfx(CARD_WHOOSH, -12.0, 1.0 + 0.3 / maxf(duration, 0.2))
	var rest := pile_landing(card)
	var slide := Vector3(rest.origin.x - start.origin.x, 0.0, rest.origin.z - start.origin.z).normalized() * 0.012
	var touch := rest.origin - slide
	var p0 := start.origin
	var m0 := launch * duration
	var m1 := Vector3((touch - p0).x, -0.12, (touch - p0).z) * 0.7
	var s0 := start.basis.get_scale()
	var q0 := start.basis.orthonormalized().get_rotation_quaternion()
	var q1 := rest.basis.get_rotation_quaternion()
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		var u2 := u * u
		var u3 := u2 * u
		var p := p0 * (2 * u3 - 3 * u2 + 1) + m0 * (u3 - 2 * u2 + u) + touch * (-2 * u3 + 3 * u2) + m1 * (u3 - u2)
		var r := q0.slerp(q1, _smooth(u * 1.08))
		var b := Basis(r).rotated(Vector3.UP, spin * (1.0 - u) * u * 4.0)
		if frisbee:
			# the Devil's flick: the card lies flat at once and glides, spinning only
			# around itself (like a frisbee) and slowing down; never tumbling edge over edge
			r = q0.slerp(q1, _smooth(u / 0.16))
			b = Basis(r).rotated(Vector3.UP, spin * (1.0 - pow(1.0 - u, 2.0)))
		b = b.scaled_local(s0.lerp(Vector3.ONE, _smooth(u)))
		node.global_transform = Transform3D(b, p), 0.0, 1.0, duration)
	# it doesn't stop dead: a short slide on the wood
	t.tween_property(node, "global_position", rest.origin, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	_rest_on_pile(node, card)
	land_fx(card)


## His hand catches up with the game without a jump: a card he should have that isn't in his
## fan burns into it (the same ember as his conjured cards: his cards come from nowhere, that is
## who he is), a card too many burns away to ash. So his fan never changes behind your back.
func settle_hand_count(count: int) -> void:
	count = clampi(count, 0, MAX_FAN)
	if OS.get_environment("DBG_HAND") != "" and count != _hand_count:
		print("DBG settle mismatch fan=%d real=%d" % [_hand_count, count])
	if _fan == null or not _fan.visible or _stage_rival_hidden or rival_kind != "diablo":
		set_hand_count(count)
		return
	var diff := count - _hand_count
	if diff > 0:
		for i: int in range(diff):
			if i > 0:
				await get_tree().create_timer(0.16).timeout
			conjure_card()
	elif diff < 0:
		for i: int in range(-diff):
			_burn_out_top()
			await get_tree().create_timer(0.12).timeout


## The top card of his fan curls up in embers and is gone.
func _burn_out_top() -> void:
	if _fan == null or _fan.get_child_count() == 0:
		return
	var c := _fan.get_child(_fan.get_child_count() - 1) as Node3D
	var xf := c.global_transform
	_fan.remove_child(c)
	_world.add_child(c)
	c.global_transform = xf
	_hand_count = _fan.get_child_count()
	var sparks := CPUParticles3D.new()
	sparks.amount = 12
	sparks.lifetime = 0.6
	sparks.one_shot = true
	sparks.explosiveness = 0.6
	sparks.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.005, 0.005)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = sm
	sparks.mesh = q
	sparks.direction = Vector3.UP
	sparks.spread = 60.0
	sparks.gravity = Vector3(0, 0.2, 0)
	sparks.initial_velocity_min = 0.04
	sparks.initial_velocity_max = 0.14
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.7, 0.3, 1))
	g.set_color(1, Color(0.3, 0.05, 0.02, 0))
	sparks.color_ramp = g
	_world.add_child(sparks)
	sparks.global_position = xf.origin
	sparks.emitting = true
	var t := create_tween()
	t.tween_property(c, "scale", c.scale * Vector3(0.6, 0.0, 1.0), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(c.queue_free)
	get_tree().create_timer(1.2).timeout.connect(sparks.queue_free)


const MAX_FAN := 12


func set_hand_count(count: int) -> void:
	_hand_count = clampi(count, 0, MAX_FAN)
	if _fan == null:
		return
	while _fan.get_child_count() > _hand_count:
		var c := _fan.get_child(_fan.get_child_count() - 1)
		_fan.remove_child(c)
		c.queue_free()
	while _fan.get_child_count() < _hand_count:
		_fan.add_child(_card_node(CardViewScript.back_texture(), CardViewScript.back_texture()))


## A card out of nowhere: the top card of his fan burns INTO being, from a few points out to
## its corners, an ember edge running ahead of the paper (card_burn_in.gdshader); a few cinders.
## He plays that one right after (rival_play_card takes the top of the fan).
const BURN_IN := preload("res://resources/shaders/card_burn_in.gdshader")


func conjure_card() -> void:
	set_hand_count(_hand_count + 1)
	if _fan == null or _fan.get_child_count() == 0:
		return
	var slot := _fan.get_child(_fan.get_child_count() - 1) as Node3D
	# the Devil: a magician's pass. His free hand comes up and sweeps over the top of his fan,
	# palm down, and the card burns in as the hand goes over it
	if _arm != null and not _arm_busy and rival_kind == "diablo":
		_wave_over = false
		_conjure_wave(slot.global_position)
		while not _wave_over:
			await get_tree().process_frame
	var mats: Array[ShaderMaterial] = []
	var olds := {}
	for mi: MeshInstance3D in slot.find_children("*", "MeshInstance3D", true, false):
		var old := mi.material_override as StandardMaterial3D
		olds[mi] = old
		var m := ShaderMaterial.new()
		m.shader = BURN_IN
		m.set_shader_parameter("tex", old.albedo_texture if old != null else null)
		m.set_shader_parameter("seed", Vector2(_rng.randf() * 10.0, _rng.randf() * 10.0))
		mi.material_override = m
		mats.append(m)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.45, 0.12)
	glow.omni_range = 0.5
	glow.light_energy = 0.0
	_world.add_child(glow)
	glow.global_position = slot.global_position + Vector3(0, 0.02, 0.06)
	var sparks := CPUParticles3D.new()
	sparks.amount = 14
	sparks.lifetime = 0.7
	sparks.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.005, 0.005)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = sm
	sparks.mesh = q
	sparks.direction = Vector3(0, 1, 0)
	sparks.spread = 50.0
	sparks.gravity = Vector3(0, 0.15, 0)
	sparks.initial_velocity_min = 0.05
	sparks.initial_velocity_max = 0.18
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.35, 1))
	g.set_color(1, Color(0.6, 0.1, 0.03, 0))
	sparks.color_ramp = g
	_world.add_child(sparks)
	sparks.global_position = slot.global_position
	sparks.emitting = true
	_sfx(STEAL_RIP, -14.0, 0.5)
	_grin_to(1.5, 1.4)
	var t := create_tween().set_parallel()
	t.tween_method(func(v: float) -> void:
		for m: ShaderMaterial in mats:
			m.set_shader_parameter("progress", v), 0.0, 1.0, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(glow, "light_energy", 1.6, 0.3)
	t.chain().tween_property(glow, "light_energy", 0.0, 0.4)
	await t.finished
	sparks.emitting = false
	for mi: MeshInstance3D in olds.keys():
		if is_instance_valid(mi):
			mi.material_override = olds[mi]
	glow.queue_free()
	get_tree().create_timer(1.0).timeout.connect(sparks.queue_free)


var _wave_over := true      # the magician's pass is over the fan (the card can burn in)


func _conjure_wave(over: Vector3) -> void:
	_arm_busy = true
	if _current != "idle":
		_play("idle", 0.3)
	# palm down, fingers toward the fan; it starts low and out to his left of the fan, rises
	# over its top in an arc and carries on a little past, then drops away
	var pass_turn := _hand_turn(Vector3(-0.85, -0.1, 0.5), Vector3(0.0, -1.0, -0.15))
	var start := over + Vector3(0.16, -0.02, 0.1)
	var rise := over + Vector3(0.09, 0.1, 0.08)
	var top := over + Vector3(0.02, 0.15, 0.06)
	var past := over + Vector3(-0.03, 0.13, 0.05)
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_OUT
	_arm.thumb_push = 0.0
	_arm.grip = 0.0
	_arm.tap_bend = 0.0
	_arm.tap_curl = 0.1
	devil_look = over
	_arm_fn = func() -> Array: return [start, pass_turn]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_grin_to(1.4, 1.0)
	# the pass: slow over the top (the fingers spread, then gather as the card appears)
	var curl := func(v: float) -> void:
		_arm.tap_bend = 70.0 * v
		_arm.tap_curl = 0.1 + 0.8 * v
	await _arm_path([[start, pass_turn], [rise, pass_turn], [top, pass_turn], [past, pass_turn]], 0.75, "in_out",
		{2: func() -> void:
			_wave_over = true
			create_tween().tween_method(curl, 0.0, 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)})
	_wave_over = true
	devil_look = LOOK_YOU
	# a beat over the fan, then the hand drifts down and away
	_arm_fn = func() -> Array: return [past + Vector3(0, sin(_time * 2.0) * 0.003, 0), pass_turn]
	await get_tree().create_timer(0.18).timeout
	var away := past + Vector3(0.1, -0.06, 0.04)
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.45).set_delay(0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _arm_path([[past, pass_turn], [away, pass_turn]], 0.35, "in_out")
	await t.finished
	_arm.tap_bend = -1.0
	_arm.tap_curl = 1.15
	_arm_fn = Callable()
	devil_look = Vector3.INF
	_arm_busy = false


func show_piles(discard: Array, draw_count: int, active: Card.CardColor) -> void:
	for c in _pile_root.get_children():
		_pile_root.remove_child(c)
		c.queue_free()
	var shown := discard.slice(maxi(discard.size() - 3, 0))
	for i: int in range(shown.size()):
		var card := _card_node(CardViewScript.face_for(shown[i]), CardViewScript.back_texture())
		card.transform = _pile_local(shown[i], i)
		_pile_root.add_child(card)
	for c in _deck_root.get_children():
		_deck_root.remove_child(c)
		c.queue_free()
	var stack := clampi(int(ceil(draw_count / 8.0)), 0, 7)
	for i: int in range(stack):
		var card := _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
		_lying(card)
		card.rotation.y = 0.3 + (i % 2) * 0.03
		card.position = Vector3(0, 0.002 + i * 0.0035, 0)
		# face down: flip
		card.rotation.x = PI * 0.5
		_deck_root.add_child(card)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = ACTIVE_COLORS.get(active, Color("#c9954f"))
	ring_mat.emission_enabled = true
	ring_mat.emission = ring_mat.albedo_color
	ring_mat.emission_energy_multiplier = 1.5
	_ring.material_override = ring_mat


func pile_screen_pos() -> Vector2:
	return camera.unproject_position(PILE) * PIXEL_SHRINK


func deck_screen_pos() -> Vector2:
	return camera.unproject_position(DECK) * PIXEL_SHRINK


func head_screen_pos() -> Vector2:
	return camera.unproject_position(_bone_pos("head") + Vector3(0, 0.25, 0)) * PIXEL_SHRINK


## The card the rival lets go flies from his fingers to the pile.
func throw_to_pile(card: Card, duration := 0.32, arc := 0.08, spin := 0.0) -> void:
	var node := _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
	_world.add_child(node)
	var start := _held_now() if _held_visible else Transform3D(_facing_camera(_bone_pos("hand." + _held_side)), _bone_pos("hand." + _held_side))
	node.global_transform = start
	var launch := _hand_vel.limit_length(2.2) * 0.8 + Vector3(0, arc * 3.0, 0)
	await _fly_to_pile(node, card, start, launch, duration, spin)


## The player's card: appears at the pile, coming down from above as it lands.
func land_player_card(card: Card) -> void:
	var node := _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
	_world.add_child(node)
	var b := Basis(Vector3.RIGHT, -PI * 0.5).rotated(Vector3.UP, _rng.randf_range(-0.3, 0.3))
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		node.global_transform = Transform3D(b, PILE + Vector3(0, 0.012 + (1.0 - u) * 0.06, 0.05 * (1.0 - u))), 0.0, 1.0, 0.14)
	await t.finished
	_rest_on_pile(node, card)
	land_fx(card)


# ------------------------------------------------------------------ rival animation
func _play(clip: String, blend := BLEND) -> void:
	_puffed = false
	_current = clip
	_clip_time = 0.0
	_anim.play(_anim_name(clip), blend)


func _on_anim_finished(name: StringName) -> void:
	if String(name).ends_with("defeat"):
		return
	_play("idle", 0.8)


## Waits until the clip reaches `seconds` of ITS OWN time. (8/11: it used to wait real
## seconds, but the erratic tempo speeds the clip up and slows it down, so cards were
## taken and let go a few frames off the hand: they seemed to fly.)
func _at(seconds: float) -> void:
	var clip := _current
	while _clip_time < seconds and _current == clip:
		await get_tree().process_frame


## Debug (table_stage's card buttons): the next play uses this clip instead of a random one.
var force_play := ""


func rival_play_card(card: Card) -> void:
	# no two plays alike: mostly a careless toss or a slow, deliberate placing;
	# only now and then he shows you the card first
	var r := _rng.randf()
	var clip := "play_toss" if r < 0.45 else ("play_place" if r < 0.85 else "play")
	_held_side = "R" if _mixamo else "L"
	if _mixamo:
		# sometimes the fan hand plays, sometimes the free hand plucks the card out
		if _gila_rig():
			# (8/11) always the free hand: it plucks the card out of the fan and either
			# throws it or lays it on the table. The fan hand never plays on its own
			# (holding the fan and flicking a card with the same fingers read as inhuman)
			clip = "play_free" if r < 0.6 else "play_free_place"
			_held_side = "L"
		elif r < 0.4:
			clip = "play_free"
			_held_side = "L"
		else:
			clip = "play_toss" if r < 0.7 else "play_place"
	if force_play != "":
		clip = force_play
		force_play = ""
	if OS.get_environment("DBG_HAND") != "":
		print("DBG play %s fan_before=%d" % [card.get_label(), _hand_count])
	if _arm != null and rival_kind == "diablo":
		await _devil_play(card)
		return
	_play(clip)
	await _at(_ev(clip, "grab"))
	# he pulls the card out of the fan in his other hand
	var from := _held_pose()
	if _fan.get_child_count() > 0:
		from = (_fan.get_child(_fan.get_child_count() - 1) as Node3D).global_transform
	set_hand_count(_hand_count - 1)
	_take_card(from, CardViewScript.face_for(card), clip == "play", 0.1 if _mixamo else 0.2)
	if clip == "play_free_place":
		_place_rest = pile_landing(card)
		_placing = true
	await _at(_ev(clip, "release"))
	var start := _held_now()
	_held_visible = false
	_placing = false
	rival_event.emit("release")
	var node := _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
	_world.add_child(node)
	node.global_transform = start
	match clip:
		"play_free_place":
			# it already lies on the wood under his fingers: he pushes it onto the pile
			await _slide_to_pile(node, card, start)
		"play_free" when rival_kind == "diablo":
			# a flat, spinning flick (frisbee): low, a little slower so the spin reads, and
			# about a turn and a half of spin that dies as it lands
			var turn := _rng.randf_range(1.2, 1.8) * TAU * (1.0 if _rng.randf() < 0.5 else -1.0)
			await _fly_to_pile(node, card, start, _hand_vel.limit_length(1.2) * 0.5, 0.36, turn, true)
		"play_free" when _gila_rig():
			# a low flick off his fingers: short, quick, it lands and skids (no floating)
			await _fly_to_pile(node, card, start, _hand_vel.limit_length(1.6) * 0.7, 0.2, _rng.randf_range(-0.8, 0.8))
		"play_toss", "play_free":
			await _fly_to_pile(node, card, start, _hand_vel.limit_length(2.4) * 0.85 + Vector3(0, 0.12, 0), 0.34, _rng.randf_range(-1.4, 1.4))
		"play_place":
			# laid down: the hand is already over the pile, the card just settles
			await _fly_to_pile(node, card, start, _hand_vel.limit_length(0.6) * 0.5, 0.26, 0.0)
		_:
			await _fly_to_pile(node, card, start, _hand_vel.limit_length(2.0) * 0.8 + Vector3(0, 0.2, 0), 0.38, _rng.randf_range(-0.6, 0.6))


## The Devil plays a card, one continuous gesture of his free hand (anticipation, action,
## follow-through; the card is never alone in the air between his hands):
## 1) the hand goes to the fan and pinches the top card (it is in his fingers from the touch),
## 2) draws it out and holds it up a beat, face to you (you read what is coming),
## 3) a short forward flick over the table; it leaves his fingers there and spins onto the pile.
## The elbow kept down by his side while the hand works in front of him (crossing to the
## fan with the default pole, out and back, the elbow flew up and out).
const ELBOW_IN := Vector3(0.45, -1.0, -0.15)
const ELBOW_OUT := Vector3(1.0, -0.7, -0.4)
## A hand working on the table top: the elbow straight down toward the wood behind it
const ELBOW_DOWN := Vector3(0.25, -1.0, -0.35)


func _devil_play(card: Card) -> void:
	while _arm_busy:
		await get_tree().process_frame
	_arm_busy = true
	if _current != "idle":
		_play("idle", 0.25)
	_held_side = "L"
	var top := _held_pose_post
	if _fan.get_child_count() > 0:
		top = (_fan.get_child(_fan.get_child_count() - 1) as Node3D).global_transform
	var upright := _hand_turn(Vector3(-0.3, 0.85, 0.3), Vector3(-0.92, -0.15, -0.35))
	var at_fan := top.origin + Vector3(0.07, 0.05, 0.05)
	_arm.pole = ELBOW_IN
	var near := at_fan + Vector3(0.1, -0.03, 0.07)
	_arm.point_mode = "pinch"
	_arm.grip = 0.25
	_arm.thumb_push = 0.0
	devil_look = at_fan             # his eyes go to his cards first
	# the hand comes up out of the clip to beside the fan (the trunk turns with it)...
	_arm_fn = func() -> Array: return [near, upright]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	# ...and slows into the pinch
	await _arm_path([[near, upright], [at_fan, upright]], 0.12, "out")
	set_hand_count(_hand_count - 1)
	_take_card(top, CardViewScript.face_for(card), false, 0.08)
	create_tween().tween_property(_arm, "grip", 0.55, 0.12)
	await get_tree().create_timer(0.03).timeout
	# out of the fan, down and away from it; the forearm rolls the palm down on the way and the
	# card settles along his fingers (held to be dealt, face down)
	var deal := _hand_turn(Vector3(-0.3, -0.22, 0.93), Vector3(0.05, -1.0, -0.2))
	var mid_turn := _hand_turn(Vector3(-0.2, 0.45, 0.85), Vector3(-0.6, -0.6, 0.2))
	var lift := at_fan + Vector3(0.06, 0.0, 0.06)
	var low := at_fan + Vector3(0.14, -0.09, 0.2)
	_arm.pole = ELBOW_OUT          # (the elbow out to the side: the forearm can lie level to deal)
	# (9/12: laid flat along his hand it read as floating, then as "on his palm": it stays
	# pinched between the thumb and the index, standing out of his fingers, until the flick)
	await _arm_path([[at_fan, upright], [lift, mid_turn], [low, deal]], 0.3, "in_out",
		{1: func() -> void: devil_look = LOOK_YOU})
	_grin_to(1.3, 0.9)
	# a beat: he looks at you over it (the hand is never frozen: a hair of sway)
	# (9/12: "que me tire las cartas de una": no beat holding it up, straight into the throw)
	# the wind-up: drawn back toward him, the wrist cocked up a little (extension), slowing to a stop
	var cock := _hand_turn(Vector3(-0.3, 0.12, 0.95), Vector3(0.05, -0.97, 0.12))
	var back := low + Vector3(0.02, 0.03, -0.07)
	devil_look = PILE
	await _arm_path([[low, deal], [back, cock]], 0.14, "in_out")
	# ...then the flick: the arm swings out over the pile, speeding up, the wrist snapping down
	# (flexion) as it lets go, and it carries on past
	var snap := _hand_turn(Vector3(-0.3, -0.5, 0.81), Vector3(0.05, -0.85, -0.5))
	var release := PILE + Vector3(0.12, 0.15, -0.04)
	var past := release + Vector3(-0.05, -0.02, 0.06)
	_sfx(CARD_WHOOSH, -12.0, 1.15)
	var thrown := {"done": false}
	var let_go := func() -> void:
		var start := _held_now()
		_held_visible = false
		rival_event.emit("release")
		var node := _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
		_world.add_child(node)
		node.global_transform = start
		var turn := _rng.randf_range(0.6, 1.1) * TAU * (1.0 if _rng.randf() < 0.5 else -1.0)
		var vel := (PILE - start.origin) * 1.6
		create_tween().tween_property(_arm, "grip", 0.05, 0.14)
		await _fly_to_pile(node, card, start, vel * 1.3, 0.24, turn, true)
		thrown["done"] = true
	await _arm_path([[back, cock], [release, deal], [past, snap]], 0.2, "in", {1: let_go})
	# follow-through: the hand drifts on and slows, the wrist easing back to neutral; he looks at you
	var rest := past + Vector3(-0.02, -0.025, 0.03)
	devil_look = LOOK_YOU
	_arm_path([[past, snap], [rest, deal]], 0.34, "out")
	while not thrown["done"]:
		await get_tree().process_frame
	# the card is down: the game goes on while his arm drifts back (it is still his: _arm_busy)
	_devil_play_relax()


var _arm_relaxing := false     # his arm only drifting back after a throw: nobody waits for that


func _devil_play_relax() -> void:
	_arm_relaxing = true
	var t := create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_held_flat = 0.0
	_held_turn = 0.0
	_arm_fn = Callable()
	devil_look = Vector3.INF
	_arm.grip = 0.0
	_arm.pole = ELBOW_OUT
	_arm_relaxing = false
	_arm_busy = false


## He draws `count` cards: his free hand takes them off the deck (a small stack when
## there are several: a penalty, a fresh hand after emptying his) and slides them into
## the fan. Cards never just appear in his hand.
## Dealing the player a card: his free hand takes it off the deck and flicks it across the
## table, flat and spinning; it lands in front of the player, and a moment later the player
## picks it up (it rises toward the camera and is gone: `picked` is emitted then, so the
## player's hand can show it). Returns once it has been picked up.
signal picked
## His threads have torn a card out of your fan (the table drops it from the hand you see).
signal card_torn(card: Card)
## A dealt card has just landed on your side (screen position): your hand goes for it.
signal deal_landed(at: Vector2)
const DEAL_LAND_Z := 0.66      # where a dealt card lands: the player's side of the table


func deal_to_player(card: Card = null) -> void:
	if _arm != null:
		await _pitch_card(card)
		return
	_held_side = "L"
	_play("draw")
	await _at(_ev("draw", "grab"))
	# he takes it off the deck between his finger tips (it rides his hand a moment)...
	var top := Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.3, 0.0)), DECK + Vector3(0, 0.006, 0))
	if _deck_root.get_child_count() > 0:
		top = (_deck_root.get_child(_deck_root.get_child_count() - 1) as Node3D).global_transform
		top.origin.y += 0.003
	_set_held_stack(1)
	_take_card(top, CardViewScript.back_texture(), false, 0.14)
	await get_tree().create_timer(0.32 / maxf(_anim.speed_scale, 0.1)).timeout
	# ...and flicks it off his fingers toward the player
	var from := _held_now()
	_held_visible = false
	var node := _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
	_world.add_child(node)
	node.global_transform = from
	var land_pos := Vector3(_rng.randf_range(-0.1, 0.1), TABLE_TOP + 0.004, DEAL_LAND_Z + _rng.randf_range(-0.03, 0.03))
	var land_basis := Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, PI * 0.5)
	var q0 := from.basis.orthonormalized().get_rotation_quaternion()
	var q1 := land_basis.get_rotation_quaternion()
	var spin := _rng.randf_range(1.0, 1.6) * TAU * (1.0 if _rng.randf() < 0.5 else -1.0)
	var p0 := from.origin
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		if not is_instance_valid(node):
			return
		var p := p0.lerp(land_pos, u)
		p.y += sin(u * PI) * 0.12 * (1.0 - u * 0.3)
		# flat at once, then it glides spinning round itself, slowing as it lands (frisbee)
		var b := Basis(q0.slerp(q1, _smooth(u / 0.18))).rotated(Vector3.UP, spin * (1.0 - pow(1.0 - u, 2.0)))
		node.global_transform = Transform3D(b, p), 0.0, 1.0, 0.42)
	t.tween_property(node, "global_position", land_pos + Vector3(0, 0, 0.025), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	await get_tree().create_timer(0.16).timeout
	# the player picks it up: it lifts off the wood toward his hand and is gone
	picked.emit()
	var up := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	up.tween_property(node, "global_position", Vector3(land_pos.x * 0.5, TABLE_TOP + 0.2, CAMERA_AT.z - 0.35), 0.22)
	up.tween_property(node, "scale", Vector3.ONE * 0.6, 0.22)
	await up.finished
	node.queue_free()


## The Devil greets the player (raises his free hand and waves) before he gathers his cards.
func rival_greet() -> void:
	# (7/12/2026: the finger tap is out; back to his hand at the brim of his hat and a nod)
	if not _anim.has_animation(_anim_name("greet")):
		return
	_play("greet")
	# the clip's tail leaves the hand hanging out; the hand comes down as the idle fades in
	# early and slowly (a long cross-fade from the nod, not a cut at the end)
	var clip := _anim.get_animation(_anim_name("greet"))
	if clip != null:
		await _at(maxf(clip.length - 1.1, clip.length * 0.6))
		if _current == "greet":
			_play("idle", 1.1)
	await rival_settle()


const DRAW_BY_CLIP := false     # (the rig's "draw" clip lifts his hand over his hat: unusable)


func rival_draw_card(count := 1) -> void:
	count = maxi(count, 1)
	_held_side = "L"
	_set_held_stack(count)
	if _deck_in_hand:
		await deal_end()
	# (7/12/2026: no IK hand for his own draws any more: the rig's "draw" clip is a real human
	# reach with a relaxed wrist; the cards are in his fingers the moment his hand passes over
	# the deck, no flight, no one-to-one pinch)
	if _arm != null and rival_kind == "diablo":
		await _devil_summon(count)
		return
	if _arm != null and not DRAW_BY_CLIP:
		await _devil_draw(count)
		return
	_play("draw", 0.45)
	var from := _held_pose()
	if _deck_root.get_child_count() > 0:
		from = (_deck_root.get_child(_deck_root.get_child_count() - 1) as Node3D).global_transform
		from.origin.y += 0.003
	if _arm != null and not DRAW_BY_CLIP:
		# his finger tips really go to the deck: the near edge of the top card (his side),
		# thumb on top and index under the edge, and the cards come up with them
		var edge := Vector3(DECK.x, from.origin.y + 0.008, DECK.z - 0.05)
		var pinch := _hand_turn(Vector3(-0.3, -0.42, 0.86), Vector3(-0.1, -0.85, -0.5))
		_arm.point_mode = "pinch"
		_arm.grip = 0.7          # the other fingers tucked in, off the wood
		_arm_fn = func() -> Array: return [edge, pinch]
		var reach := _ev("draw", "grab") / maxf(_anim.speed_scale, 0.1)
		create_tween().tween_property(_arm, "weight", 1.0, reach * 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await _at(_ev("draw", "grab"))
		_arm.weight = 1.0
		_take_card(from, CardViewScript.back_texture(), false, 0.4)
		# a beat on the cards, then they slide up off the deck with the fingers while the clip
		# takes the hand back to the fan
		var lift := {"k": 0.0}
		_arm_fn = func() -> Array: return [edge + Vector3(0, 0.07, 0.02) * float(lift["k"]), pinch]
		var t := create_tween()
		t.tween_interval(0.06)
		t.tween_method(func(k: float) -> void: lift["k"] = k, 0.0, 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(_arm, "weight", 0.0, 0.42).set_delay(0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		await _at(_ev("draw", "grab"))
		_take_card(from, CardViewScript.back_texture(), false, 0.04 if DRAW_BY_CLIP and rival_kind == "diablo" else (0.12 if _mixamo else 0.22))
	await _at(_ev("draw", "tuck") - 0.18)
	# and slides into the fan
	var first := _fan.get_child_count()
	set_hand_count(_hand_count + count)
	var slots: Array[Node3D] = []
	for i: int in range(first, _fan.get_child_count()):
		var slot := _fan.get_child(i) as Node3D
		slot.visible = false
		slots.append(slot)
	_held_tuck = 0.0
	var t := create_tween()
	t.tween_property(self, "_held_tuck", 1.0, 0.22)
	await t.finished
	_held_visible = false
	_held_tuck = -1.0
	_set_held_stack(1)
	for slot in slots:
		if is_instance_valid(slot):
			slot.visible = true


# ------------------------------------------------------------------ dealing (the Devil)
## His left hand handles the deck with an IK of its own (devil_card_arm.gd): it picks the deck up
## off the table, turns it palm up, and pitches the cards one by one like a dealer (the thumb
## pushes the top card, the wrist cocks back and snaps, the card leaves flat and spinning at
## the snap); at the end it lays the deck back where it was.
var _arm = null                    # devil_card_arm.gd
var _held_pose_post := Transform3D()  # _held_pose() as drawn (taken after the modifiers)
var _arm_fn := Callable()          # () -> [point, turn]: where his hand is wanted (world)
var _hand_deck: Node3D = null      # the deck while it is in his hand
var _deck_in_hand := false
var _pitch_rot := 0.0              # the wrist cocked back (-) and snapped (+), round the palm's normal
var _pitch_push := Vector3.ZERO    # the hand drawn back and thrust forward with it
const DEAL_HOLD := Vector3(0.16, TABLE_TOP + 0.13, 0.3)   # the deck's middle, in his palm
## The dealing hand: palm up in front of his belly, the fingers across toward his middle (the
## deck lies on them, thumb across its top: you see it), like a dealer's.
const DEAL_FINGERS := Vector3(-0.9, 0.08, 0.38)
const DEAL_PALM := Vector3(0.1, 1.0, 0.15)


## The hand never goes straight to its target: it follows it through a soft spring (the place a
## little quicker than the turn of the wrist), so a new target, a change of pose or a snap in a
## tween comes out as a movement, never a jerk; and the wrist, the slowest, never whips round.
var _arm_sm_p := Vector3.INF
var _arm_sm_q := Quaternion.IDENTITY
const ARM_FOLLOW := 11.0        # 1/s: the hand's place (the segments of a gesture run into each other)
const WRIST_FOLLOW := 7.0       # 1/s: its turn
var _arm_crisp := false         # (a quick tap: the place follows at once, only the turn eases)


func _update_arm() -> void:
	if _arm == null:
		return
	if _arm_fn.is_valid():
		var t: Array = _arm_fn.call()
		var p: Vector3 = t[0]
		var q := (t[1] as Basis).get_rotation_quaternion()
		var dt := get_process_delta_time()
		if _arm_sm_p == Vector3.INF or _arm.weight < 0.02:
			# (out of the IK: nothing to ease from, it starts where it is told)
			_arm_sm_p = p
			_arm_sm_q = q
		else:
			_arm_sm_p = p if _arm_crisp else _arm_sm_p.lerp(p, 1.0 - exp(-dt * ARM_FOLLOW))
			if _arm_sm_q.dot(q) < 0.0:
				q = -q
			_arm_sm_q = _arm_sm_q.slerp(q, 1.0 - exp(-dt * WRIST_FOLLOW))
		_arm.point = _arm_sm_p
		_arm.turn = Basis(_arm_sm_q)
	# his body goes with the hand, his eyes with what it does (rival_tics: reach / look)
	if _tics != null and rival_kind == "diablo":
		var active: bool = _arm.weight > 0.3 and _arm_fn.is_valid()
		_tics.set("reach", _arm.point if active else Vector3.INF)
		var look: Vector3 = devil_look
		if look == Vector3.INF and active:
			look = _arm.point
		_tics.set("look", Vector3.INF if look == LOOK_YOU else look)


## Right after the last modifier: the bones are where they are drawn.
func _after_modifiers() -> void:
	if not is_inside_tree() or _rival == null:
		return
	_held_pose_post = _held_pose()
	_place_props()
	if _hand_deck != null and _deck_in_hand:
		_hand_deck.global_transform = _palm_xf()
	_place_steal()


## A hand turned with its fingers along `fingers` and its palm facing `palm` (x = y cross z,
## as the rig's hand bones are).
static func _hand_turn(fingers: Vector3, palm: Vector3) -> Basis:
	var y := fingers.normalized()
	var z := (palm - y * palm.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


## The palm of his left hand: in its middle, just off the skin; turned like the hand.
func _palm_xf() -> Transform3D:
	var hd := _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("hand.L"))
	var b := hd.basis.orthonormalized()
	return Transform3D(b, hd.origin.lerp(_bone_pos("middle1.L"), 0.62) + b.z * 0.016)


func _deck_top_y() -> float:
	return TABLE_TOP + 0.004 + clampi(_deck_root.get_child_count(), 1, 7) * 0.0035


## The hand from one place and turn to another: eased, along a low arc, and turning through
## `via` (the palm facing in) when it rolls over, the way a wrist really rolls.
func _arm_glide(p0: Vector3, b0: Basis, p1: Vector3, b1: Basis, dur: float, arc: float, via := Basis()) -> void:
	var q0 := b0.get_rotation_quaternion()
	var q1 := b1.get_rotation_quaternion()
	var use_via := via != Basis()
	var qv := via.get_rotation_quaternion()
	var state := {"u": 0.0}
	_arm_fn = func() -> Array:
		var u: float = state["u"]
		var e := _smooth(u)
		var q := q0.slerp(q1, e)
		if use_via:
			q = q0.slerp(qv, clampf(e * 2.0, 0.0, 1.0)) if e < 0.5 else qv.slerp(q1, e * 2.0 - 1.0)
		return [p0.lerp(p1, e) + Vector3.UP * sin(e * PI) * arc, Basis(q)]
	var t := create_tween()
	t.tween_method(func(u: float) -> void: state["u"] = u, 0.0, 1.0, dur)
	await t.finished


## The hand through several places in ONE movement (no stop at each one): a centripetal
## Catmull-Rom curve through the points, timed by distance, eased once over the whole way
## ("in_out", "in": speeds up into a flick, "out": slows into a contact). The wrist turns key to
## key. `marks`: {key index: Callable} run when the hand passes that key (a grab, a release).
func _arm_path(keys: Array, dur: float, ease := "in_out", marks := {}) -> void:
	var n := keys.size() - 1
	if n < 1:
		return
	var pts: Array[Vector3] = []
	var qs: Array[Quaternion] = []
	for k: Array in keys:
		pts.append(k[0])
		var q := (k[1] as Basis).get_rotation_quaternion()
		if not qs.is_empty() and qs.back().dot(q) < 0.0:
			q = -q
		qs.append(q)
	var cum: Array[float] = [0.0]
	for i: int in range(n):
		cum.append(cum[i] + maxf(pts[i].distance_to(pts[i + 1]), 0.002))
	var total: float = cum[n]
	var state := {"u": 0.0, "fired": -1}
	_arm_fn = func() -> Array:
		var u: float = state["u"]
		var e := _smooth(u) if ease == "in_out" else (u * u * u if ease == "in" else 1.0 - pow(1.0 - u, 3.0))
		if ease == "linear":
			e = u
		var d := e * total
		var i := 0
		while i < n - 1 and d > cum[i + 1]:
			i += 1
		var t := clampf((d - cum[i]) / (cum[i + 1] - cum[i]), 0.0, 1.0)
		var p0 := pts[maxi(i - 1, 0)] if i > 0 else pts[0] * 2.0 - pts[1]
		var p3 := pts[i + 2] if i + 2 <= n else pts[n] * 2.0 - pts[n - 1]
		var p := _catmull(p0, pts[i], pts[i + 1], p3, t)
		return [p, Basis(qs[i].slerp(qs[i + 1], t * t * (3.0 - 2.0 * t)))]
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		state["u"] = u
		# marks: run once, as the hand passes each key
		var e := _smooth(u) if ease == "in_out" else (u * u * u if ease == "in" else 1.0 - pow(1.0 - u, 3.0))
		if ease == "linear":
			e = u
		while int(state["fired"]) < n and e * total >= cum[int(state["fired"]) + 1] - 0.0005:
			state["fired"] = int(state["fired"]) + 1
			if marks.has(int(state["fired"])):
				(marks[int(state["fired"])] as Callable).call(), 0.0, 1.0, dur)
	await t.finished


## Centripetal Catmull-Rom between p1 and p2 (no loops or overshoot at sharp turns).
static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t0 := 0.0
	var t1 := t0 + pow(maxf(p0.distance_to(p1), 0.0001), 0.5)
	var t2 := t1 + pow(maxf(p1.distance_to(p2), 0.0001), 0.5)
	var t3 := t2 + pow(maxf(p2.distance_to(p3), 0.0001), 0.5)
	var tt := lerpf(t1, t2, t)
	var a1 := p0 * ((t1 - tt) / (t1 - t0)) + p1 * ((tt - t0) / (t1 - t0))
	var a2 := p1 * ((t2 - tt) / (t2 - t1)) + p2 * ((tt - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - tt) / (t3 - t2)) + p3 * ((tt - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - tt) / (t2 - t0)) + a2 * ((tt - t0) / (t2 - t0))
	var b2 := a2 * ((t3 - tt) / (t3 - t1)) + a3 * ((tt - t1) / (t3 - t1))
	return b1 * ((t2 - tt) / (t2 - t1)) + b2 * ((tt - t1) / (t2 - t1))


## What the Devil looks at: INF = what his hand is doing (or you, when it does nothing);
## LOOK_YOU = you, even mid-gesture (he shows you a card, he threatens).
var devil_look := Vector3.INF
const LOOK_YOU := Vector3(0.0, 1.34, 1.5)


## He takes the deck up: the hand settles on it, the fingers close round its sides, and it comes
## up turning palm up to where he deals from.
func deal_begin() -> void:
	if _arm == null or _deck_in_hand:
		return
	_held_side = "L"
	if _current != "idle":
		_play("idle", 0.3)
	var on_deck := Vector3(DECK.x, _deck_top_y() + 0.045, DECK.z)
	var down := _hand_turn(Vector3(-0.3, 0.0, 0.95), Vector3.DOWN)
	_arm.point_mode = "palm"
	_arm.thumb_push = 0.0
	var reach := on_deck + Vector3(-0.03, 0.07, -0.08)
	_arm_fn = func() -> Array: return [reach, down]
	devil_look = DECK
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	# over the deck and down onto it, slowing into the touch; the fingers close as it lands
	create_tween().tween_property(_arm, "grip", 0.35, 0.22).set_delay(0.18)
	await _arm_path([[reach, down], [on_deck + Vector3(0, 0.02, -0.01), down], [on_deck, down]], 0.36, "out")
	# it is in his hand now: the same cards, riding the palm
	_hand_deck = Node3D.new()
	_world.add_child(_hand_deck)
	for i: int in range(clampi(_deck_root.get_child_count(), 2, 7)):
		var c := _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
		c.position = Vector3(_rng.randf_range(-0.0015, 0.0015), _rng.randf_range(-0.002, 0.002), 0.004 + i * 0.0035)
		c.rotation.z = _rng.randf_range(-0.025, 0.025)
		_hand_deck.add_child(c)
	_deck_in_hand = true
	_deck_root.visible = false
	var up := _hand_turn(DEAL_FINGERS, DEAL_PALM)
	var inward := _hand_turn(Vector3(-0.6, -0.05, 0.8), Vector3(-0.8, 0.2, -0.6))
	# the fingers ease off it once it lies in the palm: they only hold its edge (a dealer's
	# grip; closed over it they hid it in a fist)
	create_tween().tween_property(_arm, "grip", 0.25, 0.35).set_delay(0.2)
	# up off the table and round into the dealer's hold in one movement (the wrist rolling
	# through palm-in), his eyes coming up to you
	var mid := on_deck.lerp(DEAL_HOLD, 0.5) + Vector3(0, 0.05, 0)
	await _arm_path([[on_deck, down], [mid, inward], [DEAL_HOLD, up]], 0.55, "in_out",
		{1: func() -> void: devil_look = LOOK_YOU})
	_pitch_rot = 0.0
	_pitch_push = Vector3.ZERO
	_arm_fn = func() -> Array:
		return [DEAL_HOLD + _pitch_push, Basis(up.z, _pitch_rot) * up]


## One card pitched to the player: the thumb pushes the top card over the edge, the wrist cocks
## back, then snaps toward the player and the card leaves at the snap, flat and spinning; it
## lands on the player's side and slides a little, and the player picks it up.
func _pitch_card(card: Card = null) -> void:
	if not _deck_in_hand:
		await deal_begin()
	# the wind-up: wrist back, the hand drawn in a little, the thumb already pushing
	var t := create_tween().set_parallel()
	t.tween_property(self, "_pitch_rot", -0.4, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "_pitch_push", Vector3(0.035, 0.018, -0.06), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_arm, "thumb_push", 0.45, 0.2)
	await t.finished
	# the snap: quick, accelerating
	t = create_tween().set_parallel()
	t.tween_property(self, "_pitch_rot", 0.75, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(self, "_pitch_push", Vector3(-0.02, -0.008, 0.075), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(_arm, "thumb_push", 1.0, 0.1)
	await get_tree().create_timer(0.07).timeout
	# let go at the snap: the top card of the deck in his hand, as it is
	var top := _hand_deck.get_child(_hand_deck.get_child_count() - 1) as Node3D
	var from := top.global_transform
	# face down on the felt (the back on the side that faces up), your card's face underneath
	var face: Texture2D = CardViewScript.face_for(card) if card != null else CardViewScript.back_texture()
	var node := _card_node(CardViewScript.back_texture(), face)
	_world.add_child(node)
	node.global_transform = from
	# the follow-through, while it flies
	t = create_tween().set_parallel()
	t.tween_property(self, "_pitch_rot", 0.0, 0.2).set_delay(0.03).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_pitch_push", Vector3.ZERO, 0.2).set_delay(0.03).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(_arm, "thumb_push", 0.0, 0.25)
	var land := Vector3(_rng.randf_range(-0.12, 0.12), TABLE_TOP + 0.003, DEAL_LAND_Z + _rng.randf_range(-0.04, 0.03))
	devil_look = land                 # his eyes follow the card across...
	await _pitch_fly(node, from, land)
	devil_look = LOOK_YOU             # ...and come back up to you as you take it
	# your hand goes for it (table_stage reaches the drawn hand there)...
	deal_landed.emit(camera.unproject_position(land) * PIXEL_SHRINK)
	await get_tree().create_timer(0.08).timeout
	# ...lifts it off the wood and turns it up to your eyes, and it goes into your fan. (Not
	# waited for: he is already pitching the next one, at the old pace)
	var cb := camera.global_basis
	var peek := Transform3D(cb * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.15), camera.global_transform * Vector3(0.05, -0.1, -0.42))
	var start := node.global_transform
	var lift := create_tween()
	lift.tween_method(func(u: float) -> void:
		if not is_instance_valid(node):
			return
		var e := _smooth(u)
		var p := start.origin.lerp(peek.origin, e)
		p.y += sin(u * PI) * 0.04
		node.global_transform = Transform3D(Basis(start.basis.get_rotation_quaternion().slerp(peek.basis.get_rotation_quaternion(), e)), p), 0.0, 1.0, 0.22)
	lift.tween_callback(func() -> void:
		picked.emit()
		if is_instance_valid(node):
			node.queue_free())


## A pitched card's flight: it leaves the hand at speed (no float at the top: a low, flat line
## that drops a little), levels out at once, turns round itself and slows as it goes; it
## touches down and skids a hand's width before it stops.
func _pitch_fly(node: Node3D, from: Transform3D, land: Vector3) -> void:
	var travel := Vector3(land.x - from.origin.x, 0.0, land.z - from.origin.z)
	var skid := travel.normalized() * 0.045
	var touch := land - skid
	var p0 := from.origin
	var q0 := from.basis.orthonormalized().get_rotation_quaternion()
	var yaw := atan2(travel.x, travel.z) + _rng.randf_range(-0.3, 0.3)
	var flat := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
	var q1 := flat.get_rotation_quaternion()
	var spin := _rng.randf_range(0.8, 1.3) * TAU * (1.0 if _rng.randf() < 0.5 else -1.0)
	var dur := clampf(travel.length() * 0.85, 0.26, 0.4)
	_sfx(CARD_WHOOSH, -14.0, 1.3)
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		if not is_instance_valid(node):
			return
		var e := 1.0 - pow(1.0 - u, 1.6)          # thrown: fastest as it leaves
		var p := p0.lerp(touch, e)
		p.y = lerpf(p0.y, touch.y, u * u) + sin(u * PI) * 0.025
		var b := Basis(q0.slerp(q1, _smooth(u / 0.22)))
		b = Basis(Vector3.UP, spin * (1.0 - pow(1.0 - u, 2.0)) - spin) * b
		node.global_transform = Transform3D(b, p), 0.0, 1.0, dur)
	t.tween_method(func(u: float) -> void:
		if not is_instance_valid(node):
			return
		var e := 1.0 - pow(1.0 - u, 2.5)
		node.global_position = touch.lerp(land, e), 0.0, 1.0, 0.14)
	await t.finished


## The deck goes back: the hand rolls over again, lays it down where it was and lets go.
func deal_end() -> void:
	if _arm == null or not _deck_in_hand:
		return
	var now: Array = _arm_fn.call() if _arm_fn.is_valid() else [DEAL_HOLD, Basis()]
	var on_deck := Vector3(DECK.x, _deck_top_y() + 0.045, DECK.z)
	var down := _hand_turn(Vector3(-0.3, 0.0, 0.95), Vector3.DOWN)
	var inward := _hand_turn(Vector3(-0.6, -0.05, 0.8), Vector3(-0.8, 0.2, -0.6))
	var mid := (now[0] as Vector3).lerp(on_deck, 0.5) + Vector3(0, 0.05, 0)
	devil_look = DECK
	await _arm_path([[now[0], now[1]], [mid, inward], [on_deck + Vector3(0, 0.015, 0), down], [on_deck, down]], 0.55, "in_out")
	_deck_in_hand = false
	if _hand_deck != null:
		_hand_deck.queue_free()
		_hand_deck = null
	_deck_root.visible = true
	var t := create_tween().set_parallel()
	t.tween_property(_arm, "grip", 0.0, 0.2)
	t.tween_property(_arm, "weight", 0.0, 0.45).set_delay(0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# (lifting off the deck as the clip takes it: the fingers do not drag through the cards)
	await _arm_path([[on_deck, down], [on_deck + Vector3(-0.02, 0.06, -0.06), down]], 0.3, "out")
	await t.finished
	devil_look = Vector3.INF
	_arm_fn = Callable()


## The card in his fingers becomes a small, slightly messy stack of `count` backs.
func _set_held_stack(count: int) -> void:
	for c in _held.get_children():
		if c.has_meta("stack"):
			_held.remove_child(c)
			c.queue_free()
	for i: int in range(1, mini(count, 8)):
		var extra := _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
		extra.set_meta("stack", true)
		extra.position = Vector3(_rng.randf_range(-0.003, 0.003), _rng.randf_range(-0.004, 0.002), 0.0016 * i)
		extra.rotation.z = _rng.randf_range(-0.05, 0.05)
		_held.add_child(extra)


func rival_hurt(strength := 1.0) -> void:
	_play("hurt", 0.08)
	_expression(1.7, 0.5)
	_grin_to(0.3, 0.6)
	# (9/12: "que se note el daño": the clip alone was lost under his card arm) a blow on top
	# of it: his body knocked back on a spring, the head snapped aside, a red flare on him
	_hit_v += 11.0 * clampf(strength, 0.5, 2.0)
	_hit_side = -_hit_side
	if _hit_light == null and _rival != null:
		_hit_light = OmniLight3D.new()
		_hit_light.light_color = Color(1.0, 0.18, 0.08)
		_hit_light.omni_range = 0.9
		_hit_light.light_energy = 0.0
		_world.add_child(_hit_light)
	if _hit_light != null:
		_hit_light.global_position = _bone_pos("head") + Vector3(0, -0.15, 0.25)
		_hit_light.light_energy = 7.0 * clampf(strength, 0.6, 1.6)
		var t := create_tween()
		t.tween_property(_hit_light, "light_energy", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	shake(0.35 * strength)


## The blow he takes (rival_hurt): a damped spring 0 -> back -> settles, and which way his head goes.
var _hit_x := 0.0
var _hit_v := 0.0
var _hit_side := 1.0
var _hit_light: OmniLight3D


func rival_shoot() -> void:
	if _arm != null and _gun_mode == 3:
		await _devil_shoot()
		return
	_held_side = "L"   # the gun is in his left hand
	_play("shoot")
	await _at(_ev("shoot", "draw"))
	_gun_mode = 1
	_expression(0.35, 1.6)
	_grin_to(1.45, 1.8)
	await _at(_ev("shoot", "fire"))
	_flash.light_energy = 6.0
	_lamp_kick = 1.0
	_gunshot()
	var t := create_tween()
	t.tween_property(_flash, "light_energy", 0.0, 0.18)
	rival_event.emit("fire")
	_twirl_later()


## The shot: a violent, close blast (sfx_disparo.py), never twice exactly the same.
const GUNSHOT := preload("res://assets/sfx/gunshot.wav")
const GUNSHOT_VOLUME_DB := -14.0
var _shot_player: AudioStreamPlayer


func _gunshot() -> void:
	if _shot_player == null:
		_shot_player = AudioStreamPlayer.new()
		_shot_player.stream = GUNSHOT
		add_child(_shot_player)
	_shot_player.pitch_scale = _rng.randf_range(0.9, 1.05)
	_shot_player.volume_db = GUNSHOT_VOLUME_DB
	_shot_player.play()
	_muzzle_fx()


## The shot, seen: a star-shaped muzzle flash that lives for a few frames, sparks
## thrown forward, a burst of smoke out of the barrel and a thin thread of smoke that
## keeps rising from the muzzle while he holds the gun up.
func _muzzle_fx() -> void:
	if _gun == null:
		return
	var xf := _gun.global_transform
	var muzzle := xf * GUN_MUZZLE
	var fwd := -xf.basis.z.normalized()
	var root := Node3D.new()
	_world.add_child(root)
	root.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), muzzle)
	# the flash: a camera-facing burst plus two long tongues of fire along the barrel
	var flash := Node3D.new()
	root.add_child(flash)
	var core := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	core.mesh = q
	core.material_override = _fire_mat(true)
	flash.add_child(core)
	for k: int in range(2):
		var tongue := MeshInstance3D.new()
		var tq := QuadMesh.new()
		tq.size = Vector2(0.09, 0.42)
		tongue.mesh = tq
		tongue.material_override = _fire_mat(false)
		# lies along the barrel (-Z), the two crossed at right angles
		tongue.rotation = Vector3(-PI * 0.5, 0.0, k * PI * 0.5)
		tongue.position = Vector3(0, 0, -0.17)
		flash.add_child(tongue)
	flash.scale = Vector3.ONE * 0.2
	var t := create_tween()
	t.tween_property(flash, "scale", Vector3.ONE * _rng.randf_range(1.0, 1.25), 0.025)
	t.tween_property(flash, "scale", Vector3.ONE * 0.05, 0.07).set_ease(Tween.EASE_IN)
	t.tween_callback(flash.queue_free)
	root.add_child(_shot_particles(true))
	root.add_child(_shot_particles(false))
	# the barrel keeps smoking while he holds the gun on you
	var wisp := _shot_wisp()
	_world.add_child(wisp)
	var follow := func() -> void:
		var left := 1.6
		while left > 0.0 and is_instance_valid(wisp) and (_gun_mode == 1 or _gun_in_hand):
			wisp.global_position = _gun.global_transform * GUN_MUZZLE
			await get_tree().process_frame
			left -= get_process_delta_time()
		if is_instance_valid(wisp):
			wisp.emitting = false
			await get_tree().create_timer(2.5).timeout
			if is_instance_valid(wisp):
				wisp.queue_free()
	follow.call()
	await get_tree().create_timer(3.0).timeout
	if is_instance_valid(root):
		root.queue_free()


func _fire_mat(round_core: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if round_core:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5) if round_core else Vector2(0.5, 1.0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.98, 0.85, 1.0))
	g.set_color(1, Color(1.0, 0.35, 0.05, 0.0))
	g.add_point(0.35, Color(1.0, 0.75, 0.25, 0.95))
	tex.gradient = g
	m.albedo_texture = tex
	return m


## Sparks (true): hot bits thrown forward that fall. Smoke (false): a grey burst out of
## the barrel that spreads, slows and drifts up.
func _shot_particles(sparks: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0 if sparks else 0.85
	p.local_coords = false
	p.direction = Vector3(0, 0, -1)
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var fade := Gradient.new()
	if sparks:
		p.amount = 22
		p.lifetime = 0.35
		p.spread = 16.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 6.5
		p.gravity = Vector3(0, -4.0, 0)
		p.damping_min = 2.0
		p.damping_max = 4.0
		q.size = Vector2(0.014, 0.014)
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fade.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
		fade.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	else:
		# (it comes at you: kept thin and slow, or it fills the screen with white balls)
		p.amount = 18
		p.lifetime = 1.6
		p.spread = 30.0
		p.initial_velocity_min = 0.25
		p.initial_velocity_max = 0.8
		p.damping_min = 2.5
		p.damping_max = 3.5
		p.gravity = Vector3(0, 0.12, 0)
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.5
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.25))
		grow.add_point(Vector2(1, 1.8))
		p.scale_amount_curve = grow
		q.size = Vector2(0.04, 0.04)
		fade.set_color(0, Color(0.75, 0.72, 0.7, 0.3))
		fade.set_color(1, Color(0.6, 0.58, 0.56, 0.0))
		var puff := GradientTexture2D.new()
		puff.fill = GradientTexture2D.FILL_RADIAL
		puff.fill_from = Vector2(0.5, 0.5)
		puff.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		puff.gradient = g
		m.albedo_texture = puff
	p.color_ramp = fade
	q.material = m
	p.mesh = q
	p.emitting = true
	return p


func _shot_wisp() -> CPUParticles3D:
	var p := _shot_particles(false)
	p.one_shot = false
	p.explosiveness = 0.0
	p.amount = 24
	p.lifetime = 2.0
	p.direction = Vector3(0, 1, 0)
	p.spread = 8.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.1
	p.damping_min = 0.0
	p.damping_max = 0.05
	p.gravity = Vector3(0, 0.08, 0)
	(p.mesh as QuadMesh).size = Vector2(0.025, 0.025)
	var fade := Gradient.new()
	fade.set_color(0, Color(0.8, 0.78, 0.75, 0.0))
	fade.set_color(1, Color(0.7, 0.68, 0.66, 0.0))
	fade.add_point(0.1, Color(0.8, 0.78, 0.75, 0.35))
	p.color_ramp = fade
	return p


## What his attack is called on screen.
func attack_caption(damage: int) -> String:
	return "Te cobra 1 ficha" if damage == 1 else "Te cobra %d fichas" % damage


func _twirl_later() -> void:
	await _at(_ev("shoot", "holster"))
	_gun_mode = 0


# ------------------------------------------------------------------ the Gila's eyes
## Two amber eyes that glow in the dark under his hat brim, with a reptile's slit
## pupil. They blink now and then (a slow lizard blink), narrow to slits when he
## means it (aims, taunts), go wide and flicker when he is hurt, and die out when
## he loses. Each throws a faint warm light on his snout and the brim.
## Eye centers in the world with his idle pose at its first frame (measured in Blender).
const GILA_EYES := [Vector3(-0.082, 1.2345, 0.0546), Vector3(0.118, 1.2369, 0.046)]
const GILA_LOOK := Vector3(0.034, 0.41, 0.911)    # where his snout points in that pose
const GILA_UP := Vector3(-0.029, 0.912, -0.409)
var _lizard_root: Node3D
var _lizard_eyes: Array[Node3D] = []
var _lizard_lights: Array[OmniLight3D] = []
var _lizard_mat: StandardMaterial3D
var _lizard_blink := 3.0


func _build_lizard_eyes() -> void:
	if _lizard_root != null:
		_lizard_root.get_parent().queue_free()
		_lizard_root = null
	_lizard_eyes.clear()
	_lizard_lights.clear()
	if rival_kind != "gila":
		return
	var head := _skeleton.find_bone("head")
	_anim.play(_anim_name("idle"), 0.0)
	_anim.seek(0.0, true)
	var attach := BoneAttachment3D.new()
	attach.bone_name = "head"
	_skeleton.add_child(attach)
	_lizard_root = Node3D.new()
	attach.add_child(_lizard_root)
	_lizard_root.transform = (_skeleton.global_transform * _skeleton.get_bone_global_pose(head)).affine_inverse()
	_lizard_mat = StandardMaterial3D.new()
	_lizard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lizard_mat.albedo_color = Color("#ffc23a")
	_lizard_mat.emission_enabled = true
	_lizard_mat.emission = Color("#ff9a1c")
	_lizard_mat.emission_energy_multiplier = 5.0
	var slit := StandardMaterial3D.new()
	slit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slit.albedo_color = Color("#120604")
	var look := GILA_LOOK.normalized()
	var up := GILA_UP.normalized()
	for i: int in range(GILA_EYES.size()):
		var side := -1.0 if i == 0 else 1.0
		var eye := Node3D.new()
		# each eye looks forward and a little out to its own side, like a lizard's
		var fwd := (look + up.cross(look).normalized() * side * -0.35).normalized()
		eye.transform = Transform3D(Basis.looking_at(fwd, up), GILA_EYES[i] + fwd * 0.004)
		_lizard_root.add_child(eye)
		var ball := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.017
		s.height = 0.026
		s.radial_segments = 12
		s.rings = 6
		ball.mesh = s
		ball.material_override = _lizard_mat
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.scale = Vector3(1.25, 1.0, 0.7)   # an almond, wider than tall
		eye.add_child(ball)
		var pupil := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.0045, 0.022, 0.002)
		pupil.mesh = b
		pupil.material_override = slit
		pupil.position = Vector3(0, 0, -0.0112)   # on the front of the eye (-Z looks forward)
		pupil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.add_child(pupil)
		_lizard_eyes.append(eye)
		var glow := OmniLight3D.new()
		glow.light_color = Color("#ff9a2a")
		glow.light_energy = 0.35
		glow.omni_range = 0.22
		glow.shadow_enabled = false
		glow.position = Vector3(0, 0.0, -0.03)
		eye.add_child(glow)
		_lizard_lights.append(glow)


func _update_lizard_eyes(delta: float) -> void:
	if _lizard_root == null:
		return
	# a slow lizard blink: the lid comes down, holds a beat, lifts
	_lizard_blink -= delta
	var lid := 1.0
	if _lizard_blink < 0.0:
		var u := -_lizard_blink
		lid = clampf(absf(u - 0.12) / 0.12, 0.04, 1.0) if u < 0.24 else 1.0
		if u > 0.24:
			_lizard_blink = _rng.randf_range(2.5, 7.0)
	var cold := clampf((1.0 - _eye_open) * 2.0, 0.0, 1.0)     # squint = he means it
	var shaken := clampf((_eye_open - 1.0) * 2.0, 0.0, 1.0)   # wide = it hurt
	var open := clampf(_eye_open, 0.0, 1.4)
	var energy := 5.0 + cold * 4.0
	if shaken > 0.0 and _rng.randf() < 0.45:
		energy = _rng.randf_range(0.6, 2.5)    # the glow stutters
	if _eye_open <= 0.05:
		energy = 0.0                           # beaten: the light goes out
	_lizard_mat.emission_energy_multiplier = lerpf(_lizard_mat.emission_energy_multiplier, energy, 1.0 - exp(-delta * 18.0))
	for i: int in range(_lizard_eyes.size()):
		var eye := _lizard_eyes[i]
		# narrowed: the lid closes to a slit; wide: a little rounder
		var h := maxf(lid * lerpf(1.0, 0.35, cold) * (1.0 + shaken * 0.25) * minf(open * 2.0, 1.0), 0.04)
		eye.scale = Vector3(1.0 + shaken * 0.15, h, 1.0)
		_lizard_lights[i].light_energy = 0.35 * clampf(_lizard_mat.emission_energy_multiplier / 5.0, 0.0, 1.6) * h


func rival_taunt() -> void:
	# (the Devil: no "taunt", it is the same hand to the brim as "stare"; he leans in instead)
	_play("lean" if _arm != null else "taunt")
	_expression(0.4, 1.8)
	_grin_to(1.5, 2.0)


func rival_defeat() -> void:
	_play("defeat", 0.15)
	var t := create_tween()
	t.tween_property(self, "_eye_open", 0.0, 0.8)
	t.parallel().tween_property(self, "_grin", 0.0, 0.8)


func rival_settle() -> void:
	# (leaning over you after the shot he is held there on purpose: that counts as settled)
	# (his finger wagging at you while you lie there keeps his arm busy for good: not a wait)
	while (_current != "idle" and not _leaning_over) or _gun_busy or (_arm_busy and not _leaning_over and not _arm_relaxing):
		await get_tree().process_frame


func rival_reset() -> void:
	stage_reset()
	_tower_presented = false
	_tower_n = 0.0
	set_tower_souls(TOWER_SOULS)
	for c in _his_chips:
		if is_instance_valid(c):
			c.queue_free()
	_his_chips.clear()
	set_pot(0)
	if _hand_deck != null:
		_hand_deck.queue_free()
		_hand_deck = null
	_deck_in_hand = false
	if _deck_root != null:
		_deck_root.visible = true
	if _arm != null:
		_arm.weight = 0.0
		_arm.grip = 0.0
	_arm_fn = Callable()
	wild_clear()
	hidden_hand_index = -1
	_eye_open = 1.0
	_grin = 1.0
	_held_visible = false
	_held_tuck = -1.0
	_held_take = 1.0
	_placing = false
	_hidden_ids.clear()
	if _player_held != null and is_instance_valid(_player_held):
		_player_held.queue_free()
	_player_held = null
	_gun_mode = 3 if _arm != null else 0
	_gun_in_hand = false
	_gun_size = GUN_SIZE_TABLE
	_gun_busy = false
	_play("idle", 0.0)


# ------------------------------------------------------------------ cigar smoke
func _build_smoke() -> void:
	# where the ember sits (from the Blender model), kept in the head bone's space
	var head := _skeleton.find_bone("head")
	var ember_model := Vector3(0.078, 1.011, -0.044)
	var rest := _skeleton.get_bone_global_rest(head)
	# model positions are world-space; bones live in the skeleton's own space
	_ember_local = Transform3D(Basis.IDENTITY, rest.affine_inverse() * (_skeleton.global_transform.affine_inverse() * ember_model))
	_smoke = GPUParticles3D.new()
	_smoke.amount = 70
	_smoke.lifetime = 3.6
	_smoke.local_coords = false
	var pm := ParticleProcessMaterial.new()
	# a thin thread: leaves the cigar forward and to the side, slips out past the
	# edge of the brim, and only then rises and curls (it never meets the hat)
	pm.direction = Vector3(0.55, 0.15, 0.82)
	pm.spread = 6.0
	pm.initial_velocity_min = 0.07
	pm.initial_velocity_max = 0.09
	pm.damping_min = 0.05
	pm.damping_max = 0.08
	pm.gravity = Vector3(0.0, 0.06, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.12
	pm.turbulence_noise_scale = 4.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 0.8
	pm.scale_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.18))
	grow.add_point(Vector2(1, 1.6))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(0.85, 0.82, 0.78, 0.0))
	fade.set_color(1, Color(0.85, 0.82, 0.78, 0.0))
	fade.add_point(0.08, Color(0.82, 0.8, 0.77, 0.38))
	fade.add_point(0.6, Color(0.74, 0.72, 0.7, 0.14))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	_smoke.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.03)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	sm.albedo_texture = puff
	quad.material = sm
	_smoke.draw_pass_1 = quad
	_world.add_child(_smoke)


# ------------------------------------------------------------------ camera director
var _cam_pos := CAMERA_AT
var _cam_look := LOOK_AT
var _cam_fov := 50.0
var _want_pos := CAMERA_AT
var _want_look := LOOK_AT
var _want_fov := 50.0
var _focus_token := 0


func _update_camera(delta: float) -> void:
	# Everything eases toward its target with the same slow, heavy damping, like
	# the player turning their head; a faint handheld drift keeps the shot alive.
	# (snappier than before: the head whips to what matters, then settles)
	var k := 1.0 - exp(-delta * 4.2)
	_cam_pos = _cam_pos.lerp(_want_pos, k)
	_cam_look = _cam_look.lerp(_want_look, k)
	_cam_fov = lerpf(_cam_fov, _want_fov, k)
	var drift := Vector3(
		sin(_time * 0.31) * 0.006 + sin(_time * 1.13 + 2.0) * 0.0015,
		sin(_time * 0.47 + 1.0) * 0.004 + sin(_time * 1.7) * 0.001, 0.0)
	# the kick: an impulse that springs back (underdamped: it overshoots once, like a recoil)
	var real := minf(_real_dt(), 0.05)
	_kick_vel += (-_kick * 260.0 - _kick_vel * 17.0) * real
	_kick += _kick_vel * real
	_punch_vel += (-_punch * 220.0 - _punch_vel * 15.0) * real
	_punch += _punch_vel * real
	var pos := _cam_pos + drift + camera.global_transform.basis * _kick
	var roll := _roll + _lie_roll + sin(_time * 0.41) * 0.006
	var look_off := Vector3.ZERO
	if _shake > 0.0:
		# trauma: the shake is its square (small knocks barely move it, a shot throws it), smooth
		# noise instead of a new random every frame, and it rolls too (Eiserloh, GDC 2016)
		var tr := minf(_shake, 2.5) / 2.5
		var s := tr * tr
		var n := _time * 22.0
		pos += camera.global_transform.basis * Vector3(_noise.get_noise_1d(n), _noise.get_noise_1d(n + 97.0), 0.0) * s * 0.09
		look_off = Vector3(_noise.get_noise_1d(n + 31.0), _noise.get_noise_1d(n + 57.0), 0.0) * s * 0.05
		roll += _noise.get_noise_1d(n + 211.0) * s * 0.09
		_shake = maxf(_shake - real * 2.2, 0.0)
	camera.fov = clampf(_cam_fov - _punch, 20.0, 80.0)
	camera.look_at_from_position(pos, _cam_look + drift * 0.3 + look_off)
	camera.rotate_object_local(Vector3.FORWARD, roll)
	_sync_cards_cam()


var _kick := Vector3.ZERO        # camera-local offset of the last knock
var _kick_vel := Vector3.ZERO
var _punch := 0.0                # fov taken off by a zoom punch (degrees)
var _punch_vel := 0.0
var _noise := FastNoiseLite.new()
var _last_us := 0


## Seconds since the last frame on the wall clock (a hit-stop freezes delta, not the camera).
func _real_dt() -> float:
	var now := Time.get_ticks_usec()
	var d := 0.016 if _last_us == 0 else float(now - _last_us) / 1000000.0
	_last_us = now
	return d


## A knock on the camera: thrown `dir` (camera-local, metres) and sprung back.
func kick(dir: Vector3) -> void:
	_kick_vel += dir * 16.0


## A quick zoom in that springs back (degrees of fov).
func punch(deg: float) -> void:
	_punch_vel += deg * 16.0


## The pace of the whole table (the round replays run quicker than life: frenetic). Whatever
## slows time for a moment (a hit-stop) goes back to this, not to 1.
var base_time_scale := 1.0
## Everything freezes for a few frames on an impact (the time is real, so it never sticks).
var _stop_until := 0
func hitstop(seconds: float) -> void:
	var until := Time.get_ticks_usec() + int(seconds * 1000000.0)
	if until <= _stop_until:
		return
	var was_stopped := _stop_until > Time.get_ticks_usec()
	_stop_until = until
	if was_stopped:
		return
	Engine.time_scale = 0.03
	# (a SceneTree timer, not this node's frames: if the duel leaves the tree mid-stop, the
	# coroutine used to die there and the whole game stayed at 3% speed, music and all)
	var tree := Engine.get_main_loop() as SceneTree
	while Time.get_ticks_usec() < _stop_until:
		await tree.process_frame
	Engine.time_scale = base_time_scale


## A blow on the table: the camera jolts toward it, a hit-stop, trauma. 0..1+ strength.
func impact(strength: float, toward := Vector3(0, -1, 0), sound := true) -> void:
	shake(0.5 + strength * 0.8)
	kick(toward.normalized() * 0.035 * strength)
	punch(1.2 * strength)       # (a big FOV punch on every card read as yet another zoom)
	hitstop(0.045 + 0.06 * strength)
	_lamp_kick = maxf(_lamp_kick, 0.4 * strength)
	if sound:
		_sfx(CARD_SLAM, -9.0 + 7.0 * strength, 1.1 - 0.15 * strength)


## Turns to look at something, holds, then settles back on the table.
func focus(pos: Vector3, look: Vector3, fov: float, hold: float) -> void:
	_focus_token += 1
	var token := _focus_token
	_want_pos = pos
	_want_look = look
	_want_fov = fov
	await get_tree().create_timer(hold + 0.6).timeout
	if token == _focus_token:
		_want_pos = CAMERA_AT
		_want_look = LOOK_AT
		_want_fov = 50.0


## The deal: down onto the felt between his hand and your side, so every card's flight reads.
func focus_deal(hold := 1.0) -> void:
	focus(CAMERA_AT + Vector3(0.0, -0.1, -0.22), Vector3(0.04, TABLE_TOP + 0.05, 0.28), 42.0, hold)


func focus_pile(hold := 1.0) -> void:
	focus(CAMERA_AT + Vector3(0.0, -0.06, -0.16), LOOK_AT.lerp(PILE, 0.65), 38.0, hold)


func focus_rival(hold := 1.2) -> void:
	focus(CAMERA_AT + Vector3(0.01, -0.02, -0.18), LOOK_AT.lerp(Vector3(0.0, 1.05, -0.2), 0.7), 36.0, hold)


## Right in his face: a hard push in (threats, a steal, the gun).
func focus_menace(hold := 1.0) -> void:
	focus(CAMERA_AT + Vector3(0.0, -0.04, -0.34), LOOK_AT.lerp(Vector3(0.0, 1.12, -0.2), 0.85), 30.0, hold)


func shake(strength := 1.0) -> void:
	_shake = maxf(_shake, strength)


func _hanging_lamp(at: Vector3) -> Node3D:
	var lamp := Node3D.new()
	lamp.position = at
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#2a2622")
	metal.roughness = 0.6
	var parts := []
	var shade := CylinderMesh.new()
	shade.top_radius = 0.035
	shade.bottom_radius = 0.17
	shade.height = 0.13
	parts.append([shade, Vector3(0, 0.07, 0), metal])
	var cord := CylinderMesh.new()
	cord.top_radius = 0.006
	cord.bottom_radius = 0.006
	cord.height = 1.4
	parts.append([cord, Vector3(0, 0.83, 0), metal])
	var bulb := SphereMesh.new()
	bulb.radius = 0.035
	bulb.height = 0.07
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#fff2c8")
	glow.emission_enabled = true
	glow.emission = Color("#ffd890")
	glow.emission_energy_multiplier = 5.0
	parts.append([bulb, Vector3(0, 0.0, 0), glow])
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.position = p[1]
		mi.material_override = p[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(mi)
	return lamp


## A card hits the pile: a ring of its color spreads over the table and dust puffs up.
var _streak := 0
var _streak_at := 0


func land_fx(card: Card) -> void:
	var col: Color = ACTIVE_COLORS.get(card.color, Color("#e2b44a"))
	# the slam: plain numbers knock, action cards hit the wood hard; a run of your cards in one
	# turn climbs in pitch (a streak), and the card squashes into the wood and springs back
	var now := Time.get_ticks_msec()
	_streak = _streak + 1 if now - _streak_at < 3500 else 0
	_streak_at = now
	impact(0.6 if card.kind == Card.Kind.NUMBER else 1.1, Vector3(0, -1, 0), false)
	# (a dry paper-on-wood slap, card_place.wav: the old heavy knock did not sound like a card)
	_sfx(CARD_PLACE, -4.0, 1.0 + 0.1 * mini(_streak, 5))
	if _pile_root != null and _pile_root.get_child_count() > 0:
		var top := _pile_root.get_child(_pile_root.get_child_count() - 1) as Node3D
		var base := top.scale
		top.scale = base * Vector3(1.28, 1.0, 1.28)
		create_tween().tween_property(top, "scale", base, 0.28).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# (no coloured ring on the wood: the user did not like it)
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.amount = 18
	dust.lifetime = 0.7
	dust.explosiveness = 0.95
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 80.0
	dust.initial_velocity_min = 0.12
	dust.initial_velocity_max = 0.3
	dust.gravity = Vector3(0, -0.15, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.0
	var dm := QuadMesh.new()
	dm.size = Vector2(0.018, 0.018)
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dmat.albedo_color = Color(0.95, 0.85, 0.65, 0.6)
	dm.material = dmat
	dust.mesh = dm
	dust.position = PILE + Vector3(0, 0.01, 0)
	_world.add_child(dust)
	dust.emitting = true
	get_tree().create_timer(1.2).timeout.connect(dust.queue_free)
	shake(0.35)


# ------------------------------------------------------------------ eyes
func _build_eyes() -> void:
	var head := _skeleton.find_bone("head")
	var rest := _skeleton.get_bone_global_rest(head)
	var eye_at := _skeleton.global_transform.affine_inverse() * Vector3(0.0, 1.06, -0.114)
	_eye_local = rest.affine_inverse() * Transform3D(Basis.IDENTITY, eye_at)
	_eyes = Node3D.new()
	_world.add_child(_eyes)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = Color("#fff1d0")
	glow.emission_enabled = true
	glow.emission = Color("#ffd9a0")
	glow.emission_energy_multiplier = 6.0
	# eyes: sharp wedges, inner corners pulled down = a permanent scowl
	for side: float in [-1.0, 1.0]:
		var pts := PackedVector2Array([Vector2(0.044, 0.012), Vector2(0.012, -0.004), Vector2(0.03, -0.012)])
		var eye := _flat_mesh(pts, side, glow)
		eye.name = "Eye"
		_eyes.add_child(eye)
	# grin: a wide zigzag of teeth under the eyes
	var grin := Node3D.new()
	grin.name = "Grin"
	grin.position = Vector3(-0.004, -0.046, 0.004)
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var n := 9
	for i: int in range(n + 1):
		var x := lerpf(-0.052, 0.046, float(i) / n)
		var y := 0.012 * pow(x / 0.05, 2.0) - 0.002
		top.append(Vector2(x, y))
		bottom.append(Vector2(x, y - (0.016 if i % 2 == 0 else 0.007) * (1.0 - pow(x / 0.055, 2.0) * 0.5)))
	var verts := PackedVector3Array()
	for i: int in range(n):
		for tri: Array in [[top[i], bottom[i], top[i + 1]], [top[i + 1], bottom[i], bottom[i + 1]]]:
			for v: Vector2 in tri:
				verts.append(Vector3(v.x, v.y, 0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = glow
	grin.add_child(mi)
	_eyes.add_child(grin)


func _flat_mesh(pts: PackedVector2Array, mirror: float, mat: Material) -> MeshInstance3D:
	var verts := PackedVector3Array()
	for v: Vector2 in pts:
		verts.append(Vector3(v.x * mirror, v.y, 0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func _update_eyes(delta: float) -> void:
	if _eyes == null:
		return
	var head := _skeleton.find_bone("head")
	var t := _skeleton.global_transform * _skeleton.get_bone_global_pose(head) * _eye_local
	_eyes.global_transform = Transform3D(t.basis.orthonormalized(), t.origin)
	_blink_wait -= delta
	var blink := 1.0
	if _blink_wait < 0.0:
		blink = clampf(absf(_blink_wait + 0.07) / 0.07, 0.05, 1.0)
		if _blink_wait < -0.14:
			_blink_wait = _rng.randf_range(2.0, 5.5)
	for part in _eyes.get_children():
		var node := part as Node3D
		if node.name == "Grin":
			node.scale = Vector3(lerpf(0.7, 1.2, clampf(_grin, 0.0, 1.5)), maxf(_grin, 0.02), 1.0)
		else:
			node.scale = Vector3(1.0 + maxf(_eye_open - 1.0, 0.0) * 0.3, maxf(_eye_open * blink, 0.02), 1.0)


## Holds an eye shape for a while and eases back to normal.
func _expression(open: float, hold: float) -> void:
	var t := create_tween()
	t.tween_property(self, "_eye_open", open, 0.12)
	t.tween_interval(hold)
	t.tween_property(self, "_eye_open", 1.0, 0.35)


func _grin_to(value: float, hold: float) -> void:
	var t := create_tween()
	t.tween_property(self, "_grin", value, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(hold)
	t.tween_property(self, "_grin", 1.0, 0.4)


# ------------------------------------------------------------------ player's own hands (3D)
const HAND_DEPTH := 0.34     # how far in front of the camera the held cards float
const FIST_DEPTH := 0.31     # fists are a bit closer, so they sit in front of the cards
var _hand_root: Node3D
var _hand_meshes := {}      # card instance id -> MeshInstance3D shown for that card
var _hand_xf := {}          # card instance id -> its current (smoothed) transform
var _spawn_from := {}       # card instance id -> where a card that joins the hand comes from
var _hidden_ids := {}       # cards of the hand that are being carried somewhere else
var _player_held: Node3D    # the card pinched by the player's right fist
var _held_follow := 0.0     # 0..1 from where it was picked up into the fist
var _held_arc := 0.0        # 0..1 along the hop of a drawn card (0 = no hop)
var _held_pick := Transform3D()
var _held_flip := 1.0       # 0 back to the player, 1 face to the player
var _held_scale := 1.0      # the hand is drawn small and close: carried cards shrink to match
var _fist_r := Vector3.ZERO
## Which of your hands takes the card you play ("L"/"R"): the one on that card's side
## (table_stage sets it), so the card rides in the hand that is drawn holding it.
var play_side := "R"
var _fist_vel := Vector3.ZERO
var _hand_card_h := 0.04
var _arm_mat: StandardMaterial3D
var _arm_parts := {}


func _build_player_hands() -> void:
	_hand_root = Node3D.new()
	_world.add_child(_hand_root)
	_arm_mat = StandardMaterial3D.new()
	_arm_mat.albedo_color = Color("#2a2422")
	_arm_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	_arm_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for side: String in ["L", "R"]:
		for part: String in ["upper", "fore", "thumb"]:
			var mi := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 1.0
			c.bottom_radius = 1.0
			c.height = 1.0
			c.radial_segments = 10
			mi.mesh = c
			mi.material_override = _arm_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_hand_root.add_child(mi)
			_arm_parts[side + part] = mi
		for joint: String in ["elbow", "fist", "knuckle"]:
			var mi := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 1.0
			sph.height = 2.0
			sph.radial_segments = 12
			sph.rings = 6
			mi.mesh = sph
			mi.material_override = _arm_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_hand_root.add_child(mi)
			_arm_parts[side + joint] = mi
	# (the stickman arms are gone: your hands are drawn in 2D now, table_stage.gd)
	for mi: MeshInstance3D in _arm_parts.values():
		mi.visible = false


func _limb(mi: MeshInstance3D, a: Vector3, b: Vector3, r: float) -> void:
	var y := b - a
	var x := y.cross(camera.global_basis.z)
	if x.length() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized() * r
	var z := x.cross(y).normalized() * r
	mi.global_transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)


func _ball(mi: MeshInstance3D, at: Vector3, r: Vector3) -> void:
	mi.global_transform = Transform3D(camera.global_basis * Basis.from_scale(r), at)


func _to_vp(local_pos: Vector2) -> Vector2:
	return local_pos / float(PIXEL_SHRINK)


## Called every frame by the table: mirrors the (invisible) card buttons as 3D cards
## held in front of the camera, and puts the player's stickman fists on them.
## Each card eases toward its place, so the fan closes and opens smoothly.
func update_player_hand(buttons: Array, grip_l: Vector2, grip_r: Vector2) -> void:
	if _hand_root == null:
		_build_player_hands()
	var k := 1.0 - exp(-get_process_delta_time() * 16.0)
	var to_local := get_global_transform().affine_inverse()
	var seen := {}
	for i: int in range(buttons.size()):
		var b := buttons[i] as Button
		var card: Card = b.get_meta("card", null)
		var id: int = card.get_instance_id() if card != null else -1 - i
		seen[id] = true
		var xf := to_local * b.get_global_transform()
		# (9/12: each card in front of the one before it, like a held fan, as the mouse picks
		# them: the left ones were on top and you had to aim beside the card you wanted)
		var depth := HAND_DEPTH - i * 0.0015
		var tl := camera.project_position(_to_vp(xf * Vector2.ZERO), depth)
		var tr := camera.project_position(_to_vp(xf * Vector2(b.size.x, 0)), depth)
		var bl := camera.project_position(_to_vp(xf * Vector2(0, b.size.y)), depth)
		var x_axis := tr - tl
		var y_axis := tl - bl
		var z_axis := x_axis.cross(y_axis).normalized() * 0.001
		var target := Transform3D(Basis(x_axis, y_axis, z_axis), (tr + bl) * 0.5)
		_hand_card_h = y_axis.length()
		if not _hand_meshes.has(id):
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2.ONE
			mi.mesh = q
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.layers = HAND_CARDS_LAYER
			_hand_root.add_child(mi)
			_hand_meshes[id] = mi
			_hand_xf[id] = _spawn_from.get(id, target)
			_spawn_from.erase(id)
		var now: Transform3D = (_hand_xf[id] as Transform3D).interpolate_with(target, k)
		_hand_xf[id] = now
		var mesh := _hand_meshes[id] as MeshInstance3D
		mesh.visible = i != hidden_hand_index and not _hidden_ids.has(id)
		mesh.global_transform = now
		var m := mesh.material_override as StandardMaterial3D
		m.albedo_texture = b.icon
		# the lamp barely reaches the player's side of the table
		var lit := 0.72 if not b.disabled else 0.38
		var want := Color(lit, lit * 0.94, lit * 0.86)
		m.albedo_color = m.albedo_color.lerp(want, k) if m.albedo_color.a > 0.0 and m.albedo_color != Color.WHITE else want
	for id: int in _hand_meshes.keys():
		if not seen.has(id) and not _steal_hold.has(id):
			(_hand_meshes[id] as Node).queue_free()
			_hand_meshes.erase(id)
			_hand_xf.erase(id)
	for side: String in ["L", "R"]:
		var sgn := -1.0 if side == "L" else 1.0
		var grip := grip_l if side == "L" else grip_r
		var vp_size := Vector2(viewport.size)
		var fist := camera.project_position(_to_vp(grip), FIST_DEPTH)
		if side == play_side:
			_fist_vel = _fist_vel.lerp((fist - _fist_r) / maxf(get_process_delta_time(), 0.0001), 1.0 - exp(-get_process_delta_time() * 18.0))
			_fist_r = fist
		var shoulder := camera.project_position(Vector2(vp_size.x * (0.5 + 0.3 * sgn), vp_size.y * 1.35), 0.5)
		var elbow := shoulder.lerp(fist, 0.55) + camera.global_basis.x * sgn * 0.05 - camera.global_basis.y * 0.03
		_limb(_arm_parts[side + "upper"], shoulder, elbow, 0.013)
		_limb(_arm_parts[side + "fore"], elbow, fist, 0.0115)
		_ball(_arm_parts[side + "elbow"], elbow, Vector3.ONE * 0.013)
		_ball(_arm_parts[side + "fist"], fist, Vector3(0.0145, 0.016, 0.012))
		# thumb pressed over the card edge, pointing inward
		var thumb_tip := fist + camera.global_basis.y * 0.014 - camera.global_basis.x * sgn * 0.009 + camera.global_basis.z * 0.004
		_limb(_arm_parts[side + "thumb"], fist + camera.global_basis.y * 0.004, thumb_tip, 0.0048)
		_ball(_arm_parts[side + "knuckle"], thumb_tip, Vector3.ONE * 0.005)
	_update_player_held()


## Where a card pinched by the right fist sits: just above the fist, facing the
## player, and leaning with the fist's motion (it drags through the air).
func _fist_card_pose() -> Transform3D:
	var cb := camera.global_basis
	var v := cb.inverse() * _fist_vel.limit_length(1.2)
	var b := cb * Basis(Vector3.UP, PI * (1.0 - _held_flip))
	b = b.rotated(cb.z, clampf(-v.x * 0.5, -0.4, 0.4)).rotated(cb.x, clampf(v.y * 0.4 - 0.12, -0.45, 0.3))
	var s := _held_scale
	return Transform3D(b.scaled_local(Vector3.ONE * s), _fist_r + cb.y * CARD_SIZE.y * s * 0.36 - cb.z * 0.004)


func _update_player_held() -> void:
	if _player_held == null or not is_instance_valid(_player_held):
		return
	if _held_follow <= 0.0:
		_player_held.global_transform = _held_pick
		return
	var xf := _held_pick.interpolate_with(_fist_card_pose(), _smooth(_held_follow))
	if _held_arc > 0.0:
		xf.origin += Vector3.UP * 0.14 * sin(PI * _held_arc)   # a hop, not a slide
	_player_held.global_transform = xf


func _hand_mesh_to_card(xf: Transform3D) -> Transform3D:
	# hand meshes are unit quads scaled to the card; card nodes are CARD_SIZE quads
	var x := xf.basis.x / CARD_SIZE.x
	var y := xf.basis.y / CARD_SIZE.y
	var z := xf.basis.z.normalized() * y.length()
	return Transform3D(Basis(x, y, z), xf.origin)


func _card_to_hand_mesh(xf: Transform3D) -> Transform3D:
	var x := xf.basis.x * CARD_SIZE.x
	var y := xf.basis.y * CARD_SIZE.y
	return Transform3D(Basis(x, y, xf.basis.z.normalized() * 0.001), xf.origin)


func _new_player_card(card: Card) -> Node3D:
	if _player_held != null and is_instance_valid(_player_held):
		_player_held.queue_free()
	_player_held = _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
	_unshade(_player_held, Color(0.72, 0.68, 0.62))
	_to_hand_layer(_player_held)
	_world.add_child(_player_held)
	return _player_held


func holding_wild() -> bool:
	return _wild_card != null and is_instance_valid(_wild_card)


## Keeps a card of the hand out of sight (it is on its way there).
func hide_hand_card(card: Card) -> void:
	_hidden_ids[card.get_instance_id()] = true


## The card the player is about to play stays exactly where it was in the hand,
## until the fist takes it.
func player_pick(card: Card) -> void:
	var id := card.get_instance_id()
	var node := _new_player_card(card)
	var at := camera.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.06, -HAND_DEPTH))
	if _hand_xf.has(id):
		at = _hand_mesh_to_card(_hand_xf[id])
	node.global_transform = at
	_held_pick = at
	_held_follow = 0.0
	_held_flip = 1.0
	_held_scale = at.basis.y.length()


## The fist closes on the picked card: from now on it travels with the fist.
func player_attach(dur := 0.12) -> void:
	if _player_held == null:
		return
	var t := create_tween()
	t.tween_property(self, "_held_follow", 1.0, dur)


## Draw: the fist (already over the deck) takes the top card, face down.
func player_grab_deck(card: Card, follow := true) -> void:
	_hidden_ids[card.get_instance_id()] = true
	var node := _new_player_card(card)
	var at := Transform3D(Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, PI * 0.5), DECK + Vector3(0, 0.03, 0))
	if _deck_root.get_child_count() > 0:
		at = (_deck_root.get_child(_deck_root.get_child_count() - 1) as Node3D).global_transform
		at.origin.y += 0.003
	node.global_transform = at
	_held_pick = at
	_held_follow = 0.0
	_held_flip = 0.0
	_held_scale = _hand_card_h / CARD_SIZE.y
	if follow:
		var t := create_tween()
		t.tween_property(self, "_held_follow", 1.0, 0.24)


## Draw (as you see it): the top card of the deck jumps to you by itself, in an arc, turning
## face up on the way, and lands in the fan over your right fist. No hand goes to fetch it, so
## nothing hides it in flight.
func player_draw_fly(card: Card, dur := 0.5) -> void:
	play_side = "R"
	player_grab_deck(card, false)               # a card node on the deck top, face down
	_held_arc = 0.0
	var t := create_tween().set_parallel(true)
	t.tween_property(self, "_held_follow", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "_held_arc", 1.0, dur)
	t.tween_property(self, "_held_flip", 1.0, dur * 0.6).set_delay(dur * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_sfx(CARD_PLACE, -10.0, 1.35)               # the flick off the deck
	await get_tree().create_timer(dur).timeout
	_held_arc = 0.0
	_sfx(CARD_PLACE, -5.0, 1.1)                 # and the slap into the fan
	await player_bring_to_hand(card, 0.0)


## ...brings it back to the hand, turning it over on the way, and it joins the fan.
func player_bring_to_hand(card: Card, dur: float) -> void:
	var t := create_tween()
	t.tween_interval(dur * 0.2)
	t.tween_property(self, "_held_flip", 1.0, dur * 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await get_tree().create_timer(dur).timeout
	var id := card.get_instance_id()
	if _player_held != null and is_instance_valid(_player_held):
		var xf := _card_to_hand_mesh(_player_held.global_transform)
		if _hand_xf.has(id):
			_hand_xf[id] = xf
		else:
			_spawn_from[id] = xf
		_player_held.queue_free()
	_player_held = null
	_hidden_ids.erase(id)


# ------------------------------------------------------------------ mood: lamp, tics, "it went bad"
var _lamp_pivot: Node3D
var _lamp_light: SpotLight3D
var _bulb_mat: StandardMaterial3D
var _flicker_wait := 5.0
var _flicker_left := 0.0
var _lamp_kick := 0.0
var _roll := 0.0
var _danger := 0.0          # 0 healthy .. 1 nearly dead: the image stays sick
var _fx := {"aberration": 0.0, "desaturate": 0.0, "flash": 0.0, "blackout": 0.0, "wobble": 0.0}
# rival tics: a slow wander plus sudden jerks that are held, then let go
var _tic := Vector3.ZERO     # head pitch, yaw, roll offsets (radians)
var _tic_target := Vector3.ZERO
var _tic_wait := 3.0
var _tic_hold := 0.0
var _spine_tic := 0.0


func _build_lamp() -> void:
	# pivot at the ceiling: the lamp hangs from a long cord and sways
	_lamp_pivot = Node3D.new()
	_lamp_pivot.position = Vector3(0.0, 2.98, 0.5)
	_world.add_child(_lamp_pivot)
	var lamp := _hanging_lamp(Vector3(0.0, -1.53, 0.0))
	_lamp_pivot.add_child(lamp)
	for mi in lamp.get_children():
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if m != null and m.emission_enabled:
			_bulb_mat = m
	_lamp_light = SpotLight3D.new()
	_lamp_light.light_color = Color("#fff3e0")
	_lamp_light.light_energy = 2.3
	_lamp_light.spot_range = 3.4
	_lamp_light.spot_angle = 34.0
	_lamp_light.spot_angle_attenuation = 0.6
	_lamp_light.shadow_enabled = true
	_lamp_light.light_volumetric_fog_energy = 1.2
	_lamp_light.position = Vector3(0.0, -1.56, 0.0)
	_lamp_light.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_lamp_pivot.add_child(_lamp_light)


func _update_lamp(delta: float) -> void:
	if _lamp_pivot == null:
		return
	# slow, uneven sway; a kick (gunshot) makes it swing harder for a while
	_lamp_kick = maxf(_lamp_kick - delta * 0.25, 0.0)
	var amp := 0.035 + _lamp_kick * 0.12
	_lamp_pivot.rotation = Vector3(sin(_time * 0.71) * amp * 0.6, 0.0, sin(_time * 0.93 + 0.4) * amp)
	# every few seconds the bulb fails: a burst of drops, sometimes a full blackout
	var level := 1.0 - 0.04 * sin(_time * 37.0) * sin(_time * 3.1)
	_flicker_wait -= delta
	if _flicker_wait <= 0.0:
		_flicker_left = _rng.randf_range(0.25, 0.9)
		_flicker_wait = _rng.randf_range(4.0, 12.0)
	if _flicker_left > 0.0:
		_flicker_left -= delta
		if _rng.randf() < 0.45:
			level = _rng.randf_range(0.0, 0.35)
	_lamp_light.light_energy = 2.3 * level
	if _bulb_mat != null:
		_bulb_mat.emission_energy_multiplier = 5.0 * level
		_bulb_mat.albedo_color = Color("#fff2c8") * maxf(level, 0.25)


func _update_tics(delta: float) -> void:
	_tic_wait -= delta
	if _tic_hold > 0.0:
		_tic_hold -= delta
		if _tic_hold <= 0.0:
			_tic_target = Vector3.ZERO
	elif _tic_wait <= 0.0:
		_tic_wait = _rng.randf_range(2.5, 7.0)
		_tic_hold = _rng.randf_range(0.4, 1.6)
		# a sudden, uncomfortable head tilt / snap toward the player
		_tic_target = Vector3(_rng.randf_range(-0.18, 0.12), _rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.3, 0.3))
		if _rng.randf() < 0.3:
			_spine_tic = _rng.randf_range(-0.08, 0.1)
	# jerks in fast, eases out slowly
	var speed := 22.0 if _tic_hold > 0.0 else 1.6
	_tic = _tic.lerp(_tic_target, 1.0 - exp(-delta * speed))
	_spine_tic = lerpf(_spine_tic, 0.0, 1.0 - exp(-delta * 0.8))


func _apply_tics() -> void:
	# runs after the AnimationPlayer has posed the skeleton: adds the tics on top
	if _skeleton == null:
		return
	var wander := Vector3(sin(_time * 0.37) * 0.04, sin(_time * 0.23 + 1.0) * 0.06, sin(_time * 0.29 + 2.0) * 0.05)
	var head := _skeleton.find_bone("head")
	var neck := _skeleton.find_bone("neck")
	var spine := _skeleton.find_bone("spine")
	_hit_v += (-_hit_x * 90.0 - _hit_v * 9.0) * _dt
	_hit_x += _hit_v * _dt
	var t := _tic + wander + Vector3(GAZE_PITCH, 0.0, GAZE_ROLL) * _gaze_down + Vector3(0.0, 0.45 * _hit_side, 0.22 * _hit_side) * _hit_x
	if head >= 0:
		_skeleton.set_bone_pose_rotation(head, _skeleton.get_bone_pose_rotation(head) * Quaternion.from_euler(t * 0.6))
	if neck >= 0:
		_skeleton.set_bone_pose_rotation(neck, _skeleton.get_bone_pose_rotation(neck) * Quaternion.from_euler(t * 0.4))
	if spine >= 0:
		_skeleton.set_bone_pose_rotation(spine, _skeleton.get_bone_pose_rotation(spine) * Quaternion.from_euler(Vector3(_spine_tic + GAZE_LEAN * _gaze_down - signf(GAZE_LEAN) * 0.22 * _hit_x, 0, 0.08 * _hit_side * _hit_x)))
	# leaning over you: he comes across the table, face close to yours
	if _rival != null:
		if _rival_home == Vector3.INF:
			_rival_home = _rival.position
		_rival.position = _rival_home + GAZE_REACH * _gaze_down - GAZE_REACH.normalized() * 0.07 * _hit_x


func _update_fx(delta: float) -> void:
	var m := material as ShaderMaterial
	if m == null:
		return
	var sick := _danger * (0.7 + 0.3 * sin(_time * 2.3))
	m.set_shader_parameter("aberration", _fx["aberration"] + sick * 0.004)
	m.set_shader_parameter("desaturate", clampf(_fx["desaturate"] + _danger * 0.45, 0.0, 1.0))
	m.set_shader_parameter("flash", _fx["flash"])
	m.set_shader_parameter("blackout", clampf(_fx["blackout"] + _stage_dark, 0.0, 1.0))
	m.set_shader_parameter("wobble", _fx["wobble"] + sick * 0.25)
	_roll = lerpf(_roll, 0.0, 1.0 - exp(-delta * 1.2))


func _fx_to(key: String, peak: float, rise: float, fall: float) -> void:
	var t := create_tween()
	t.tween_method(func(v: float) -> void: _fx[key] = v, _fx[key], peak, rise)
	t.tween_method(func(v: float) -> void: _fx[key] = v, peak, 0.0, fall).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


## The player gets shot: white-hot flash, the image splits and drains of color,
## the camera rolls and staggers, then everything slowly comes back.
## Shot: you fall forward onto the table. The camera drops to the wood, turned on its side
## (your cheek on the boards), with a thud; from down there you look up at him across the
## table: he leans in over you, grinning down. Stays until player_unfall().
var _lie_roll := 0.0


## When he beats you (the Devil): no shot. He reaches across the table, slow, palm up, looking
## at you; your soul comes out of you, a trembling ember, and floats over into his palm; his
## fist closes on it (a flash, the room jumps) and he draws it in to his chest, grinning.
func rival_take_soul() -> void:
	if _arm == null or rival_kind != "diablo":
		await rival_shoot()
		return
	while _arm_busy:
		await get_tree().process_frame
	_arm_busy = true
	if _deck_in_hand:
		await deal_end()
	if _current != "idle":
		_play("idle", 0.3)
	focus(CAMERA_AT + Vector3(0.0, 0.0, -0.1), LOOK_AT.lerp(Vector3(0.05, TABLE_TOP + 0.2, 0.45), 0.4), 42.0, 4.5)
	var open := _hand_turn(Vector3(-0.15, 0.2, 1.0), Vector3(0.05, 1.0, -0.15))
	var rise := Vector3(0.24, TABLE_TOP + 0.18, 0.2)
	var reach := Vector3(0.05, TABLE_TOP + 0.19, 0.5)
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_DOWN
	_arm.grip = 0.1
	_arm.thumb_push = 0.0
	devil_look = LOOK_YOU
	_expression(0.4, 3.0)
	_grin_to(1.5, 2.0)
	_arm_fn = func() -> Array: return [rise, open]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	# out over the table toward you, slow (he has all the time in the world)
	await _arm_path([[rise, open], [reach, open]], 0.75, "out")
	_arm_fn = func() -> Array: return [reach + Vector3(0, sin(_time * 2.2) * 0.003, 0), open]
	# your soul: an ember that leaves you (low in front of you), trembling, and floats to him
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	orb.mesh = sm
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.albedo_color = Color(1.0, 0.85, 0.55)
	orb.material_override = om
	_world.add_child(orb)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.55, 0.2)
	glow.omni_range = 0.45
	glow.light_energy = 0.0
	orb.add_child(glow)
	var trail := CPUParticles3D.new()
	trail.amount = 40
	trail.lifetime = 0.6
	trail.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.006, 0.006)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.vertex_color_use_as_albedo = true
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = qm
	trail.mesh = q
	trail.spread = 180.0
	trail.gravity = Vector3(0, 0.12, 0)
	trail.initial_velocity_min = 0.01
	trail.initial_velocity_max = 0.05
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.9, 0.6, 1.0))
	g.set_color(1, Color(0.7, 0.15, 0.04, 0.0))
	trail.color_ramp = g
	orb.add_child(trail)
	trail.emitting = true
	var from := camera.global_transform * Vector3(0.0, -0.16, -0.42)
	orb.global_position = from
	orb.scale = Vector3.ONE * 0.01
	_sfx(STEAL_RIP, -10.0, 0.45)
	t = create_tween().set_parallel()
	t.tween_property(orb, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(glow, "light_energy", 1.4, 0.5)
	await t.finished
	# it trembles, held back a moment...
	var hold := create_tween()
	hold.tween_method(func(_u: float) -> void:
		orb.global_position = from + Vector3(_rng.randf_range(-0.003, 0.003), _rng.randf_range(-0.003, 0.003), 0.0), 0.0, 1.0, 0.6)
	await hold.finished
	# ...and goes: an arc over the table into his palm, slow, then faster as it nears him
	var st := {"u": 0.0}
	t = create_tween()
	t.tween_method(func(u: float) -> void:
		var palm := _palm_xf()
		var to := palm.origin + palm.basis.z * 0.025
		var e := u * u * (3.0 - 2.0 * u)
		orb.global_position = from.lerp(to, e) + Vector3.UP * sin(u * PI) * 0.08, 0.0, 1.0, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await t.finished
	# the fist closes on it: a flash, the room jumps, the light dies in his hand
	create_tween().tween_property(_arm, "grip", 1.0, 0.12)
	hitstop(0.08)
	shake(1.4)
	punch(2.5)
	_lamp_kick = 1.0
	_grin_flare = 1.0
	_sfx(CARD_SLAM, -3.0, 0.5)
	t = create_tween().set_parallel()
	t.tween_property(orb, "scale", Vector3.ONE * 0.01, 0.18)
	t.tween_property(glow, "light_energy", 0.0, 0.3)
	trail.emitting = false
	await get_tree().create_timer(0.2).timeout
	# drawn in to his chest, the fist closed on it; he looks at you over it
	var chest := Vector3(0.12, TABLE_TOP + 0.3, 0.12)
	var fist := _hand_turn(Vector3(-0.5, 0.6, 0.6), Vector3(-0.6, -0.4, 0.7))
	orb.visible = false
	await _arm_path([[reach, open], [reach.lerp(chest, 0.5) + Vector3(0, 0.03, 0), fist], [chest, fist]], 0.7, "in_out")
	_arm_fn = func() -> Array: return [chest + Vector3(0, sin(_time * 1.8) * 0.003, 0), fist]
	await get_tree().create_timer(0.5).timeout
	get_tree().create_timer(1.0).timeout.connect(orb.queue_free)
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.6).set_delay(0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.finished.connect(func() -> void:
		_arm_fn = Callable()
		devil_look = Vector3.INF
		_arm.grip = 0.0
		_arm.pole = ELBOW_OUT
		_arm_busy = false)


func player_fall() -> void:
	MusicDirector.stop(3.0)            # the shot: the music dies with you
	var head := _bone_pos("head")
	# your cheek on the near edge of the table: low, on your side, looking across at him
	var lie_at := Vector3(0.06, TABLE_TOP + 0.06, 1.08)
	# (framed a little low and tight: the lamp overhead, seen from below, read as a bullet hole)
	stage_shot(lie_at, head + Vector3(0, -0.14, 0), 46.0)
	stage_player_arms(false)        # (your cards fell with you: no fan floating in the air)
	var t := create_tween()
	t.tween_property(self, "_lie_roll", 1.32, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	# the thud on the wood
	_shake = maxf(_shake, 1.6)
	kick(Vector3(0, -0.02, 0))
	_sfx(CARD_SLAM, -2.0, 0.45)
	_fx_to("blackout", 0.35, 0.05, 1.5)
	t = create_tween()
	t.tween_property(self, "_lie_roll", 1.22, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.6).timeout
	if _gun_busy:
		await get_tree().create_timer(0.4).timeout
	# he leans over the table and looks DOWN at you lying there, head cocked (mocking), and
	# wags a finger at you while he talks (no frozen clip: he stays alive, his arms on him)
	_expression(0.6, 2.5)
	_grin_to(1.8, 2.5)
	_grin_flare = 0.7
	_leaning_over = true
	create_tween().tween_property(self, "_gaze_down", 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# a mocking farewell: his hand to the brim of his hat and a nod down at you (the greeting
	# he gave you when you sat down)
	await get_tree().create_timer(0.35).timeout
	# the game is over: he tosses his cards face down on the table (a free hand for his hat)
	await _rival_toss_fan()
	if _leaning_over and _anim.has_animation(_anim_name("greet")):
		_play("greet", 0.5)
		var clip := _anim.get_animation(_anim_name("greet"))
		await _at(maxf(clip.length - 1.1, clip.length * 0.6))
		if _current == "greet":
			_play("idle", 1.1)
	await get_tree().create_timer(0.5).timeout


## His fan leaves his hand: the cards land face down, spread, on the table in front of him.
func _rival_toss_fan() -> void:
	if _fan == null or not _fan.visible or _hand_count <= 0:
		return
	var from := _fan.global_transform
	_fan.visible = false
	for i: int in range(mini(_hand_count, 6)):
		var c := _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
		_world.add_child(c)
		c.global_transform = from
		var land := Vector3(-0.12 + i * 0.035 + _rng.randf_range(-0.01, 0.01), TABLE_TOP + 0.002 + i * 0.0012, 0.08 + _rng.randf_range(-0.02, 0.02))
		var flat := Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, -PI * 0.5)
		var q0 := from.basis.orthonormalized().get_rotation_quaternion()
		var q1 := flat.get_rotation_quaternion()
		var t := create_tween()
		t.tween_interval(i * 0.03)
		t.tween_method(func(u: float) -> void:
			var p := from.origin.lerp(land, u) + Vector3.UP * sin(u * PI) * 0.05
			c.global_transform = Transform3D(Basis(q0.slerp(q1, u)), p), 0.0, 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_dropped_cards.append(c)
	_sfx(CARD_PLACE, -6.0, 0.9)
	await get_tree().create_timer(0.45).timeout


## His free hand over the table toward you, index up, wagging side to side ("tsk, tsk"), with
## pauses, for as long as you lie there.
func _wag_at_you() -> void:
	while _arm_busy:
		await get_tree().process_frame
	if _arm == null or not _leaning_over:
		return
	_arm_busy = true
	var at := Vector3(0.2, TABLE_TOP + 0.13, 0.36)       # (by his side, not over his face)
	var base := _hand_turn(Vector3(-0.15, 0.95, 0.2), Vector3(0.0, -0.2, 0.98))
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_DOWN
	_arm.tap_bend = 0.0               # (index straight up, the rest curled: tap_bend's hand)
	_arm.tap_curl = 2.6               # (a fist round the finger)
	var wag := {"a": 0.0}
	_arm_fn = func() -> Array: return [at, Basis(Vector3.FORWARD, float(wag["a"])) * base]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	while _leaning_over and is_inside_tree():
		for k: int in range(3):
			t = create_tween()
			t.tween_method(func(v: float) -> void: wag["a"] = v, -0.35, 0.35, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			t.tween_method(func(v: float) -> void: wag["a"] = v, 0.35, -0.35, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await t.finished
			if not _leaning_over:
				break
		t = create_tween()
		t.tween_method(func(v: float) -> void: wag["a"] = v, -0.35, 0.0, 0.2)
		await get_tree().create_timer(1.4).timeout
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.5)
	await t.finished
	_arm.tap_bend = -1.0
	_arm.tap_curl = 1.15
	_arm.pole = ELBOW_OUT
	_arm_fn = Callable()
	_arm_busy = false


var _gaze_down := 0.0           # 0..1: he leans over and looks down at you on the table
const GAZE_PITCH := 0.45
const GAZE_ROLL := 0.22
const GAZE_LEAN := 0.42
const GAZE_REACH := Vector3(0.0, -0.06, 0.16)   # his whole body slides over the table toward you
var _rival_home := Vector3.INF
var _leaning_over := false


func player_unfall() -> void:
	if _lie_roll == 0.0:
		return          # (never fell: leave whatever shot a cutscene has set)
	_lie_roll = 0.0
	_leaning_over = false
	_gaze_down = 0.0
	for c: Node3D in _dropped_cards:
		if is_instance_valid(c):
			c.queue_free()
	_dropped_cards.clear()
	if _fan != null and not _stage_rival_hidden:
		_fan.visible = true
	stage_release()


func player_hit(strength := 1.0) -> void:
	_fx_to("flash", 0.85 * strength, 0.03, 0.35)
	_fx_to("aberration", 0.018 * strength, 0.05, 1.6)
	_fx_to("desaturate", 0.9 * strength, 0.05, 2.2)
	_fx_to("wobble", 1.0 * strength, 0.05, 1.8)
	_fx_to("blackout", 0.55 * strength, 0.25, 0.9)
	_roll = _rng.randf_range(0.12, 0.2) * (1.0 if _rng.randf() < 0.5 else -1.0) * strength
	_shake = maxf(_shake, 2.5 * strength)
	# thrown back by the blast: the head snaps back and the world goes wide for a beat
	kick(Vector3(_rng.randf_range(-0.02, 0.02), 0.03, 0.12) * strength)
	punch(-9.0 * strength)
	hitstop(0.12 * strength)
	_lamp_kick = 1.0
	_flicker_left = 0.6


## How close to death the player is (0..1); the picture stays sick while it is high.
func set_danger(value: float) -> void:
	var t := create_tween()
	t.tween_property(self, "_danger", clampf(value, 0.0, 1.0), 0.8)


# ------------------------------------------------------------------ wild color choice (3D)
## While choosing a Wild's color, the card hangs in front of the player's face and
## four plain color slabs float under it. Everything is camera-local 3D, so it gets
## the same fat pixels and dithering as the rest of the scene.
const WILD_COLORS := [Card.CardColor.RED, Card.CardColor.YELLOW, Card.CardColor.GREEN, Card.CardColor.BLUE]
var hidden_hand_index := -1
var _wild_card: Node3D
var _wild_slabs: Array[MeshInstance3D] = []
var _wild_hover := -1
var _wild_start := Vector3.ZERO
var _wild_jitter_wait := 0.0
var _wild_tint := Color.WHITE


func _unshade(node: Node3D, tint: Color) -> void:
	for mi in node.get_children():
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = tint


func wild_show(from_screen: Vector2, hand_index: int) -> void:
	wild_clear()
	hidden_hand_index = hand_index
	var wild := Card.new(Card.CardColor.WILD, Card.Kind.WILD)
	_wild_card = _card_node(CardViewScript.face_for(wild), CardViewScript.back_texture())
	_to_hand_layer(_wild_card)
	_unshade(_wild_card, Color(0.85, 0.82, 0.78))
	camera.add_child(_wild_card)
	_wild_start = camera.to_local(camera.project_position(from_screen / float(PIXEL_SHRINK), 0.34))
	_wild_card.position = _wild_start
	_wild_card.rotation = Vector3(0.3, 0.0, 0.4)
	var t := create_tween().set_parallel(true)
	t.tween_property(_wild_card, "position", Vector3(0.0, 0.035, -0.29), 0.45).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(_wild_card, "rotation", Vector3(0.0, 0.0, -0.04), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# (the colors to pick are a 2D UI over everything now: WildPicker)


## Which color slab is under this screen point (-1 if none).
func wild_pick(screen: Vector2) -> int:
	var best := -1
	var best_d := 46.0
	for i: int in range(_wild_slabs.size()):
		var p := camera.unproject_position(_wild_slabs[i].global_position) * float(PIXEL_SHRINK)
		var d := p.distance_to(screen)
		if d < best_d:
			best_d = d
			best = i
	return best


func wild_hover(i: int) -> void:
	_wild_hover = i


func _update_wild(delta: float) -> void:
	if _wild_card == null or not is_instance_valid(_wild_card):
		return
	_wild_jitter_wait -= delta
	var jump := _wild_jitter_wait <= 0.0
	if jump:
		_wild_jitter_wait = _rng.randf_range(0.03, 0.08)
	for i: int in range(_wild_slabs.size()):
		var slab := _wild_slabs[i]
		var base := Vector3(-0.054 + i * 0.036, -0.058, -0.27)
		var m := slab.material_override as StandardMaterial3D
		var col: Color = ACTIVE_COLORS[WILD_COLORS[i]]
		if i == _wild_hover:
			# erratic tremble: snaps to a new offset at uneven intervals
			if jump:
				slab.position = base + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * 0.0026 + Vector3(0, 0.006, 0.008)
				slab.rotation = Vector3(0, 0, _rng.randf_range(-0.3, 0.3))
			slab.scale = slab.scale.lerp(Vector3.ONE * 1.35, 0.3)
			m.albedo_color = col * 1.25
		else:
			slab.position = slab.position.lerp(base, 0.3)
			slab.rotation = Vector3.ZERO
			slab.scale = slab.scale.lerp(Vector3.ONE * (0.82 if _wild_hover >= 0 else 1.0), 0.3) if slab.scale.x > 0.5 else slab.scale
			m.albedo_color = col * (0.45 if _wild_hover >= 0 else 0.75)
	var want := Color(0.85, 0.82, 0.78)
	if _wild_hover >= 0:
		want = want.lerp(ACTIVE_COLORS[WILD_COLORS[_wild_hover]], 0.35)
	_wild_tint = _wild_tint.lerp(want, 0.2)
	_unshade(_wild_card, _wild_tint)
	_wild_card.position += Vector3(sin(_time * 1.7), sin(_time * 1.3), 0) * 0.00004


## The color is chosen: the card is stained with it and the slabs fall away.
func wild_choose(i: int) -> void:
	_wild_hover = i
	var col: Color = ACTIVE_COLORS[WILD_COLORS[i]]
	_wild_tint = Color(0.85, 0.82, 0.78).lerp(col, 0.6)
	for slab in _wild_slabs:
		var t := create_tween()
		t.tween_property(slab, "scale", Vector3.ZERO, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		t.tween_callback(slab.queue_free)
	_wild_slabs.clear()
	shake(0.3)


## Put the card back in the hand.
func wild_cancel() -> void:
	if _wild_card == null:
		return
	var card := _wild_card
	_wild_card = null
	for slab in _wild_slabs:
		slab.queue_free()
	_wild_slabs.clear()
	var t := create_tween().set_parallel(true)
	t.tween_property(card, "position", _wild_start, 0.35).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	t.tween_property(card, "rotation", Vector3(0.3, 0, 0.4), 0.35)
	t.chain().tween_callback(func() -> void:
		card.queue_free()
		hidden_hand_index = -1)


func wild_clear() -> void:
	if _wild_card != null and is_instance_valid(_wild_card):
		_wild_card.queue_free()
	_wild_card = null
	for slab in _wild_slabs:
		if is_instance_valid(slab):
			slab.queue_free()
	_wild_slabs.clear()
	_wild_hover = -1
	_wild_tint = Color(0.85, 0.82, 0.78)


## The player's card leaves the fist (or the Wild leaves the player's face) and
## is thrown onto the pile, in 3D, with the speed the fist had when it let go.
func player_throw(card: Card, from_screen: Vector2) -> void:
	var node: Node3D
	var launch := Vector3.ZERO
	if _wild_card != null and is_instance_valid(_wild_card):
		node = _wild_card
		_wild_card = null
		node.reparent(_world, true)
		launch = (PILE - node.global_position) * 0.6 + Vector3(0, 0.25, 0)
	elif _player_held != null and is_instance_valid(_player_held):
		node = _player_held
		_player_held = null
		launch = _fist_vel.limit_length(3.0) * 0.9 + Vector3(0, 0.3, 0)
	else:
		node = _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
		_unshade(node, Color(0.85, 0.82, 0.78))
		_world.add_child(node)
		var p := camera.project_position(from_screen / float(PIXEL_SHRINK), 0.34)
		node.global_transform = Transform3D(camera.global_basis.scaled_local(Vector3.ONE * (_hand_card_h / CARD_SIZE.y)), p)
		launch = (PILE - p) * 0.8 + Vector3(0, 0.3, 0)
	hidden_hand_index = -1
	await _fly_to_pile(node, card, node.global_transform, launch * 1.25, 0.28, _rng.randf_range(-1.6, 1.6))


var _puffed := false


func _set_held_face(face: Texture2D) -> void:
	var front := _held.get_child(0) as MeshInstance3D
	(front.material_override as StandardMaterial3D).albedo_texture = face


## A thick cloud of smoke out of his mouth, drifting up toward the lamp.
func _puff() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 34
	p.lifetime = 2.6
	p.explosiveness = 0.75
	p.direction = Vector3(0.1, 1.0, 0.6)
	p.spread = 25.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.22
	p.gravity = Vector3(0, 0.05, 0)
	p.damping_min = 0.08
	p.damping_max = 0.15
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.3))
	grow.add_point(Vector2(1, 2.2))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.8, 0.78, 0.75, 0.3))
	fade.set_color(1, Color(0.7, 0.68, 0.66, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	m.albedo_texture = puff
	q.material = m
	p.mesh = q
	_world.add_child(p)
	var head := _skeleton.find_bone("head")
	p.global_position = (_skeleton.global_transform * _skeleton.get_bone_global_pose(head)) * Vector3(0.0, 0.03, 0.12)
	p.emitting = true
	get_tree().create_timer(3.2).timeout.connect(p.queue_free)


# ------------------------------------------------------------------ cutscene staging
# Used by cutscenes (the Devil's prologue) to build the shot up line by line: the
# room starts black, the lamp comes on, the rival appears in the chair. Every normal
# duel starts from stage_reset() (rival_reset calls it), so none of this leaks.
const LAMP_COLOR := Color("#fff3e0")
## Seen from the cantina's doorway: far back, a little high, the table small.
const STAGE_WIDE_AT := Vector3(0.0, 1.62, 3.1)
const STAGE_WIDE_LOOK := Vector3(0.0, 0.9, -0.1)
## Leaning in on the rival's face.
## (off to one side and low: the lamp's cord hangs right between the seats)
const STAGE_CLOSE_AT := Vector3(0.24, 1.1, 0.8)
const STAGE_CLOSE_LOOK := Vector3(0.0, 1.06, -0.2)

var _stage_dark := 0.0         # added to the blackout: 1 = nothing to see
var _stage_rival_hidden := false
var _stage_tween: Tween


func stage_reset() -> void:
	if _stage_tween != null:
		_stage_tween.kill()
	_stage_dark = 0.0
	_stage_rival_hidden = false
	if _rival != null:
		_rival.visible = true
	if _fan != null:
		_fan.visible = true
	if _eyes != null:
		_eyes.visible = true
	if _smoke != null:
		_smoke.visible = rival_kind == "tahur"
	if _lamp_light != null:
		_lamp_light.light_color = LAMP_COLOR
	stage_release()


## 0 = the scene as usual, 1 = black. Eases over `seconds` (0: at once).
func stage_darkness(value: float, seconds := 0.0) -> void:
	if _stage_tween != null:
		_stage_tween.kill()
	if seconds <= 0.0:
		_stage_dark = value
		return
	_stage_tween = create_tween()
	_stage_tween.tween_property(self, "_stage_dark", value, seconds).set_trans(Tween.TRANS_SINE)


## Nobody in the chair (his cards, smoke and eyes go with him).
func stage_hide_rival(hidden: bool) -> void:
	_stage_rival_hidden = hidden
	_rival.visible = not hidden
	if _fan != null:
		_fan.visible = not hidden
	if _eyes != null:
		_eyes.visible = not hidden
	if _smoke != null:
		_smoke.visible = not hidden and rival_kind == "tahur"


## The lamp fails, and when it comes back he is sitting there.
func stage_appear() -> void:
	_flicker_left = 0.0
	_fx_to("blackout", 1.0, 0.08, 0.5)
	await get_tree().create_timer(0.35).timeout
	stage_hide_rival(false)
	if rival_kind == "diablo":
		# a jump scare: he is just there, all at once, the grin flaring white-hot, the room
		# jolting, and already reaching for his hat (the greeting starts the moment he's seen)
		shake(1.3)
		_fx_to("flash", 0.55, 0.02, 0.35)
		_grin_flare = 1.0
		rival_greet()
	else:
		shake(0.6)
	_flicker_left = 0.5


## A held camera position (until stage_release), eased like every other move.
func stage_shot(pos: Vector3, look: Vector3, fov := 50.0) -> void:
	_focus_token += 1
	_want_pos = pos
	_want_look = look
	_want_fov = fov


## Jumps the camera to the shot at once (the first frame of a cutscene).
func stage_cut(pos: Vector3, look: Vector3, fov := 50.0) -> void:
	stage_shot(pos, look, fov)
	_cam_pos = pos
	_cam_look = look
	_cam_fov = fov


func stage_wide() -> void:
	stage_shot(STAGE_WIDE_AT, STAGE_WIDE_LOOK, 46.0)


func stage_close() -> void:
	if _lie_roll != 0.0:
		return          # (you lie on the table: the shot stays down there, looking up at him)
	if rival_kind == "diablo":
		# he is bigger and his hat is wide: aimed at his head, from further back, so the
		# whole grin and the hat's brim fit in
		var face := _bone_pos("head") + Vector3(0.0, 0.02, 0.0)
		stage_shot(face + Vector3(0.32, 0.06, 1.55), face + Vector3(0.0, -0.08, 0.0), 40.0)
		return
	stage_shot(STAGE_CLOSE_AT, STAGE_CLOSE_LOOK, 40.0)


## Back to the player's seat at the table.
func stage_release() -> void:
	stage_shot(CAMERA_AT, LOOK_AT, 50.0)


## The player's 3D arms and held cards (they follow the screen, so they trail a moving
## camera: cutscenes keep them away until the player is dealt in).
## Your hands let go: every card of your fan drops, tumbling, onto the table in front of you
## (copies in the room's own layer, so they fall behind your raised hands and land on the wood).
func drop_player_cards() -> void:
	if _hand_root == null:
		return
	var i := 0
	for mi: MeshInstance3D in _hand_meshes.values():
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		var c := mi.duplicate() as MeshInstance3D
		_world.add_child(c)
		c.layers = 1
		var from := mi.global_transform
		c.global_transform = from
		var land := Vector3(from.origin.x * 0.8 + _rng.randf_range(-0.05, 0.05), TABLE_TOP + 0.002 + i * 0.001, minf(from.origin.z - 0.12, 1.0) + _rng.randf_range(-0.04, 0.04))
		var sx := from.basis.x.length()
		var sy := from.basis.y.length()
		# face down/up as it lands: lying flat on the wood, turned at random
		var flat := Basis(Vector3.UP, _rng.randf_range(-0.6, 0.6)) * Basis(Vector3.RIGHT, -PI * 0.5)
		var q0 := from.basis.orthonormalized().get_rotation_quaternion()
		var q1 := flat.get_rotation_quaternion()
		var dur := _rng.randf_range(0.45, 0.6)
		var delay := 0.03 * i
		var t := create_tween()
		t.tween_interval(delay)
		t.tween_method(func(u: float) -> void:
			var p := from.origin.lerp(land, u) + Vector3.UP * sin(u * PI) * 0.04
			var b := Basis(q0.slerp(q1, u)).scaled_local(Vector3(sx, sy, from.basis.z.length()))
			c.global_transform = Transform3D(b, p), 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(func() -> void: _sfx(CARD_PLACE, -14.0, _rng.randf_range(0.8, 1.0)))
		_dropped_cards.append(c)
		i += 1
	stage_player_arms(false)


var _dropped_cards: Array[Node3D] = []


func stage_player_arms(visible_now: bool) -> void:
	if _hand_root == null:
		_build_player_hands()
	_hand_root.visible = visible_now


## The lamp gone to sulphur (the prologue's "red"): something wakes up in him. Two embers open
## in the dark under his hat, his grin goes red-hot, and a yellowish smoke that smells of sulphur
## rises off the deck and the pile. The grin cools a little afterwards, but stays warm.
var _brim_eyes: Array[MeshInstance3D] = []
var _hell := 0.0
var _hell_to := 0.0
var _grin_flare := 0.0     # the jump scare: his teeth flare bright for a moment


func stage_brimstone() -> void:
	if rival_kind != "diablo" or _skeleton == null:
		return
	shake(0.35)
	_hell_to = 1.0
	get_tree().create_timer(2.2).timeout.connect(func() -> void: _hell_to = 0.55)
	# (no glowing eyes: two orange balls in the dark of his face read silly; the grin going
	# red-hot is the whole effect)
	if false:
		var head := _skeleton.find_bone("head")
		var att := BoneAttachment3D.new()
		att.bone_idx = head
		_skeleton.add_child(att)
		var hg := _skeleton.global_transform * _skeleton.get_bone_global_pose(head)
		for side: float in [-1.0, 1.0]:
			var eye := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.008
			sm.height = 0.011
			eye.mesh = sm
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.35, 0.08)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.3, 0.05)
			m.emission_energy_multiplier = 0.0
			eye.material_override = m
			eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# in the dark of his face, above the grin, toward the camera
			# (the head bone sits at the neck: the face is a quarter metre up and forward of it)
			var at := hg.origin + Vector3(side * 0.045, 0.24, 0.24)
			att.add_child(eye)
			eye.global_position = at
			_brim_eyes.append(eye)
	# (no sulphur smoke: it read as a cheap effect)
	for at: Vector3 in []:
		var smoke := CPUParticles3D.new()
		smoke.amount = 26
		smoke.lifetime = 2.6
		smoke.one_shot = true
		smoke.explosiveness = 0.25
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		smoke.emission_sphere_radius = 0.05
		smoke.direction = Vector3.UP
		smoke.spread = 25.0
		smoke.gravity = Vector3(0, 0.12, 0)
		smoke.initial_velocity_min = 0.05
		smoke.initial_velocity_max = 0.16
		smoke.scale_amount_min = 0.6
		smoke.scale_amount_max = 1.4
		var q := QuadMesh.new()
		q.size = Vector2(0.07, 0.07)
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pm.vertex_color_use_as_albedo = true
		pm.disable_fog = true
		# a soft puff, not a square
		var puff_g := Gradient.new()
		puff_g.set_color(0, Color(1, 1, 1, 1))
		puff_g.set_color(1, Color(1, 1, 1, 0))
		var puff := GradientTexture2D.new()
		puff.gradient = puff_g
		puff.fill = GradientTexture2D.FILL_RADIAL
		puff.fill_from = Vector2(0.5, 0.5)
		puff.fill_to = Vector2(0.5, 0.0)
		pm.albedo_texture = puff
		q.material = pm
		smoke.mesh = q
		var g := Gradient.new()
		g.set_color(0, Color(0.42, 0.38, 0.12, 0.0))
		g.add_point(0.2, Color(0.38, 0.34, 0.1, 0.22))
		g.set_color(1, Color(0.18, 0.16, 0.08, 0.0))
		smoke.color_ramp = g
		_world.add_child(smoke)
		smoke.global_position = at + Vector3(0, 0.02, 0)
		smoke.emitting = true
		get_tree().create_timer(4.0).timeout.connect(smoke.queue_free)


func _update_brimstone(delta: float) -> void:
	_hell = move_toward(_hell, _hell_to, delta * (1.6 if _hell_to > _hell else 0.4))
	_grin_flare = move_toward(_grin_flare, 0.0, delta * 1.4)
	if _devil_mat != null:
		_devil_mat.set_shader_parameter("hell", _hell)
		_devil_mat.set_shader_parameter("teeth_glow", 0.6 + 3.0 * _grin_flare * _grin_flare)
	var flick := 0.8 + 0.2 * sin(_time * 17.0) * sin(_time * 5.3)
	for e: MeshInstance3D in _brim_eyes:
		# the eyes only at the height of it: as the grin cools to warm they close again
		var open_ := smoothstep(0.62, 0.95, _hell)
		(e.material_override as StandardMaterial3D).emission_energy_multiplier = 5.0 * open_ * flick
		e.scale = Vector3.ONE * (0.4 + 0.6 * open_)
		e.visible = open_ > 0.02


func stage_lamp_tint(color: Color, seconds := 1.5) -> void:
	if _lamp_light != null:
		create_tween().tween_property(_lamp_light, "light_color", color, seconds)


func _apply_stage_hidden() -> void:
	if not _stage_rival_hidden:
		return
	_rival.visible = false
	if _fan != null:
		_fan.visible = false
	if _held != null:
		_held.visible = false
	if _eyes != null:
		_eyes.visible = false


## Where his head is on screen (for the speech bubble's tail), or Vector2.INF when he can't be
## seen (hidden by a cutscene, or behind the camera).
func head_bubble_pos() -> Vector2:
	if _skeleton == null or _rival == null or not _rival.visible or _stage_rival_hidden:
		return Vector2.INF
	var p := _bone_pos("head") + Vector3(0.0, 0.22, 0.0)
	if camera.is_position_behind(p):
		return Vector2.INF
	return global_position + camera.unproject_position(p) * float(PIXEL_SHRINK)



# ------------------------------------------------------------------ the Devil's revolver
## It never pops in or out of his hand: it lies on the table by his left hand the whole duel.
## To shoot he takes it up with the IK hand (palm down on the grip, the fingers close), brings it
## up in an arc to point it at you, holds it there a beat (the hammer clicks back), fires (the
## muzzle jumps, the hand kicks back and settles) and, after a moment with the barrel smoking,
## lays it back down where it was.
const GUN_REST := Vector3(0.34, TABLE_TOP + 0.017, 0.4)
const GUN_FWD := Vector3(-0.8, 0.0, 0.6)        # the barrel on the table: toward the middle, at you
var _gun_in_hand := false
var _gun_busy := false
var _arm_busy := false
var _recoil := 0.0
const HAMMER := preload("res://assets/sfx/hammer_click.wav")
const CARD_SLAM := preload("res://assets/sfx/card_slam.wav")
const CARD_PLACE := preload("res://assets/sfx/card_place.wav")
const CARD_WHOOSH := preload("res://assets/sfx/card_whoosh.wav")
const STEAL_RIP := preload("res://assets/sfx/steal_rip.wav")


## The gun in his left hand: the grip in the closed fingers, the barrel along the back of the
## hand (the knuckles' line), its top on the thumb's side.
## (His gun reads small in his huge hand and huge on the table at the same size: it is drawn a
## bit smaller lying on the wood and grows a little as he lifts it, a cartoon's cheat.)
var _gun_size := 0.8
const GUN_SIZE_TABLE := 0.8
const GUN_SIZE_HAND := 1.12


func _gun_held_xf() -> Transform3D:
	var p := _palm_xf()
	var b := p.basis
	return Transform3D(Basis.looking_at(b.y, -b.x).scaled(Vector3.ONE * _gun_scale * _gun_size), p.origin + b.z * 0.012)


## Lying on its side on the wood, as his hand left it.
func _gun_rest_xf() -> Transform3D:
	var b := _hand_turn(GUN_FWD, Vector3.DOWN)
	return Transform3D(Basis.looking_at(b.y, -b.x).scaled(Vector3.ONE * _gun_scale * _gun_size), GUN_REST)


func _devil_shoot() -> void:
	_gun_busy = true
	_arm_busy = true
	if _deck_in_hand:
		await deal_end()
	if _current != "idle":
		_play("idle", 0.25)
	var grab_turn := _hand_turn(GUN_FWD, Vector3.DOWN)
	# where the palm goes so the gun (12 mm under it) sits exactly where it lies
	var grab := GUN_REST - grab_turn.z * 0.032
	var above := grab + Vector3(0, 0.07, -0.02)
	_arm.point_mode = "palm"
	_arm.thumb_push = 0.0
	_arm.grip = 0.15
	var rise := above + Vector3(-0.04, 0.05, -0.08)
	_arm.pole = ELBOW_OUT           # (elbow out: the forearm lies level and the hand can lie flat on the gun)
	_arm_fn = func() -> Array: return [rise, grab_turn]
	devil_look = GUN_REST          # his eyes go to the gun first
	# the hand comes up out of the clip and reaches for it (unhurried: he knows you can't run)...
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	# ...over it and down onto it in one movement, slowing into the contact
	await _arm_path([[rise, grab_turn], [above, grab_turn], [grab, grab_turn]], 0.36, "out")
	t = create_tween()
	t.tween_property(_arm, "grip", 0.18, 0.08)
	await t.finished
	_gun_in_hand = true
	create_tween().tween_property(self, "_gun_size", GUN_SIZE_HAND, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# (the fingers wrap the grip once it is off the wood: closed on the table they went through it)
	create_tween().tween_property(_arm, "grip", 1.0, 0.2).set_delay(0.22)
	_expression(0.35, 1.6)
	_grin_to(1.45, 1.8)
	# up in an arc, the wrist turning the barrel round to you: palm in, thumb on top
	var cam := camera.global_position
	# (the arm out along the line from his shoulder to you: the forearm already points at you,
	# so the wrist stays straight and the barrel, along his fingers, looks right down at you)
	var sh := _bone_pos("upper_arm.L")
	var aim_at := sh + (cam + Vector3(0.0, -0.08, 0.0) - sh).normalized() * 0.57
	_arm.pole = ELBOW_DOWN
	# (at you, arm out across the table: the muzzle is what you see)
	var aim_turn := _hand_turn((cam + Vector3(0.07, -0.05, 0.0) - aim_at).normalized(), Vector3(-1, 0.05, 0))
	var lift := _hand_turn(Vector3(-0.5, 0.4, 0.75), Vector3(-0.7, -0.6, 0.1))
	# up off the wood and round at you in ONE arc (the wrist turning the barrel on the way), a
	# hair past the aim and settling back onto it; his eyes leave the gun for you halfway
	var up := grab.lerp(aim_at, 0.45) + Vector3(0.03, 0.08, -0.04)
	var past := aim_at + (aim_at - grab).normalized() * 0.018 + Vector3(0, 0.01, 0)
	await _arm_path([[grab, grab_turn], [up, lift], [past, aim_turn]], 0.5, "in_out",
		{1: func() -> void: devil_look = LOOK_YOU})
	await _arm_path([[past, aim_turn], [aim_at, aim_turn]], 0.18, "out")
	# held on you: the hammer clicks back, a held breath (the gun breathes with him: never frozen)
	_recoil = 0.0
	_arm_fn = func() -> Array:
		var axis := aim_turn.y.cross(Vector3.UP).normalized()
		var kick := -aim_turn.y * 0.05 * _recoil + Vector3.UP * 0.035 * _recoil
		var breath := Vector3(sin(_time * 1.9) * 0.002, sin(_time * 2.6) * 0.0025, 0.0)
		return [aim_at + kick + breath, Basis(axis, -0.55 * _recoil) * aim_turn]
	_sfx(HAMMER, -4.0, 1.0)
	_arm.thumb_push = 1.0
	create_tween().tween_property(_arm, "thumb_push", 0.0, 0.12).set_delay(0.05)
	await get_tree().create_timer(0.55).timeout
	# BANG: the muzzle jumps up and the hand comes back
	_flash.light_energy = 6.0
	_lamp_kick = 1.0
	_gunshot()
	create_tween().tween_property(_flash, "light_energy", 0.0, 0.18)
	var r := create_tween()
	r.tween_property(self, "_recoil", 1.0, 0.035).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	r.tween_property(self, "_recoil", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rival_event.emit("fire")
	_gun_down(aim_at, aim_turn, lift, grab, grab_turn, above)


## After the shot: a beat with the barrel smoking at you, then down to the wood again.
func _gun_down(aim_at: Vector3, aim_turn: Basis, lift: Basis, grab: Vector3, grab_turn: Basis, above: Vector3) -> void:
	_gun_busy = false
	await get_tree().create_timer(0.75).timeout
	if not _gun_in_hand:
		devil_look = Vector3.INF
		_arm_busy = false
		return
	create_tween().tween_property(_arm, "grip", 0.35, 0.15).set_delay(0.35)
	create_tween().tween_property(self, "_gun_size", GUN_SIZE_TABLE, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# down in one arc (the barrel turning away from you), slowing as it meets the wood
	var mid := aim_at.lerp(grab, 0.5) + Vector3(0.03, 0.06, -0.03)
	devil_look = GUN_REST
	await _arm_path([[aim_at, aim_turn], [mid, lift], [grab + Vector3(0, 0.012, 0), grab_turn], [grab, grab_turn]], 0.6, "in_out")
	devil_look = LOOK_YOU
	_gun_in_hand = false
	_gun_size = GUN_SIZE_TABLE
	_sfx(HAMMER, -12.0, 0.6)    # the steel on the wood
	var t := create_tween().set_parallel()
	t.tween_property(_arm, "grip", 0.1, 0.15)
	t.tween_property(_arm, "weight", 0.0, 0.5).set_delay(0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# (the hand lifts off it before the clip takes it back: it does not drag across the gun)
	await _arm_path([[grab, grab_turn], [above, grab_turn]], 0.3, "out")
	await t.finished
	_arm_fn = Callable()
	devil_look = Vector3.INF
	_arm.grip = 0.0
	_arm_busy = false


## A one-shot sound from the table.
func _sfx(stream: AudioStream, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch * _rng.randf_range(0.95, 1.05)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## The Devil's hello: no hat tip. His left hand rises, hangs a beat, and comes down flat on the
## table, twice (the second harder): the room jumps with it. "Sit down."
func _devil_slam() -> void:
	if _arm_busy or _deck_in_hand:
		return
	_arm_busy = true
	# toc-toc, one finger: the hand settles just over the wood and holds still; the index knocks
	# twice. Animated by the principles: anticipation (the finger lifts first), slow-in/slow-out
	# (it speeds into the knock and eases out of the rebound), a secondary action (the wrist dips
	# with each knock), timing (the second knock quicker: a rhythm, toc-toc), follow-through
	# (the finger stays down a beat at the end before the hand leaves)
	var flat := _hand_turn(Vector3(-0.2, -0.05, 0.98), Vector3(0.0, -1.0, -0.05))
	var rest := Vector3(0.11, TABLE_TOP + TAP_PALM_H, 0.36)
	var high := rest + Vector3(0.01, 0.07, -0.03)
	_tap_dip = 0.0
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_DOWN        # (the forearm lies along the wood, the elbow down: not hanging in the air)
	_arm.tap_bend = TAP_REST
	var from := high + Vector3(0.06, 0.02, -0.1)
	_arm_fn = func() -> Array: return [from, flat]
	devil_look = LOOK_YOU         # (he knocks looking at you, not at his hand)
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await t.finished
	# out over the wood and down onto it in one arc, slowing as the palm settles
	await _arm_path([[from, flat], [high, flat], [rest, flat]], 0.3, "out")
	_arm_crisp = true             # (a quick, sharp gesture: the hand goes where it is told, no lag)
	_arm_fn = func() -> Array: return [rest + Vector3(0, _tap_dip, 0), flat]
	await get_tree().create_timer(0.05).timeout
	var beats := [[0.08, 0.045, 0.1], [0.05, 0.04, 0.1]]   # [lift, knock, rebound] seconds
	for k: int in range(2):
		var b: Array = beats[k]
		# anticipation: the finger lifts, the hand rises a hair
		t = create_tween().set_parallel()
		t.tween_property(_arm, "tap_bend", TAP_REST - 10.0, b[0]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "_tap_dip", 0.003, b[0]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await t.finished
		# the knock: speeding in, the wrist dipping with it
		t = create_tween().set_parallel()
		t.tween_property(_arm, "tap_bend", TAP_DOWN, b[1]).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		t.tween_property(self, "_tap_dip", -0.002, b[1]).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await t.finished
		_tap_strike(rest + Vector3(-0.03, -TAP_PALM_H + 0.003, 0.05), k)
		if k == 1:
			_grin_flare = 0.8
		await get_tree().create_timer(0.03).timeout
		if k == 1:
			break
		# the rebound, easing out
		t = create_tween().set_parallel()
		t.tween_property(_arm, "tap_bend", TAP_REST, b[2]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "_tap_dip", 0.0, b[2]).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		await t.finished
	_arm_crisp = false
	# follow-through: the finger rests on the wood a beat, then relaxes as the hand goes
	await get_tree().create_timer(0.25).timeout
	t = create_tween().set_parallel()
	t.tween_property(_arm, "tap_bend", TAP_REST, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_tap_dip", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(_arm, "weight", 0.0, 0.5).set_delay(0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# the hand lifts off the wood and back toward him as the clip takes over
	await _arm_path([[rest, flat], [high + Vector3(0.03, 0.0, -0.06), flat]], 0.4, "out")
	await t.finished
	devil_look = Vector3.INF
	_arm.tap_bend = -1.0
	_arm.pole = ELBOW_OUT
	_arm_fn = Callable()
	_arm.grip = 0.0
	_arm_busy = false


var _tap_dip := 0.0           # the wrist's small dip and rise with each knock (metres)


## The instant the finger hits the wood, accented so it reads like a crack of lightning with a
## clear origin (not a random flash): a hard hit-stop, the camera jerked toward the hand, the
## lamp jumping, a deep knock, and a little burst of dust off the wood right where it struck.
func _tap_strike(at: Vector3, k: int) -> void:
	var s := 0.65 + 0.35 * k
	hitstop(0.07 + 0.04 * k)
	shake(1.2 + 0.8 * k)
	kick((at - camera.global_position).normalized() * 0.05 * s)
	punch(2.0 * s)
	_lamp_kick = 1.0
	_sfx(CARD_SLAM, -4.0 + 3.0 * k, 0.75)
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.amount = 10
	dust.lifetime = 0.4
	dust.explosiveness = 1.0
	dust.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.008, 0.008)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	dust.mesh = q
	dust.direction = Vector3.UP
	dust.spread = 80.0
	dust.gravity = Vector3(0, -1.2, 0)
	dust.initial_velocity_min = 0.25
	dust.initial_velocity_max = 0.55
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.8, 0.55, 1))
	g.set_color(1, Color(0.5, 0.35, 0.2, 0))
	dust.color_ramp = g
	_world.add_child(dust)
	dust.global_position = at
	dust.emitting = true
	get_tree().create_timer(1.0).timeout.connect(dust.queue_free)
const TAP_PALM_H := 0.082     # the palm over the wood while he taps (metres)
const TAP_REST := 56.0        # the index already half bent while the hand hovers: a short knock
const TAP_DOWN := 84.0        # the index bent down this far: its tip on the wood


## The hand straight from a to b: falling (ease in) or rising off a blow (ease out).
func _arm_drop(a: Vector3, b: Vector3, turn: Basis, dur: float, rising := false) -> void:
	var st := {"u": 0.0}
	_arm_fn = func() -> Array:
		var u: float = st["u"]
		var e := 1.0 - pow(1.0 - u, 2.0) if rising else u * u * u
		return [a.lerp(b, e), turn]
	var t := create_tween()
	t.tween_method(func(u: float) -> void: st["u"] = u, 0.0, 1.0, dur)
	await t.finished


# ------------------------------------------------------------------ the steal
## Your best card, taken: the camera is pushed into his face, his left hand comes across the
## table palm up and the fingers beckon ("give it here"); the card trembles in front of you,
## is torn out with a rip, flies spinning into his palm and lies there face up for you to see;
## the fingers close on it and it goes into his fan.
var _steal_node: Node3D = null
var _steal_from := Transform3D()
var _steal_u := -1.0          # <0: not flying yet (trembling in front of you); 0..1: the flight
## Where it was in your fan, in the camera's space: the camera pushes in on his face as he
## pulls, and the card stays with your fan on screen (not left behind in the room)
var _steal_local := Transform3D()


## A card he is going to steal this round: it stays in your fan (where you can see it) until
## his hand pulls it out of there.
var _steal_hold := {}


func hold_for_steal(card: Card) -> void:
	_steal_hold[card.get_instance_id()] = true


## The held card leaves your fan: where it was (to start the pull from), or null.
func _take_held(card: Card) -> Variant:
	var id := card.get_instance_id()
	_steal_hold.erase(id)
	_hidden_ids[id] = true        # (its button stays until the table drops it: no mesh again)
	card_torn.emit.call_deferred(card)
	var at: Variant = null
	if _hand_meshes.has(id):
		at = _hand_mesh_to_card(_hand_xf[id])
		(_hand_meshes[id] as Node).queue_free()
		_hand_meshes.erase(id)
		_hand_xf.erase(id)
	return at


func rival_steal(card: Card) -> void:
	# (9/12: "me dice que me lo robó, desaparece la carta y ya": in a real game his hand was
	# often still busy (his card landing, his draw) and the steal was skipped. It waits for the
	# hand now; only if it never frees up does the card just go)
	var waited := 0
	while _arm != null and _arm_busy and waited < 480:
		await get_tree().process_frame
		waited += 1
	if _arm == null or _arm_busy:
		push_warning("rival_steal: no hand for the steal (arm %s, busy %s)" % [_arm != null, _arm_busy])
		_take_held(card)
		set_hand_count(_hand_count + 1)
		return
	_arm_busy = true
	if _current != "idle":
		_play("idle", 0.3)
	# THE PUPPETEER (not the chips' rake, not the deck's beckon): his hand goes out over the
	# table high, palm down, fingers hanging, and works invisible threads; your card shakes and
	# rises out of your fan on them. Then a dip (anticipation) and a yank of the whole arm back
	# toward him: the card is torn out, flies to his fingers, he looks at it, and it goes into
	# his fan. His body leans and turns with the arm (rival_tics reach), his eyes on your card.
	focus(CAMERA_AT + Vector3(0.0, 0.0, -0.07), LOOK_AT.lerp(Vector3(0.05, TABLE_TOP + 0.14, 0.5), 0.45), 44.0, 3.4)
	_steal_node = _card_node(CardViewScript.face_for(card), CardViewScript.back_texture())
	_world.add_child(_steal_node)
	var at := camera.global_transform * Vector3(0.06, -0.19, -0.5)
	_steal_from = Transform3D(_facing_camera(at), at)
	var was: Variant = _take_held(card)
	if was != null:
		_steal_from = was        # out of your fan, from where you saw it
	_steal_node.global_transform = _steal_from
	_steal_local = camera.global_transform.affine_inverse() * _steal_from
	_steal_u = -1.0
	_steal_lift = 0.0
	_steal_threads_k = 0.0
	devil_look = _steal_from.origin
	_held_side = "L"
	_held_flat = 0.0
	_held_turn = 0.0
	# (hanging: fingers forward and down, the palm down toward the table)
	var hang := _hand_turn(Vector3(-0.15, -0.45, 0.88), Vector3(0.05, -0.88, -0.45))
	var rise := Vector3(0.24, TABLE_TOP + 0.2, 0.2)
	var over := Vector3(0.07, TABLE_TOP + 0.27, 0.42)
	_arm.point_mode = "pinch"
	_arm.pole = ELBOW_DOWN
	_arm.grip = 0.12
	_arm.thumb_push = 0.0
	_arm_fn = func() -> Array: return [rise, hang]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	await _arm_path([[rise, hang], [over, hang]], 0.42, "out")
	# the threads: the hand bobs and drifts in small circles, the fingers work one after the
	# other; the card trembles harder and floats up out of your fan
	_grin_to(1.25, 1.0)
	_expression(0.5, 1.0)
	var work := {"t0": _time}
	_arm_fn = func() -> Array:
		var s: float = _time - float(work["t0"])
		var bob := Vector3(sin(s * 4.1) * 0.008, sin(s * 6.3) * 0.006 + s * 0.012, cos(s * 4.1) * 0.006 - s * 0.01)
		_arm.grip = 0.14 + 0.22 * (0.5 + 0.5 * sin(s * 13.0))
		return [over + bob, hang]
	t = create_tween().set_parallel()
	t.tween_property(self, "_steal_threads_k", 1.0, 0.35)
	t.tween_property(self, "_steal_lift", 1.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	var held_at := over + Vector3(0.0, 1.1 * 0.012, -1.1 * 0.01)
	# anticipation: the fingers spread, the hand dips toward you
	var dip := held_at + Vector3(-0.01, -0.035, 0.05)
	create_tween().tween_property(_arm, "grip", 0.0, 0.14)
	await _arm_path([[held_at, hang], [dip, hang]], 0.18, "in_out")
	# THE YANK: the whole arm back and up toward him, fast then slowing (the wrist leads, the
	# fingers trail), closing on the card that comes flying after it
	var trail := _hand_turn(Vector3(-0.2, -0.05, 0.98), Vector3(0.05, -0.98, -0.05))
	var pulled := Vector3(0.17, TABLE_TOP + 0.31, 0.16)
	_sfx(STEAL_RIP, -2.0)
	_sfx(CARD_WHOOSH, -6.0, 0.8)
	shake(1.3)
	kick(Vector3(0, 0, -0.05))
	create_tween().tween_property(_arm, "grip", 0.55, 0.2).set_delay(0.1)
	var ft := create_tween()
	ft.tween_property(self, "_steal_u", 1.0, 0.3).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	devil_look = Vector3.INF          # (eyes on the hand: the card follows it in)
	await _arm_path([[dip, hang], [pulled, trail]], 0.28, "out")
	# follow-through: the arm carried a little too far back, eases forward; the card arrives
	var settle := pulled + Vector3(-0.01, -0.02, 0.035)
	var upright := _hand_turn(Vector3(-0.3, 0.85, 0.3), Vector3(-0.92, -0.15, -0.35))
	var look_turn := _hand_turn(Vector3(-0.3, 0.6, 0.74), Vector3(-0.85, -0.3, -0.42))
	while _steal_u < 0.999 and ft.is_running():
		await get_tree().process_frame
	_take_card(_steal_node.global_transform, CardViewScript.face_for(card), false, 0.07)
	_steal_node.queue_free()
	_steal_node = null
	_steal_u = -1.0
	_steal_threads_k = 0.0
	impact(0.45, Vector3(0, -1, -1))
	_sfx(CARD_PLACE, -10.0, 0.9)
	await _arm_path([[pulled, trail], [settle, look_turn]], 0.3, "out")
	# he looks at what he took (the card faces him: you see its back), a breath of sway
	devil_look = _held_pose_post.origin
	_grin_to(1.4, 0.8)
	_arm_fn = func() -> Array: return [settle + Vector3(sin(_time * 2.1) * 0.003, sin(_time * 1.6) * 0.003, 0.0), look_turn]
	await get_tree().create_timer(0.38).timeout
	# into his fan: the hand carries it to beside the fan and slots it in, looking at you
	var top := _held_pose_post
	if _fan.get_child_count() > 0:
		top = (_fan.get_child(_fan.get_child_count() - 1) as Node3D).global_transform
	var at_fan := top.origin + Vector3(0.07, 0.05, 0.05)
	var near := at_fan + Vector3(0.1, -0.03, 0.07)
	_arm.pole = ELBOW_IN
	await _arm_path([[settle, look_turn], [near, upright], [at_fan, upright]], 0.5, "in_out",
		{1: func() -> void: devil_look = LOOK_YOU})
	_held_tuck = 0.0
	t = create_tween()
	t.tween_property(self, "_held_tuck", 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await t.finished
	_held_visible = false
	_held_tuck = -1.0
	set_hand_count(_hand_count + 1)
	_sfx(CARD_PLACE, -12.0, 1.1)
	create_tween().tween_property(_arm, "grip", 0.1, 0.15)
	await _arm_path([[at_fan, upright], [near, upright]], 0.2, "out")
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_arm_fn = Callable()
	devil_look = Vector3.INF
	_arm.grip = 0.0
	_arm.pole = ELBOW_OUT
	_arm_busy = false


var _steal_lift := 0.0        # 0..1 your card floats up out of your fan on his threads
var _steal_threads_k := 0.0   # 0..1 how much of the threads you see
var _steal_threads: MeshInstance3D


## (after the modifiers: the hand as drawn)
func _place_steal() -> void:
	_draw_threads()
	if _steal_node == null or not is_instance_valid(_steal_node):
		return
	if _steal_u < 0.0:
		_steal_from = camera.global_transform * _steal_local
	var cam_up := camera.global_basis.y
	# (9/12: "cuando me roba no está saliendo la animación": it rose behind your fan, which is
	# drawn over the scene, and was only seen once it flew. On the threads it goes with your
	# cards, a little in front of them, rising straight up; flying, back into the scene)
	var lifted := _steal_from.origin + cam_up * 0.055 * _steal_lift + camera.global_basis.z * 0.02
	var mask := HAND_CARDS_LAYER if _steal_u < 0.0 else 1
	for vi: Node in _steal_node.find_children("*", "VisualInstance3D", true, false):
		(vi as VisualInstance3D).layers = mask
		# (no scene light reaches your cards' layer: unshaded there, like the cards of your fan)
		# (tinted like them too, see _new_player_card)
		var m := (vi as GeometryInstance3D).material_override as BaseMaterial3D
		if m != null:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if _steal_u < 0.0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
			m.albedo_color = Color(0.72, 0.68, 0.62) if _steal_u < 0.0 else Color.WHITE
	if _steal_u < 0.0:
		# it resists: shakes on the threads, harder as it rises
		var j := 0.002 + 0.006 * _steal_lift * (0.6 + 0.4 * absf(sin(_time * 9.0)))
		var p := lifted + Vector3(_rng.randf_range(-j, j), _rng.randf_range(-j, j), 0)
		var tilt := sin(_time * 7.0) * 0.08 * _steal_lift
		_steal_node.global_transform = Transform3D(_steal_from.basis.rotated(Vector3.FORWARD, tilt + _rng.randf_range(-0.04, 0.04) * _steal_lift), p)
		return
	# torn out: an arc up over the table into his fingers, one spin about its long axis
	var to := _held_pose_post
	var u := _steal_u
	var p := lifted.lerp(to.origin, _smooth(u)) + Vector3.UP * sin(u * PI) * 0.035
	var from_b := _same_side(_steal_from, to).basis
	var q := from_b.orthonormalized().get_rotation_quaternion().slerp(to.basis.orthonormalized().get_rotation_quaternion(), _smooth(u))
	var b := Basis(q).rotated(Basis(q).y.normalized(), TAU * (1.0 - _smooth(u)))
	_steal_node.global_transform = Transform3D(b, p)


## The threads: faint ember lines from his finger tips down to the card he pulls.
func _draw_threads() -> void:
	var show := _steal_threads_k > 0.01 and _steal_node != null and is_instance_valid(_steal_node)
	if not show:
		if _steal_threads != null:
			_steal_threads.visible = false
		return
	if _steal_threads == null:
		_steal_threads = MeshInstance3D.new()
		_steal_threads.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.no_depth_test = true
		_steal_threads.material_override = m
		_steal_threads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(_steal_threads)
	_steal_threads.visible = true
	_steal_threads.global_transform = Transform3D.IDENTITY
	var im := _steal_threads.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var card := _steal_node.global_transform
	var hx := card.basis.x * CARD_SIZE.x * 0.4
	var hy := card.basis.y * CARD_SIZE.y * 0.45
	var ends := [card.origin - hx + hy, card.origin - hx * 0.3 + hy, card.origin + hx * 0.3 + hy, card.origin + hx + hy]
	var tips := ["index4.L", "middle4.L", "ring4.L", "pinky4.L"]
	for i: int in range(4):
		if _skeleton.find_bone(tips[i]) < 0:
			continue
		var a := _bone_pos(tips[i])
		var b: Vector3 = ends[i]
		var flick := 0.55 + 0.45 * sin(_time * (17.0 + i * 3.0) + i)
		var col := Color(1.0, 0.45, 0.15, 0.55 * _steal_threads_k * flick)
		# a slight sag: two segments through a low middle point
		var mid := a.lerp(b, 0.5) + Vector3.DOWN * 0.03 * (1.0 - _steal_lift * 0.7)
		im.surface_set_color(col)
		im.surface_add_vertex(a)
		im.surface_set_color(col)
		im.surface_add_vertex(mid)
		im.surface_set_color(col)
		im.surface_add_vertex(mid)
		im.surface_set_color(col)
		im.surface_add_vertex(b)
	im.surface_end()


## The Devil takes cards for himself, all with the IK hand (no clip: the old one swung the arm
## across the chest and the cards seemed to fly): the hand drops onto the deck's near edge,
## thumb on top, pinches, slides the cards off with a little lift, carries them up in an arc to
## the fan in his other hand and slots them in; then it goes back down to rest.
## The Devil does not reach for the deck: he points at it, and the cards come to him. Each one
## lifts off the deck and flies to his fan in a low arc, spinning, an ember trail behind it,
## one after another. (Reaching with the IK hand never looked right: the wrist was always bent.)
func _devil_summon(count: int) -> void:
	while _arm_busy:
		await get_tree().process_frame
	_arm_busy = true
	_fan_rising = true
	if _current != "idle":
		_play("idle", 0.4)
	# the "come here" of the whole arm, not of the fingers alone: the arm goes out toward the
	# deck in an arc (palm up, open; his body turns and he looks at it), then draws back toward
	# him as the fingers curl, and the cards fly in on that pull. Several cards: two pulls.
	var to_deck := (DECK - Vector3(0.3, 0.0, 0.2))
	to_deck.y = 0.0
	var out_fingers := (to_deck.normalized() + Vector3.UP * 0.2).normalized()
	var out_turn := _hand_turn(out_fingers, Vector3.DOWN)
	# drawn in: the forearm comes up and the wrist tips back a little (fingers higher), easy
	var in_turn := _hand_turn((out_fingers + Vector3.UP * 0.7 + Vector3(0, 0, -0.2)).normalized(), Vector3(0.1, -0.7, -0.6))
	var mid := Vector3(0.28, TABLE_TOP + 0.17, 0.14)
	var out := Vector3(0.32, TABLE_TOP + 0.15, 0.25)
	var pulled := Vector3(0.24, TABLE_TOP + 0.21, 0.1)
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_DOWN
	_arm.tap_bend = 0.0               # open hand
	_arm.tap_curl = 0.15
	devil_look = DECK
	var curl := func(v: float) -> void:
		_arm.tap_bend = 110.0 * v
		_arm.tap_curl = 0.15 + 1.25 * v
	_arm_fn = func() -> Array: return [mid, out_turn]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	# out toward the deck, slowing as it gets there (and a beat, the hand open over it)
	await _arm_path([[mid, out_turn], [out, out_turn]], 0.3, "out")
	_arm_fn = func() -> Array: return [out + Vector3(0, sin(_time * 3.0) * 0.003, 0), out_turn]
	await get_tree().create_timer(0.12).timeout
	_grin_to(1.3, 1.2)
	var pulls := mini(count, 2)
	var sent := 0
	for k: int in range(pulls):
		var n := (count - sent) if k == pulls - 1 else ceili(count / 2.0)
		# the pull: the arm draws in and the fingers curl; the cards leave the deck with it
		var ct := create_tween()
		ct.tween_method(curl, 0.0, 1.0, 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var launch := func() -> void:
			for i: int in range(n):
				_summon_card(sent + i == count - 1)
				await get_tree().create_timer(0.09).timeout
		launch.call()
		sent += n
		devil_look = _fan.global_position
		await _arm_path([[out, out_turn], [pulled, in_turn]], 0.4, "in_out")
		if k < pulls - 1:
			# open again and go back out for the rest
			devil_look = DECK
			var ot := create_tween()
			ot.tween_method(curl, 1.0, 0.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await _arm_path([[pulled, in_turn], [out, out_turn]], 0.3, "in_out")
	# the fingers loosen, the hand hangs a moment while the last card lands; then he looks at you
	var lt := create_tween()
	lt.tween_method(curl, 1.0, 0.35, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_arm_fn = func() -> Array: return [pulled + Vector3(0, sin(_time * 2.0) * 0.003, 0), in_turn]
	await get_tree().create_timer(0.45).timeout
	devil_look = LOOK_YOU
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	devil_look = Vector3.INF
	_arm.tap_bend = -1.0
	_arm.tap_curl = 1.15
	_arm.pole = ELBOW_OUT
	_arm_fn = Callable()
	_fan_rising = false
	_arm_busy = false


## One card off the top of the deck, flying to his fan with an ember trail.
func _summon_card(_last: bool) -> void:
	var from := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), DECK + Vector3(0, 0.03, 0))
	if _deck_root.get_child_count() > 0:
		from = (_deck_root.get_child(_deck_root.get_child_count() - 1) as Node3D).global_transform
		from.origin.y += 0.004
	var node := _card_node(CardViewScript.back_texture(), CardViewScript.back_texture())
	_world.add_child(node)
	node.global_transform = from
	var trail := CPUParticles3D.new()
	trail.amount = 28
	trail.lifetime = 0.35
	trail.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.01, 0.01)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	trail.mesh = q
	trail.spread = 180.0
	trail.gravity = Vector3(0, 0.1, 0)
	trail.initial_velocity_min = 0.01
	trail.initial_velocity_max = 0.04
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1.0))
	sc.add_point(Vector2(1, 0.2))
	trail.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.7, 0.3, 0.9))
	g.set_color(1, Color(0.7, 0.12, 0.04, 0.0))
	trail.color_ramp = g
	node.add_child(trail)
	trail.emitting = true
	_sfx(CARD_WHOOSH, -12.0, 1.3)
	var to_b := _fan.global_basis
	var spin := _rng.randf_range(0.8, 1.3) * TAU
	var st := {"u": 0.0}
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		var target := _fan.global_position + _fan.global_basis.y * 0.03
		var p := from.origin.lerp(target, u) + Vector3.UP * sin(u * PI) * 0.12
		var b := from.basis.slerp(to_b, u).rotated(Vector3.UP, spin * (1.0 - u))
		node.global_transform = Transform3D(b.orthonormalized().scaled(Vector3.ONE * lerpf(1.0, 0.85, u)), p), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	set_hand_count(_hand_count + 1)
	_sfx(CARD_PLACE, -14.0, 1.3)
	trail.emitting = false
	node.visible = false
	get_tree().create_timer(0.5).timeout.connect(node.queue_free)


func _devil_draw(count: int) -> void:
	while _arm_busy:
		await get_tree().process_frame
	_arm_busy = true
	if _current != "idle":
		_play("idle", 0.25)
	var from := _held_pose()
	if _deck_root.get_child_count() > 0:
		from = (_deck_root.get_child(_deck_root.get_child_count() - 1) as Node3D).global_transform
		from.origin.y += 0.003
	var edge := Vector3(DECK.x, from.origin.y + 0.008, DECK.z - 0.05)
	# the hand nearly flat over the deck, palm down, fingers forward and a little down (it slides
	# the top card off, it doesn't stab at it), the fingers loose
	# the fingers carry on the forearm's line (forward, a little inward), palm down: a straight
	# wrist (fingers sideways bent it 90 degrees: a claw), the same all the way
	var pinch := _hand_turn(Vector3(-0.6, -0.12, 0.79), Vector3(-0.05, -0.99, -0.12))
	_arm.pole = ELBOW_IN
	var over := edge + Vector3(0.02, 0.06, -0.05)
	_arm.point_mode = "pinch"
	_arm.grip = 0.3            # (a relaxed, half-open hand)
	_arm.thumb_push = 0.0
	_arm_fn = func() -> Array: return [over, pinch]
	# in from wherever the hand is (anticipation: it rises a hair first, then comes down)
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	await _arm_glide(over, pinch, edge, pinch, 0.08, 0.0)
	_take_card(from, CardViewScript.back_texture(), false, 0.04)   # (in his fingers at the touch)
	_set_held_stack(count)          # (all he draws, together in his fingers: not one that becomes two)
	_sfx(CARD_WHOOSH, -18.0, 1.6)
	# slid off the deck toward him, then up to the fan in one arc
	var slid := edge + Vector3(0.0, 0.025, -0.05)
	await _arm_glide(edge, pinch, slid, pinch, 0.08, 0.0)
	var fan := _fan.global_position
	# (it used to cross all the way over to the fan, the wrist bent up and twisted back on itself:
	# now it stops short, on its own side, fingers across toward the fan, and the card slides
	# the last bit in)
	# all the way to the fan (handing it over at a distance made the card fly between his hands),
	# the wrist straight: fingers across toward the fan, palm toward him
	# simplified, so it never twists: the hand keeps the very same turn it took the cards with
	# (flat, palm down) all the way back, and comes in just under the fan; there the cards go up
	# into it (the fan hand takes them) and the hand drops away
	var to := fan + Vector3(0.1, -0.06, 0.08)
	var carry := pinch
	await _arm_glide(slid, pinch, to, carry, 0.28, 0.05)
	# slotted into the fan
	var first := _fan.get_child_count()
	set_hand_count(_hand_count + count)
	var slots: Array[Node3D] = []
	for i: int in range(first, _fan.get_child_count()):
		var slot := _fan.get_child(i) as Node3D
		slot.visible = false
		slots.append(slot)
	_held_tuck = 0.0
	t = create_tween().set_parallel()
	t.tween_property(self, "_held_tuck", 1.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_arm, "grip", 0.2, 0.16)
	await t.finished
	_held_visible = false
	_held_tuck = -1.0
	_set_held_stack(1)
	for slot in slots:
		if is_instance_valid(slot):
			slot.visible = true
	_tics_nudge()
	# the hand leaves the fan back to its own side first (fading out of the IK right there, it
	# passed through his other hand on its way to the idle pose)
	await _arm_glide(to, carry, to + Vector3(0.14, -0.03, 0.04), _hand_turn(Vector3(-0.5, -0.2, 0.85), Vector3(-0.1, -0.95, -0.2)), 0.18, 0.0)
	# and the hand goes back down, easing out of the IK
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_arm_fn = Callable()
	_arm.grip = 0.0
	_arm.pole = ELBOW_OUT
	_arm_busy = false


func _tics_nudge() -> void:
	pass


# ------------------------------------------------------------------ your soul in chips
## Your life is the chips in front of you: 20, in four stacks (the table's own chip model). Each
## round he collects what you owe: his left hand opens palm up over the table and beckons, and the
## chips jump off your stacks one after another, arc across the wood and land clicking on his pile.
## When they run out, he shoots (the finisher).
## The chips are drawn bigger than life (at 4 cm they were specks in the pixelated image).
const CHIP_SCALE := 1.6
const CHIP_H := 0.0052 * CHIP_SCALE
const CHIP_STACKS := [Vector3(-0.27, 0.0, 0.73), Vector3(-0.33, 0.0, 0.63), Vector3(-0.39, 0.0, 0.75), Vector3(-0.2, 0.0, 0.66)]
const HIS_PILE := Vector3(-0.17, 0.0, 0.12)
const CHIP_SFX := [preload("res://assets/sfx/chip_0.wav"), preload("res://assets/sfx/chip_1.wav"), preload("res://assets/sfx/chip_2.wav")]
var _chip_proto: MeshInstance3D
var _chip_protos: Array[MeshInstance3D] = []
var _chips: Array[Node3D] = []          # yours: the last ones are the tops of the stacks
var _his_chips: Array[Node3D] = []
var _chip_count := 20
## table_stage reads it to put the number over your stacks
signal chips_changed(count: int)


func _build_chips(table: Node) -> void:
	for n in table.find_children("Prop_Chip*", "MeshInstance3D", true, false):
		if str(n.name).ends_with("_0"):
			_chip_protos.append((n as MeshInstance3D).duplicate() as MeshInstance3D)
		(n as Node3D).visible = false
	if _chip_protos.is_empty():
		return
	_chip_proto = _chip_protos[0]
	_chip_root = Node3D.new()
	_world.add_child(_chip_root)
	for pr in _chip_protos:
		pr.visible = false
		_world.add_child(pr)     # (kept in the tree, hidden: freed with it)
	set_chips(20)


var _chip_root: Node3D


# ------------------------------------------------------------------ his soul: a tower of chips
## The Devil's soul is on the table, no number: towers of his chips beside him, so tall they go
## up out of the light into the dark (you never see the top). Hit him and the tallest one
## shudders and a chip jumps off... and floats back up onto it. It does not go down.
## His souls: 666 (his health in the prologue), shown as a few neat stacks out at his side, clear
## of his elbow: 66 chips, ten souls each. Neat but not ruled: every stack its own height, a hair
## off true. Souls come off (and go back onto) the FRONT stacks first: in view.
const TOWER_AT := Vector3(-0.44, 0.0, 0.41)
const TOWER_SOULS := 666
const SOULS_PER_CHIP := 10
const TOWERS := [
	# (the table top is a disc of radius 0.56 round (0, 0.45): every stack well inside it, around
	# the bottle's left and front, clear of the glass)
	[Vector3(-0.46, 0.0, 0.27), 14], [Vector3(-0.48, 0.0, 0.345), 13], [Vector3(-0.47, 0.0, 0.42), 11],
	[Vector3(-0.41, 0.0, 0.45), 10], [Vector3(-0.355, 0.0, 0.46), 10], [Vector3(-0.42, 0.0, 0.52), 8],
]
const TOWER_ORDER := [5, 4, 3, 2, 1, 0]
## How many souls are on it right now (his health).
var tower_souls := TOWER_SOULS
var _stack_left: Array[int] = []      # chips on each stack now
var _stack_mm: Array = []             # per stack: [[MultiMesh, PackedInt32Array levels], ...]
var _tower: Node3D
var _tower_tilt := Vector2.ZERO     # how far each way the stacks lean (a damped wobble)
var _tower_vel := Vector2.ZERO


func _build_tower() -> void:
	_tower = Node3D.new()
	_world.add_child(_tower)
	_stack_mm.clear()
	# its own low warm light: out there the lamp hardly reaches, and it has to read
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.62, 0.35)
	glow.light_energy = 0.9
	glow.omni_range = 0.3
	glow.position = TOWER_AT + Vector3(-0.02, TABLE_TOP + 0.2, 0.12)
	_tower.add_child(glow)
	for k: int in range(TOWERS.size()):
		var base: Vector3 = TOWERS[k][0]
		var count: int = TOWERS[k][1]
		var stack := Node3D.new()
		stack.position = base + Vector3(0, TABLE_TOP, 0)
		_tower.add_child(stack)
		var mms: Array = []
		for pi: int in range(_chip_protos.size()):
			var pr := _chip_protos[pi]
			var aabb := pr.get_aabb()
			var centre := pr.transform * aabb.get_center() - pr.transform.basis * Vector3(0, aabb.size.y * 0.5, 0)
			var local := Transform3D(pr.transform.basis, pr.transform.origin - centre)
			var mine := PackedInt32Array()
			for i: int in range(count):
				# (one colour per stack, the odd chip of another: stacked by someone who counts)
				var col := k % _chip_protos.size() if (i * 7 + k) % 9 != 0 else (k + 1) % _chip_protos.size()
				if col == pi:
					mine.append(i)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = pr.mesh
			mm.instance_count = mine.size()
			for j: int in range(mine.size()):
				var i := mine[j]
				var off := Vector3(sin(i * 4.1 + k) * 0.0018, 0.0005 + i * CHIP_H, cos(i * 3.3 + k) * 0.0018)
				mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, i * 2.39 + k).scaled(Vector3.ONE * CHIP_SCALE), off) * local)
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = pr.material_override
			stack.add_child(mi)
			mms.append([mm, mine])
		_stack_mm.append(mms)
	_sync_stacks()


## How much of his tower is up (0..1): it is not just there, he shows it to you (present_tower).
var _tower_n := 0.0
var _tower_presented := false


## Chips standing on stack k right now: the stacks go up one after another, back to front.
func _stack_shown(k: int) -> int:
	var left: int = _stack_left[k] if k < _stack_left.size() else TOWERS[k][1]
	var start := float(TOWERS.size() - 1 - TOWER_ORDER.find(k)) / TOWERS.size() * 0.55
	var up := clampf((_tower_n - start) / 0.45, 0.0, 1.0) if _tower_n < 1.0 else 1.0
	return mini(int(floor(float(TOWERS[k][1]) * up + 0.0001)), left)


func _update_tower(delta: float) -> void:
	var want := rival_kind == "diablo" and not _chip_protos.is_empty() and _tower_presented
	if want and _tower == null:
		_build_tower()
	if _tower != null:
		_tower.visible = want
	if _tower == null or not want:
		return
	for k: int in range(_stack_mm.size()):
		var shown := _stack_shown(k)
		for pair: Array in _stack_mm[k]:
			var mm: MultiMesh = pair[0]
			var levels: PackedInt32Array = pair[1]
			mm.visible_instance_count = levels.bsearch(shown, true)
	_tower_vel += (-_tower_tilt * 60.0 - _tower_vel * 5.0) * delta
	_tower_tilt += _tower_vel * delta
	for k: int in range(TOWERS.size()):
		var st := _tower.get_child(k + 1) as Node3D
		var amt := 0.5 + float(TOWERS[k][1]) / 14.0 * 0.5
		st.rotation = Vector3(_tower_tilt.y * amt * 0.02, 0.0, _tower_tilt.x * amt * 0.02)


## You hurt him: souls come off his tower.
func tower_hit(amount: int) -> void:
	await tower_pay(amount, 0)


func set_tower_souls(n: int) -> void:
	tower_souls = clampi(n, 0, TOWER_SOULS)
	_sync_stacks()


## The stacks show his souls, ten a chip (rounded up: one soul left is still a chip), the front
## stacks emptied first.
func _sync_stacks() -> void:
	var total := 0
	for k: int in range(TOWERS.size()):
		total += TOWERS[k][1]
	var chips := ceili(float(tower_souls) / SOULS_PER_CHIP)
	_stack_left.clear()
	for k: int in range(TOWERS.size()):
		_stack_left.append(TOWERS[k][1])
	var gone := maxi(total - chips, 0)
	for k: int in TOWER_ORDER:
		var take := mini(gone, _stack_left[k])
		_stack_left[k] -= take
		gone -= take


## The stack the next soul comes off: the first of the front that still has chips.
func _stack_to_take() -> int:
	for k: int in TOWER_ORDER:
		if _stack_left[k] > 0:
			return k
	return TOWER_ORDER[0]


## The stack a soul he wins goes back onto: the last emptied one.
func _stack_to_give() -> int:
	for i: int in range(TOWER_ORDER.size() - 1, -1, -1):
		var k: int = TOWER_ORDER[i]
		if _stack_left[k] < TOWERS[k][1]:
			return k
	return TOWER_ORDER[TOWER_ORDER.size() - 1]


## The top of stack k right now.
func _tower_top(k: int) -> Vector3:
	var base: Vector3 = TOWERS[k][0]
	return base + Vector3(0.0, TABLE_TOP + _stack_shown(k) * CHIP_H, 0.0)


## The camera on his tower AND your stacks: a chip's trip from one to the other reads end to end.
func _focus_tower(hold: float) -> void:
	focus(Vector3(-0.1, 1.3, 1.3), Vector3(-0.36, TABLE_TOP + 0.06, 0.52), 46.0, hold)


## A soul off his tower: the stacks drop a chip when ten are gone. Where it comes from.
func _tower_soul_off() -> Vector3:
	var shown := _tower != null and _tower.visible and not _stack_left.is_empty()
	var from := _tower_top(_stack_to_take()) if shown else HIS_PILE + Vector3(0.0, TABLE_TOP + 0.02, 0.0)
	tower_souls = maxi(tower_souls - 1, 0)
	_sync_stacks()
	return from


## He ate cards (or took your Golpe total): that many souls come off the front of his tower, a
## quick burst, the camera on it. The first `back` of them fly onto YOUR stacks (your soul coming
## back: your count goes up); the rest he loses to the floor.
func tower_pay(n: int, back: int) -> void:
	if n <= 0:
		return
	var shown := _tower != null and _tower.visible
	if shown:
		_focus_tower(0.5 + n * 0.09)
		_tower_vel += Vector2(_rng.randf_range(1.4, 2.0), _rng.randf_range(-0.8, 0.8)) * 3.0
		devil_look = _tower_top(TOWER_ORDER[0])
		_expression(1.4, 0.6)
	for i: int in range(n):
		var from := _tower_soul_off()
		var c := _new_chip()
		c.global_position = from
		var mine := i < back
		var to := _chip_spot(_chips.size()) if mine else from + Vector3(_rng.randf_range(-0.05, 0.1), -(from.y - TABLE_TOP) - 0.12, _rng.randf_range(0.2, 0.3))
		if mine:
			_chips.append(c)
			var glow := OmniLight3D.new()
			glow.light_color = Color(1.0, 0.55, 0.2)
			glow.light_energy = 2.2
			glow.omni_range = 0.16
			c.add_child(glow)
			get_tree().create_timer(0.5).timeout.connect(func() -> void:
				if is_instance_valid(glow):
					glow.queue_free())
		var spin := _rng.randf_range(2.0, 3.5) * TAU
		var tilt := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		var hop := _rng.randf_range(0.14, 0.22)
		var t := create_tween()
		t.tween_method(func(u: float) -> void:
			if not is_instance_valid(c):
				return
			var e := 1.0 - pow(1.0 - u, 2.2)
			var p := from.lerp(to, e) + Vector3.UP * sin(u * PI) * (hop if mine else 0.06)
			var big := CHIP_SCALE * (1.0 + sin(u * PI) * (0.9 if mine else 0.3))
			c.global_transform = Transform3D((Basis(tilt, sin(u * PI) * 1.2) * Basis(Vector3.UP, spin * e)).scaled(Vector3.ONE * big), p), 0.0, 1.0, 0.42 if mine else 0.32)
		t.tween_callback(func() -> void:
			if not is_instance_valid(c):
				return
			_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -7.0, _rng.randf_range(0.95, 1.15))
			if mine:
				_chip_count = _chips.size()
				chips_changed.emit(_chip_count)
			else:
				c.queue_free())
		_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -12.0, _rng.randf_range(1.2, 1.4))
		await get_tree().create_timer(maxf(0.09 - i * 0.004, 0.045)).timeout
	await get_tree().create_timer(0.45).timeout
	devil_look = Vector3.INF


## He takes souls back onto his tower (a pot he won): the chips hop onto the stacks.
func tower_gain(chips: Array, hold := true) -> void:
	var shown := _tower != null and _tower.visible
	if hold and shown:
		_focus_tower(0.5 + chips.size() * 0.08)
	for i: int in range(chips.size()):
		var c: Node3D = chips[i]
		if not is_instance_valid(c):
			continue
		var from := c.global_position
		var to := HIS_PILE + Vector3(0, TABLE_TOP, 0)
		if shown and not _stack_left.is_empty():
			to = _tower_top(_stack_to_give()) + Vector3(0, CHIP_H, 0)
		var spin := _rng.randf_range(2.0, 3.5) * TAU
		var t := create_tween()
		t.tween_method(func(u: float) -> void:
			if not is_instance_valid(c):
				return
			var e := u * u * (3.0 - 2.0 * u)
			c.global_transform = Transform3D(Basis(Vector3.UP, spin * e).scaled(Vector3.ONE * CHIP_SCALE), from.lerp(to, e) + Vector3.UP * sin(u * PI) * 0.14), 0.0, 1.0, 0.34)
		t.tween_callback(func() -> void:
			tower_souls = mini(tower_souls + 1, TOWER_SOULS)
			_sync_stacks()
			_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -9.0, _rng.randf_range(0.9, 1.05))
			if is_instance_valid(c):
				c.queue_free())
		await get_tree().create_timer(0.05).timeout
	await get_tree().create_timer(0.36).timeout
	_tower_vel += Vector2(0.6, 0.2) * 3.0


## The top of his tower on screen (where your hit's number shows).
func tower_screen_pos() -> Vector2:
	var k: int = TOWER_ORDER[0]
	var b: Vector3 = TOWERS[k][0]
	return camera.unproject_position(b + Vector3(0, TABLE_TOP + _stack_shown(k) * CHIP_H + 0.08, 0)) * PIXEL_SHRINK


## Where chip i of a count sits: dealt round-robin over the four stacks.
func _chip_spot(i: int) -> Vector3:
	var stack: Vector3 = CHIP_STACKS[i % CHIP_STACKS.size()]
	var level := i / CHIP_STACKS.size()
	return Vector3(stack.x + sin(i * 4.1) * 0.0015, TABLE_TOP + 0.0005 + level * CHIP_H, stack.z + cos(i * 3.3) * 0.0015) + _stake_off


## The stake: at the start, you push your chips out toward the middle of the table (your soul,
## bet). They stay out there, within his reach.
const STAKE_PUSH := Vector3(0.07, 0.0, -0.11)
var _stake_off := Vector3.ZERO


func player_stake(dur := 0.45) -> void:
	_stake_off = STAKE_PUSH
	var t := create_tween().set_parallel()
	for i: int in range(_chips.size()):
		var c := _chips[i]
		var stack := i % CHIP_STACKS.size()
		t.tween_property(c, "global_position", _chip_spot(i), dur).set_delay(stack * 0.04).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_sfx(CHIP_SFX[0], -6.0, 0.8)
	get_tree().create_timer(dur * 0.6).timeout.connect(func() -> void: _sfx(CHIP_SFX[2], -8.0, 0.9))
	await t.finished


## Where your chips' stacks are on screen (for your hands to push them).
func stake_screen_pos(pushed: bool) -> Vector2:
	var at := Vector3(-0.3, TABLE_TOP + 0.03, 0.69) + (STAKE_PUSH if pushed else Vector3.ZERO)
	return camera.unproject_position(at) * PIXEL_SHRINK


func unstake() -> void:
	_stake_off = Vector3.ZERO
	for i: int in range(_chips.size()):
		_chips[i].global_position = _chip_spot(i)


func _new_chip() -> Node3D:
	# a colour per stack, as the table had them
	var pr := _chip_protos[(_chips.size() % CHIP_STACKS.size()) % _chip_protos.size()]
	var c := pr.duplicate() as MeshInstance3D
	c.visible = true
	# the model's chip mesh sits away from its node's origin: the holder is its centre (bottom)
	var aabb := c.get_aabb()
	var centre := c.transform * aabb.get_center() - c.transform.basis * Vector3(0, aabb.size.y * 0.5, 0)
	var holder := Node3D.new()
	_chip_root.add_child(holder)
	holder.add_child(c)
	c.transform = Transform3D(c.transform.basis, c.transform.origin - centre)
	holder.rotation.y = _rng.randf_range(0, TAU)
	holder.scale = Vector3.ONE * CHIP_SCALE
	return holder


## Shows `count` of your chips at once (no animation: a new duel, a load).
func set_chips(count: int) -> void:
	if _chip_root == null:
		return
	count = clampi(count, 0, 40)
	while _chips.size() > count:
		_chips.pop_back().queue_free()
	while _chips.size() < count:
		var c := _new_chip()
		c.global_position = _chip_spot(_chips.size())
		_chips.append(c)
	_chip_count = count
	chips_changed.emit(count)


## He collects `n` chips: the hand beckons, they hop over to his pile one by one.
func rival_collect(n: int) -> void:
	if _chip_root == null or n <= 0:
		return
	var take := mini(n, _chips.size())
	var rake := _arm != null and not _arm_busy
	if not rake:
		for i: int in range(take):
			var c: Node3D = _chips.pop_back()
			_chip_count = _chips.size()
			chips_changed.emit(_chip_count)
			_hop_chip(c)
			await get_tree().create_timer(maxf(0.16 - i * 0.012, 0.07)).timeout
		await get_tree().create_timer(0.42).timeout
		return
	_arm_busy = true
	if _current != "idle":
		_play("idle", 0.3)
	# THE CROUPIER'S RAKE (not the card steal's threads): his hand comes down flat on the wood
	# in the middle of the table, fingers toward you, and drags back toward him, a sweep of the
	# whole arm; your chips hop over on each sweep. Then he lifts it and gives his winnings a
	# pat, and the hand goes back.
	var flat := _hand_turn(Vector3(-0.15, -0.12, 0.98), Vector3(0.02, -0.99, -0.12))
	var flat_back := _hand_turn(Vector3(-0.2, -0.12, 0.97), Vector3(0.02, -0.99, -0.12))
	var hover := Vector3(0.2, TABLE_TOP + 0.13, 0.26)
	var down := Vector3(0.07, TABLE_TOP + 0.078, 0.38)
	var back := Vector3(0.12, TABLE_TOP + 0.078, 0.22)
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_OUT
	_arm.grip = 0.05
	_arm.thumb_push = 0.0
	devil_look = _chip_spot(maxi(_chips.size() - 1, 0))
	_arm_fn = func() -> Array: return [hover, flat]
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_expression(0.5, 1.2)
	_grin_to(1.3, 1.2)
	var sweeps := clampi(ceili(take / 3.0), 1, 3)
	var sent := 0
	var from := hover
	var from_b := flat
	for k: int in range(sweeps):
		# out and down onto the wood in an arc, slowing as the palm lands (a thud)
		var land := down + Vector3(-0.025 * k, 0.0, -0.015 * k)
		var over := from.lerp(land, 0.6) + Vector3(0.0, 0.06, 0.0)
		await _arm_path([[from, from_b], [over, flat], [land, flat]], 0.36, "out")
		kick(Vector3(0, -0.004, 0))
		_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -14.0, 0.7)
		# the drag: the whole arm pulls back, the chips come off your stacks with it
		var batch := (take - sent) if k == sweeps - 1 else ceili(take / float(sweeps))
		var hop := func() -> void:
			for i: int in range(batch):
				if _chips.is_empty():
					return
				var c: Node3D = _chips.pop_back()
				_chip_count = _chips.size()
				chips_changed.emit(_chip_count)
				_hop_chip(c)
				await get_tree().create_timer(0.08).timeout
		hop.call()
		sent += batch
		var drag_end := back + Vector3(-0.02 * k, 0.0, 0.0)
		devil_look = HIS_PILE + Vector3(0.0, TABLE_TOP, 0.0)
		await _arm_path([[land, flat], [land.lerp(drag_end, 0.5) + Vector3(0, 0.004, 0), flat_back], [drag_end, flat_back]], 0.42, "in_out")
		from = drag_end
		from_b = flat_back
		devil_look = _chip_spot(maxi(_chips.size() - 1, 0))
	# the pat: up a hand's breadth and down on the wood beside his pile, twice, slowing
	await get_tree().create_timer(0.15).timeout
	var pat := from + Vector3(-0.04, -0.012, -0.02)
	devil_look = LOOK_YOU
	for k: int in range(2):
		var up := pat + Vector3(0.0, 0.055 - k * 0.02, 0.01)
		await _arm_path([[from, flat_back], [up, flat_back]], 0.16, "out")
		await _arm_path([[up, flat_back], [pat, flat_back]], 0.12, "in")
		kick(Vector3(0, -0.006, 0))
		_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -10.0, 0.8)
		from = pat
	await get_tree().create_timer(0.3).timeout
	await _arm_path([[pat, flat_back], [hover, flat]], 0.3, "in_out")
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	_arm_fn = Callable()
	devil_look = Vector3.INF
	_arm.grip = 0.0
	_arm.pole = ELBOW_OUT
	_arm_busy = false


## His soul, in chips: he turns his open palm to the empty felt at his side, looks at it, and his
## tower climbs up out of the wood chip by chip (the camera on it), sways and settles. Then he
## looks back at you. Once per duel, before the bet: what you are up against.
func present_tower() -> void:
	if rival_kind != "diablo" or _chip_protos.is_empty() or _tower_presented:
		return
	if _tower == null:
		_build_tower()
	_tower_presented = true
	_tower_n = 0.0
	var top := TOWER_AT + Vector3(0.0, TABLE_TOP + 0.2, 0.0)
	focus(Vector3(-0.1, 1.32, 1.3), TOWER_AT + Vector3(0.0, TABLE_TOP + 0.08, 0.0), 44.0, 3.6)
	var gesture := _arm != null and not _arm_busy
	# palm up, fingers toward the tower: "this is mine"
	var show := _hand_turn(Vector3(-0.95, 0.12, 0.3), Vector3(0.05, 1.0, 0.1))
	var rise := Vector3(0.2, TABLE_TOP + 0.16, 0.22)
	var at := Vector3(-0.04, TABLE_TOP + 0.17, 0.26)
	if gesture:
		_arm_busy = true
		if _current != "idle":
			_play("idle", 0.3)
		_arm.point_mode = "palm"
		_arm.pole = ELBOW_DOWN
		_arm.grip = 0.0
		_arm.thumb_push = 0.0
		_arm_fn = func() -> Array: return [rise, show]
		var w := create_tween()
		w.tween_property(_arm, "weight", 1.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await w.finished
		await _arm_path([[rise, show], [rise.lerp(at, 0.5) + Vector3(0, 0.03, 0), show], [at, show]], 0.5, "out")
		_arm_fn = func() -> Array: return [at + Vector3(0, sin(_time * 2.0) * 0.003, 0), show]
	devil_look = top
	_grin_to(1.3, 2.4)
	# the stacks climb at one steady pace, chip on chip: you see them drop onto the tops one
	# after another, a rattle of clicks (every one of them somebody)
	var rise_t := 2.2
	var t := create_tween()
	t.tween_property(self, "_tower_n", 1.0, rise_t).set_trans(Tween.TRANS_LINEAR)
	var drops := 24
	for i: int in range(drops):
		var at_t := rise_t * float(i) / drops
		get_tree().create_timer(at_t).timeout.connect(func() -> void:
			# onto the stack that is going up right now
			var k: int = TOWER_ORDER[TOWERS.size() - 1 - mini(int(_tower_n / 0.55 * TOWERS.size()), TOWERS.size() - 1)]
			var stack_top := _tower_top(k)
			var c := _new_chip()
			c.global_position = stack_top + Vector3(_rng.randf_range(-0.004, 0.004), 0.12, _rng.randf_range(-0.004, 0.004))
			var ft := create_tween()
			ft.tween_property(c, "global_position", stack_top + Vector3(0, CHIP_H, 0), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			ft.tween_callback(c.queue_free)
			if i % 2 == 0:
				_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -13.0, _rng.randf_range(0.9, 1.2)))
	await t.finished
	_tower_vel += Vector2(1.6, 0.4) * 3.0          # it sways as it tops out
	_sfx(CHIP_SFX[0], -8.0, 0.7)
	await get_tree().create_timer(0.55).timeout
	devil_look = LOOK_YOU                          # ...and he looks back at you
	await get_tree().create_timer(0.35).timeout
	if gesture:
		await _arm_path([[at, show], [rise, show]], 0.35, "in_out")
		var w2 := create_tween()
		w2.tween_property(_arm, "weight", 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await w2.finished
		_arm_fn = Callable()
		_arm.pole = ELBOW_OUT
		_arm_busy = false
	devil_look = Vector3.INF


## One chip: it jumps off the top of your stack (a little lift, a wobble), flies over in a low
## arc spinning on its edge, and drops onto his pile with a click.
func _hop_chip(c: Node3D) -> void:
	var p0 := c.global_position
	var k := _his_chips.size()
	var p1 := HIS_PILE + Vector3(sin(k * 2.7) * 0.004, TABLE_TOP + 0.0005 + k * CHIP_H, cos(k * 1.9) * 0.004)
	_his_chips.append(c)
	var spin := _rng.randf_range(2.0, 3.5) * TAU
	var tilt_axis := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
	var dur := 0.42
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		if not is_instance_valid(c):
			return
		var e := u * u * (3.0 - 2.0 * u)
		var p := p0.lerp(p1, e) + Vector3.UP * sin(u * PI) * 0.16
		c.global_transform = Transform3D((Basis(tilt_axis, sin(u * PI) * 1.2) * Basis(Vector3.UP, spin * e)).scaled(Vector3.ONE * CHIP_SCALE), p), 0.0, 1.0, dur)
	t.tween_callback(func() -> void:
		_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -6.0)
		kick(Vector3(0, -0.006, 0)))


## The start of the Devil's duel: you sat down with nothing, so he gives you something to bet.
## Your soul, as chips: they come out of his side of the table, hop across one after another
## and stack up in front of you (each one counted on your soul bar as it lands).
func rival_give_chips(count: int) -> void:
	if _chip_root == null or count <= 0:
		return
	set_chips(0)
	_grin_to(1.3, 1.0)
	var from := HIS_PILE + Vector3(0.0, TABLE_TOP + 0.01, 0.0)
	for i: int in range(mini(count, 40)):
		var c := _new_chip()
		# off the top of his tower when he has shown it: your soul, out of his
		if _tower_presented and _tower != null:
			from = _tower_top(TOWER_ORDER[i % 3])
		c.global_position = from
		var p1 := _chip_spot(i)
		_chips.append(c)
		var spin := _rng.randf_range(2.0, 3.5) * TAU
		var tilt_axis := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		var t := create_tween()
		t.tween_method(func(u: float) -> void:
			if not is_instance_valid(c):
				return
			var e := u * u * (3.0 - 2.0 * u)
			var p := from.lerp(p1, e) + Vector3.UP * sin(u * PI) * 0.14
			c.global_transform = Transform3D((Basis(tilt_axis, sin(u * PI) * 1.2) * Basis(Vector3.UP, spin * e)).scaled(Vector3.ONE * CHIP_SCALE), p), 0.0, 1.0, 0.38)
		t.tween_callback(func() -> void:
			if not is_instance_valid(c):
				return
			_chip_count += 1
			chips_changed.emit(_chip_count)
			_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -9.0, _rng.randf_range(0.95, 1.1)))
		await get_tree().create_timer(maxf(0.09 - i * 0.003, 0.04)).timeout
	await get_tree().create_timer(0.45).timeout
	_chip_count = _chips.size()
	chips_changed.emit(_chip_count)


## Over your stacks, on screen (the count is written there).
## Over his side of the table.
func his_soul_screen_pos() -> Vector2:
	return camera.unproject_position(Vector3(-0.36, TABLE_TOP + 0.13, 0.16)) * PIXEL_SHRINK


func chips_screen_pos() -> Vector2:
	return camera.unproject_position(Vector3(-0.3, TABLE_TOP + 0.09, 0.69) + _stake_off) * PIXEL_SHRINK


## Your turn, the mouse on the deck: its top card lifts a little and glows (a click draws).
var _deck_hover_k := 0.0
var _deck_hover_tween: Tween


var _deck_glow: MeshInstance3D
var _deck_glow_mat: StandardMaterial3D
var _draw_hint: Label3D
var _draw_arrow: MeshInstance3D
var _draw_arrow_mat: StandardMaterial3D
var _draw_hint_on := false
var _draw_hint_k := 0.0


## "No play: take a card": small lettering over the deck in the scene, with an arrow.
func set_draw_hint(on: bool) -> void:
	_draw_hint_on = on
	if _draw_hint == null:
		var font := preload("res://assets/fonts/PatrickHand-Regular.ttf")
		_draw_hint = Label3D.new()
		_draw_hint.text = "No tienes jugada: roba"
		_draw_hint.font = font
		_draw_hint.font_size = 48
		_draw_hint.outline_size = 14
		_draw_hint.pixel_size = 0.0011
		_draw_hint.modulate = Color(0.95, 0.88, 0.7)
		_draw_hint.outline_modulate = Color(0.06, 0.03, 0.02)
		_draw_hint.no_depth_test = true
		_draw_hint.layers = HAND_CARDS_LAYER | 1
		_world.add_child(_draw_hint)
		_draw_hint.position = DECK + Vector3(0, 0.17, 0.0)
		_draw_hint.look_at(camera.global_position, Vector3.UP, true)
		_draw_arrow = MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.05, 0.045, 0.008)
		_draw_arrow.mesh = pm
		_draw_arrow_mat = StandardMaterial3D.new()
		_draw_arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_draw_arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_draw_arrow_mat.no_depth_test = true
		_draw_arrow.material_override = _draw_arrow_mat
		_draw_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(_draw_arrow)
		_draw_arrow.position = DECK + Vector3(0, 0.09, 0.0)
		_draw_arrow.look_at(camera.global_position, Vector3.UP, true)
		_draw_arrow.rotate_object_local(Vector3.FORWARD, PI)      # the tip down, at the deck


func set_deck_hover(on: bool) -> void:
	if _deck_hover_tween != null:
		_deck_hover_tween.kill()
	_deck_hover_tween = create_tween()
	_deck_hover_tween.tween_property(self, "_deck_hover_k", 1.0 if on else 0.0, 0.16 if on else 0.22).set_trans(Tween.TRANS_BACK if on else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if on:
		_sfx(CARD_WHOOSH, -26.0, 2.0)


func _update_deck_hover() -> void:
	if _deck_root == null or _deck_root.get_child_count() == 0:
		return
	var top := _deck_root.get_child(_deck_root.get_child_count() - 1) as Node3D
	var i := _deck_root.get_child_count() - 1
	top.position = Vector3(0, 0.002 + i * 0.0035 + 0.022 * _deck_hover_k, 0.012 * _deck_hover_k)
	top.rotation.x = PI * 0.5 - 0.35 * _deck_hover_k
	# the outline: a warm glowing edge round the lifted card, so you see the deck is the thing
	if _deck_glow == null:
		_deck_glow = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = CARD_SIZE * 1.16
		_deck_glow.mesh = q
		_deck_glow_mat = StandardMaterial3D.new()
		_deck_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_deck_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_deck_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_deck_glow.material_override = _deck_glow_mat
		_deck_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(_deck_glow)
	var pulse := 0.75 + 0.25 * sin(_time * 6.0)
	_deck_glow.visible = _deck_hover_k > 0.01 and _deck_root.visible
	_deck_glow.global_transform = top.global_transform * Transform3D(Basis(), Vector3(0, 0, -0.0012))
	_deck_glow_mat.albedo_color = Color(1.0, 0.78, 0.32, 0.85 * _deck_hover_k * pulse)
	# the "draw" hint over the deck, in the scene (perspective), an arrow bobbing down at it
	if _draw_hint != null:
		_draw_hint_k = move_toward(_draw_hint_k, 1.0 if _draw_hint_on else 0.0, get_process_delta_time() * 3.0)
		_draw_hint.visible = _draw_hint_k > 0.01
		_draw_hint.modulate.a = _draw_hint_k
		_draw_hint.outline_modulate.a = _draw_hint_k
		_draw_arrow_mat.albedo_color = Color(1.0, 0.72, 0.28, _draw_hint_k)
		_draw_arrow.visible = _draw_hint.visible
		_draw_arrow.position = DECK + Vector3(0, 0.1 + 0.015 * absf(sin(_time * 4.0)), 0.0)


# ------------------------------------------------------------------ the ¡UNO! sign
## The reflex duel, as a thing on the table (9/12: the big words were "puro texto"): a brass desk
## bell comes up in front of the pile. Waiting: it shivers, the lamp goes red. The signal: it
## bursts into flame (fire, an orange flash, it jumps). Whoever hits it first rings it: it is
## struck flat, a ding, and one short painted word over it (Tuyo / Lento / Tramposo).
const UNO_AT := Vector3(0.0, TABLE_TOP + 0.15, 0.44)
const RYE_FONT := preload("res://assets/fonts/SpecialElite-Regular.ttf")   # (named RYE once: the user did not like Rye)
var _uno_root: Node3D
var _uno_big: Label3D
var _uno_small: Label3D
var _uno_top: Label3D
var _uno_light: OmniLight3D
var _uno_fire: CPUParticles3D
var _uno_state := ""
var _uno_pop := 0.0
var _uno_bell: Node3D
var _uno_bell_mat: StandardMaterial3D
var _uno_hit := 0.0             # 1 when the bell is struck, decays (the squash)
var _uno_rise := 0.0            # 0..1 the bell coming up out of the felt
var _uno_flames: Node3D
var _uno_flame_mats: Array[ShaderMaterial] = []
var _flame_on := false
var _flame_k := 0.0
const FLAME_SHADER := preload("res://resources/shaders/drawn_flame.gdshader")
const BELL_DROP := 0.55         # it falls from this high over the felt (out of the dark) and goes back up
var _uno_leave := -1.0          # -1 not leaving; 0..1 being lifted away
var _uno_landed := false
var _flame_was := 0.0           # last frame's fire (to puff smoke when it goes out)
var _bell_rung := false         # his hand has struck it this duel
var _bell_reach := 0            # his reach for it: bumped to call it off
const SIGN_FONT := preload("res://assets/fonts/IMFellEnglish-Regular.ttf")   # (an old print face: PatrickHand read wrong here)
static var _ding: AudioStreamWAV


func _uno_label(font_size: int, outline: int) -> Label3D:
	var l := Label3D.new()
	l.font = SIGN_FONT
	l.font_size = font_size
	l.pixel_size = 0.0007
	l.outline_size = outline
	l.outline_modulate = Color(0.04, 0.01, 0.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.render_priority = 3
	l.outline_render_priority = 2
	_uno_root.add_child(l)
	return l


func _build_uno_sign() -> void:
	_uno_root = Node3D.new()
	_world.add_child(_uno_root)
	_uno_root.position = UNO_AT
	_uno_big = _uno_label(150, 20)
	_uno_big.position = Vector3(0, 0.03, 0)
	_uno_small = _uno_label(52, 10)
	_uno_small.visible = false
	_uno_top = _uno_label(40, 8)
	_uno_top.visible = false
	# the bell, standing on the felt (the sign's root floats 0.15 over it)
	_uno_bell = Node3D.new()
	_uno_bell.position = Vector3(0, TABLE_TOP - UNO_AT.y, 0)
	_uno_root.add_child(_uno_bell)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.16, 0.08, 0.05)
	wood.roughness = 0.8
	wood.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.054
	bm.height = 0.014
	bm.radial_segments = 10
	bm.rings = 1
	base.mesh = bm
	base.material_override = wood
	base.position.y = 0.007
	_uno_bell.add_child(base)
	_uno_bell_mat = StandardMaterial3D.new()
	_uno_bell_mat.albedo_color = Color(0.72, 0.52, 0.22)
	_uno_bell_mat.metallic = 0.85
	_uno_bell_mat.roughness = 0.35
	_uno_bell_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	_uno_bell_mat.emission_enabled = true
	_uno_bell_mat.emission = Color(1.0, 0.45, 0.12)
	_uno_bell_mat.emission_energy_multiplier = 0.0
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.042
	dm.height = 0.042
	dm.is_hemisphere = true
	dm.radial_segments = 12
	dm.rings = 4
	dome.mesh = dm
	dome.material_override = _uno_bell_mat
	dome.position.y = 0.014
	_uno_bell.add_child(dome)
	var stem := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.005
	sm.bottom_radius = 0.005
	sm.height = 0.016
	sm.radial_segments = 6
	stem.mesh = sm
	stem.material_override = _uno_bell_mat
	stem.position.y = 0.062
	_uno_bell.add_child(stem)
	var knob := MeshInstance3D.new()
	var km := SphereMesh.new()
	km.radius = 0.009
	km.height = 0.014
	km.radial_segments = 8
	km.rings = 4
	knob.mesh = km
	knob.material_override = _uno_bell_mat
	knob.position.y = 0.072
	_uno_bell.add_child(knob)
	_uno_light = OmniLight3D.new()
	_uno_light.light_color = Color(1.0, 0.5, 0.15)
	_uno_light.omni_range = 0.9
	_uno_light.light_energy = 0.0
	_uno_light.position = Vector3(0, 0.08, 0.06)
	_uno_bell.add_child(_uno_light)
	# puffs (drawn: flat discs with a hard edge, no soft glow): dust when it lands, smoke when
	# the fire goes out. One emitter, re-aimed for each (_bell_puff).
	_uno_fire = CPUParticles3D.new()
	_flame_on = false
	_uno_fire.emitting = false
	_uno_fire.one_shot = true
	_uno_fire.explosiveness = 0.85
	_uno_fire.amount = 14
	_uno_fire.lifetime = 0.7
	_uno_fire.local_coords = false
	_uno_fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_uno_fire.emission_ring_axis = Vector3.UP
	_uno_fire.emission_ring_radius = 0.05
	_uno_fire.emission_ring_inner_radius = 0.035
	_uno_fire.emission_ring_height = 0.0
	_uno_fire.direction = Vector3(0, 1, 0)
	_uno_fire.spread = 70.0
	_uno_fire.damping_min = 0.6
	_uno_fire.damping_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.5))
	shrink.add_point(Vector2(0.3, 1.0))
	shrink.add_point(Vector2(1, 0.0))
	_uno_fire.scale_amount_curve = shrink
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	pm.alpha_scissor_threshold = 0.5
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	var disc := GradientTexture2D.new()
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	var dg := Gradient.new()
	dg.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	dg.set_color(0, Color(1, 1, 1, 1))
	dg.set_color(1, Color(1, 1, 1, 0))
	dg.set_offset(1, 0.92)
	disc.gradient = dg
	pm.albedo_texture = disc
	q.material = pm
	_uno_fire.mesh = q
	_uno_fire.position = Vector3(0, TABLE_TOP - UNO_AT.y + 0.01, 0)
	_uno_root.add_child(_uno_fire)
	# the fire: the rest stop's campfire (toon_flame: two torn layers of heat that face you),
	# small, wrapped round the bell
	_uno_flames = Node3D.new()
	_uno_flames.visible = false
	_uno_bell.add_child(_uno_flames)
	# (quad bottoms at the felt: the flames grow up from it, scaled from the bottom)
	for layer: Array in [[Vector2(0.13, 0.19), -0.02, 0.0, 0.16], [Vector2(0.1, 0.12), 0.035, 0.53, -0.2]]:
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = layer[0]
		quad.center_offset = Vector3(0, layer[0].y * 0.5, 0)
		mi.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = FLAME_SHADER
		m.set_shader_parameter("push", layer[1])
		m.set_shader_parameter("phase", layer[2])
		m.set_shader_parameter("lean", layer[3])
		m.set_shader_parameter("speed", 1.2)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_uno_flames.add_child(mi)
		_uno_flame_mats.append(m)


## One puff from round the bell's foot: dust (low, spreading), sparks (fast, up) or smoke
## (rising slowly, drifting).
func _bell_puff(color: Color, speed: float, n: int, rising := false) -> void:
	_uno_fire.amount = n
	_uno_fire.color = color
	_uno_fire.lifetime = 0.8 if rising else 0.45
	_uno_fire.spread = 30.0 if rising else 75.0
	_uno_fire.gravity = Vector3(0.05, 0.12, 0.0) if rising else Vector3(0, -0.2, 0)
	_uno_fire.initial_velocity_min = speed * 0.5
	_uno_fire.initial_velocity_max = speed
	_uno_fire.scale_amount_min = 1.0 if rising else 0.5
	_uno_fire.scale_amount_max = 1.5 if rising else 1.0
	_uno_fire.position.y = TABLE_TOP - UNO_AT.y + (0.05 if rising else 0.01)
	_uno_fire.restart()


func _ring_bell(pitch: float) -> void:
	_uno_hit = 1.0
	_sfx(_bell_ding(), -3.0, pitch)
	shake(0.5)


## The signal is up: his hand goes for the bell and comes down on it `arrive` seconds from now
## (his reaction). You see it coming: beat it and he pulls it back (devil_reach_off).
func devil_reach_bell(arrive: float) -> void:
	if OS.get_environment("DBG_BELL") != "":
		print("BELL reach arrive=%.2f arm=%s kind=%s busy=%s deck=%s" % [arrive, _arm != null, rival_kind, _arm_busy, _deck_in_hand])
	if _arm == null or rival_kind != "diablo" or _arm_busy or _deck_in_hand:
		return
	_arm_busy = true
	_bell_reach += 1
	var my := _bell_reach
	var flat := _hand_turn(Vector3(-0.15, -0.1, 0.98), Vector3(0.0, -1.0, -0.1))
	var top := Vector3(UNO_AT.x, TABLE_TOP + 0.085, UNO_AT.z)
	var start := Vector3(0.14, TABLE_TOP + 0.2, 0.28)
	var over := top + Vector3(0.015, 0.1, -0.03)
	var hit := top + Vector3(0.0, 0.008, 0.0)
	_arm.point_mode = "palm"
	_arm.pole = ELBOW_DOWN
	_arm_fn = func() -> Array: return [start, flat]
	devil_look = top
	var t := create_tween()
	t.tween_property(_arm, "weight", 1.0, minf(0.12, arrive * 0.3)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_arm_crisp = true
	await _arm_path([[start, flat], [over, flat]], maxf(arrive - 0.08, 0.08), "in_out")
	if my == _bell_reach and _uno_state == "go":
		# the slap: down hard onto the knob
		await _arm_path([[over, flat], [hit, flat]], 0.07, "in")
		if my == _bell_reach and _uno_state == "go":
			_bell_rung = true
			_ring_bell(0.85)
			_grin_flare = 1.0
			await get_tree().create_timer(0.35).timeout
	_arm_crisp = false
	# back to him (slowly if he lost: a sore hand)
	devil_look = LOOK_YOU
	t = create_tween()
	t.tween_property(_arm, "weight", 0.0, 0.45).set_delay(0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _arm_path([[_arm.point, flat], [start + Vector3(0.02, 0.0, -0.05), flat]], 0.4, "out")
	await t.finished
	devil_look = Vector3.INF
	_arm.pole = ELBOW_OUT
	_arm_fn = Callable()
	_arm_busy = false


## You beat him to it: his hand stops where it is and goes back.
func devil_reach_off() -> void:
	_bell_reach += 1


## A desk bell's ding, made here (there is no bell among the sounds): a struck tone with two
## inharmonic partials, a sharp attack and a long ring.
func _bell_ding() -> AudioStreamWAV:
	if _ding != null:
		return _ding
	var rate := 22050
	var n := int(rate * 1.3)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in range(n):
		var t := float(i) / rate
		var v := sin(TAU * 2350.0 * t) * exp(-t * 3.2) * 0.55
		v += sin(TAU * 2350.0 * 2.76 * t) * exp(-t * 7.0) * 0.25
		v += sin(TAU * 2350.0 * 5.4 * t) * exp(-t * 14.0) * 0.12
		v *= minf(t / 0.002, 1.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	_ding = AudioStreamWAV.new()
	_ding.format = AudioStreamWAV.FORMAT_16_BITS
	_ding.mix_rate = rate
	_ding.data = data
	return _ding


## Shows the sign: state "" (gone), "wait", "go", "won", "lost". big / small / top are its words.
func uno_sign(state: String, big := "", small := "", top := "") -> void:
	if _uno_root == null:
		_build_uno_sign()
	var was := _uno_state
	_uno_state = state
	if state == "":
		# the fire goes out, then the bell is lifted back up into the dark (it does not sink
		# through the felt); the words go at once
		_flame_on = false
		_uno_light.light_energy = 0.0
		_uno_big.visible = false
		stage_lamp_tint(LAMP_COLOR, 0.6)
		if _uno_root.visible and _uno_leave < 0.0:
			_uno_leave = 0.0
		return
	_uno_root.visible = true
	_uno_leave = -1.0
	_uno_big.text = big
	_uno_big.visible = big != "" and state in ["won", "lost", "early"]
	match state:
		"wait":
			_uno_bell_mat.emission_energy_multiplier = 0.0
			if was != "wait":
				_uno_rise = 0.0
				_uno_landed = false
				_bell_rung = false
				stage_lamp_tint(Color(1.0, 0.35, 0.25), 0.5)
				# it drops out of the dark onto the felt, cold (no fire: the signal is the bell
				# catching fire)
				_flame_on = false
				_flame_k = 0.0
				_uno_light.light_energy = 0.0
				focus(CAMERA_AT + Vector3(0.0, -0.12, -0.4), Vector3(UNO_AT.x, TABLE_TOP + 0.04, UNO_AT.z), 36.0, 30.0)
		"go":
			_flame_on = true
			_uno_light.light_energy = 5.0
			_uno_bell_mat.emission_energy_multiplier = 3.0
			_uno_pop = 1.0
			stage_lamp_tint(Color(1.0, 0.6, 0.3), 0.1)
			shake(0.6)
		"won":
			_uno_big.modulate = Color(1.0, 0.85, 0.45)
			_flame_on = false
			_uno_light.light_energy = 2.0
			_uno_bell_mat.emission_energy_multiplier = 1.2
			_uno_pop = 0.7
			_ring_bell(1.0)
		"lost":
			_uno_big.modulate = Color(0.95, 0.22, 0.1)
			_flame_on = false
			_uno_light.light_energy = 0.8
			_uno_bell_mat.emission_energy_multiplier = 0.4
			_uno_pop = 0.7
			if not _bell_rung:            # (his hand did not get there to ring it: ring it here)
				_ring_bell(0.85)
		_:
			# too early: the bell is not struck, it rattles; a dull, wrong note
			_uno_big.modulate = Color(0.95, 0.22, 0.1)
			_flame_on = false
			_uno_light.light_energy = 0.8
			_uno_hit = 0.5
			_uno_pop = 0.7
			_sfx(_bell_ding(), -9.0, 0.55)
	if state in ["won", "lost", "early"]:
		focus(CAMERA_AT + Vector3(0.0, -0.12, -0.4), Vector3(UNO_AT.x, TABLE_TOP + 0.04, UNO_AT.z), 36.0, 0.6)


## Ends the sign and lets the camera go back.
func uno_sign_off() -> void:
	uno_sign("")
	focus(CAMERA_AT, LOOK_AT, 50.0, 0.0)


func _update_uno_sign(delta: float) -> void:
	if _uno_root == null or not _uno_root.visible:
		return
	var go := _uno_state == "go"
	_uno_rise = minf(_uno_rise + delta * 1.6, 1.0)
	_uno_pop = maxf(_uno_pop - delta * 4.0, 0.0)
	_uno_hit = maxf(_uno_hit - delta * 2.5, 0.0)
	# it falls out of the dark (gravity: slow, then fast), lands with a thud and a puff of
	# dust, hops once and settles; shivering while it waits, jumping when it fires, squashed
	# flat when it is struck. Leaving: the fire dies first, then it is pulled back up.
	var y := 0.0
	const FALL := 0.55
	if _uno_rise < FALL:
		var f := _uno_rise / FALL
		y = BELL_DROP * (1.0 - f * f)
	else:
		if not _uno_landed:
			_uno_landed = true
			_uno_hit = 0.75
			_sfx(CARD_PLACE, -3.0, 0.55)
			_bell_puff(Color(0.22, 0.13, 0.09), 0.3, 10)
			shake(0.25)
		var b := (_uno_rise - FALL) / (1.0 - FALL)
		y = 0.028 * sin(b * PI) * (1.0 - b)
	if _uno_leave >= 0.0:
		_uno_leave = minf(_uno_leave + delta * 1.6, 1.0)
		var l := maxf((_uno_leave - 0.3) / 0.7, 0.0)     # (a beat for the fire to die)
		y = BELL_DROP * 1.3 * l * l * l
		if _uno_leave >= 1.0:
			_uno_leave = -1.0
			_uno_root.visible = false
			return
	_uno_bell.position.y = TABLE_TOP - UNO_AT.y + y
	var squash := 1.0 - 0.45 * _uno_hit * (0.5 + 0.5 * cos(_uno_hit * 18.0))
	var s := 1.0 + _uno_pop * 0.3
	_uno_bell.scale = Vector3(s * (1.0 + 0.2 * (1.0 - squash)), s * squash, s * (1.0 + 0.2 * (1.0 - squash)))
	var shiver := 0.0
	if _uno_rise < FALL:
		shiver = 0.25 * (1.0 - _uno_rise / FALL) * sin(_time * 9.0)     # it tumbles a little as it falls
	elif _uno_state == "wait":
		shiver = 0.05 * sin(_time * 47.0) * (0.4 + 0.6 * pow(maxf(sin(_time * 5.0), 0.0), 4.0))
	elif go:
		shiver = 0.08 * sin(_time * 61.0)
	_uno_bell.rotation = Vector3(shiver * 0.6, 0.0, shiver)
	_uno_big.scale = Vector3.ONE * (1.0 + _uno_pop * 0.45)
	_uno_big.rotation.z = sin(_time * 3.0) * 0.03
	# the fire: catching, it bursts up from the felt past its height and settles back (a burst
	# of sparks with it); going out, it sinks and narrows into the felt and leaves a puff of
	# smoke behind
	_flame_k = move_toward(_flame_k, 1.0 if _flame_on else 0.0, delta * (5.0 if _flame_on else 2.2))
	if _flame_on and _flame_was <= 0.0 and _flame_k > 0.0:
		_bell_puff(Color(1.0, 0.62, 0.2), 0.8, 10)
	if not _flame_on and _flame_was > 0.55 and _flame_k <= 0.55:
		_bell_puff(Color(0.08, 0.06, 0.06), 0.22, 8, true)
	_flame_was = _flame_k
	_uno_flames.visible = _flame_k > 0.01
	if _uno_flames.visible:
		var fl := 0.92 + 0.08 * sin(_time * 23.0) * sin(_time * 7.3)
		var h := (_flame_k + sin(_flame_k * PI) * 0.45) if _flame_on else pow(_flame_k, 0.7)
		var w := 0.55 + 0.45 * _flame_k
		_uno_flames.scale = Vector3(w, h * fl, w)
		for m: ShaderMaterial in _uno_flame_mats:
			m.set_shader_parameter("intensity", _flame_k)
	if go:
		_uno_light.light_energy = 3.5 + sin(_time * 40.0) * 1.2
		_uno_bell_mat.emission_energy_multiplier = 2.5 + sin(_time * 33.0) * 0.8


# ------------------------------------------------------------------ the pot (the Devil's bet)
## In the middle of the felt, between your stacks and his tower: every card thrown drops a chip of
## the one who threw it here (yours off your stacks, his off the front of his tower). Whoever
## makes the other eat takes it all: the whole pile flies to them.
const POT_AT := Vector3(0.15, 0.0, 0.62)     # (right of the pile, by the revolver: far from your stacks)
var _pot: Array[Node3D] = []


func _pot_spot(i: int) -> Vector3:
	# two neat stacks side by side on the tin plate, filled in turn (a chip is ~0.07 across at
	# CHIP_SCALE: closer and the new one landed half on top of the pile already there)
	var col := i % 2
	var level := i / 2
	var x := -0.037 if col == 0 else 0.037
	return Vector3(POT_AT.x + x + sin(i * 2.3) * 0.0012, TABLE_TOP + 0.008 + level * CHIP_H, POT_AT.z + cos(i * 1.7) * 0.0012)


var _pot_plate: Node3D
var _pot_label: Label3D
var _pot_small: Label3D
var _pot_shown := -1


func _build_pot() -> void:
	# a dented tin plate: a low, slightly crooked nine-sided dish, dark metal with a lit rim
	_pot_plate = Node3D.new()
	_world.add_child(_pot_plate)
	_pot_plate.position = Vector3(POT_AT.x, TABLE_TOP, POT_AT.z)
	var dish := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.084
	cm.bottom_radius = 0.072
	cm.height = 0.008
	cm.radial_segments = 9
	cm.rings = 1
	dish.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.33, 0.3)
	m.metallic = 0.6
	m.roughness = 0.55
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	dish.material_override = m
	dish.position.y = 0.004
	dish.rotation = Vector3(0.03, 0.4, -0.02)
	_pot_plate.add_child(dish)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.078
	tm.outer_radius = 0.088
	tm.rings = 9
	tm.ring_segments = 4
	rim.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.55, 0.48, 0.38)
	rm.metallic = 0.7
	rm.roughness = 0.4
	rm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	rim.material_override = rm
	rim.position.y = 0.008
	rim.rotation = dish.rotation
	_pot_plate.add_child(rim)


## The plate (only at the Devil's table) and its count, floating over the pile: "3" big, "Bote"
## small under it. The number jumps when the pot changes.
func _update_pot_label() -> void:
	if _pot_plate == null:
		_build_pot()
	if _pot_label == null:
		_pot_label = Label3D.new()
		_pot_label.font = RYE_FONT
		_pot_label.font_size = 96
		_pot_label.pixel_size = 0.0006
		_pot_label.outline_size = 16
		_pot_label.outline_modulate = Color(0.04, 0.01, 0.0)
		_pot_label.modulate = Color(1.0, 0.74, 0.36)
		_pot_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_pot_label.no_depth_test = true
		_pot_label.shaded = false
		_pot_label.render_priority = 2
		_pot_label.outline_render_priority = 1
		_world.add_child(_pot_label)
		_pot_small = Label3D.new()
		_pot_small.font = RYE_FONT
		_pot_small.text = "Bote"
		_pot_small.font_size = 40
		_pot_small.pixel_size = 0.0006
		_pot_small.outline_size = 10
		_pot_small.outline_modulate = Color(0.04, 0.01, 0.0)
		_pot_small.modulate = Color(0.9, 0.82, 0.68, 0.85)
		_pot_small.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_pot_small.no_depth_test = true
		_pot_small.shaded = false
		_pot_small.render_priority = 2
		_pot_small.outline_render_priority = 1
		_pot_label.add_child(_pot_small)
		_pot_small.position = Vector3(0, -0.04, 0)
	var n := _pot.size()
	_pot_plate.visible = rival_kind == "diablo"
	_pot_label.visible = n > 0
	_pot_label.text = str(n)
	_pot_label.global_position = Vector3(POT_AT.x, TABLE_TOP + 0.09 + (n / 2) * CHIP_H, POT_AT.z)
	if n != _pot_shown and n > 0:
		_pot_label.scale = Vector3.ONE * 1.45
		create_tween().tween_property(_pot_label, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pot_shown = n


func pot_count() -> int:
	return _pot.size()


## The pot as it is (a load, a new duel, the end of a round): no animation.
func set_pot(n: int) -> void:
	if _chip_root == null:
		return
	while _pot.size() > n:
		var c: Node3D = _pot.pop_back()
		if is_instance_valid(c):
			c.queue_free()
	while _pot.size() < n:
		var c := _new_chip()
		c.global_position = _pot_spot(_pot.size())
		_pot.append(c)
	_update_pot_label()


## One chip into the pot: off the top of your stacks (yours) or off the front of his tower.
func pot_bet(yours: bool) -> void:
	if _chip_root == null:
		return
	var c: Node3D
	if yours:
		if _chips.is_empty():
			return
		c = _chips.pop_back()
		_chip_count = _chips.size()
		chips_changed.emit(_chip_count)
	else:
		c = _new_chip()
		c.global_position = _tower_soul_off()
	var from := c.global_position
	var to := _pot_spot(_pot.size())
	_pot.append(c)
	var spin := _rng.randf_range(1.5, 2.5) * TAU
	var t := create_tween()
	t.tween_method(func(u: float) -> void:
		if not is_instance_valid(c):
			return
		var e := u * u * (3.0 - 2.0 * u)
		c.global_transform = Transform3D(Basis(Vector3.UP, spin * e).scaled(Vector3.ONE * CHIP_SCALE * (1.0 + sin(u * PI) * 0.4)), from.lerp(to, e) + Vector3.UP * sin(u * PI) * 0.12), 0.0, 1.0, 0.3)
	t.tween_callback(func() -> void:
		_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -5.0, _rng.randf_range(1.0, 1.15))
		_update_pot_label())
	await t.finished


## Somebody made the other eat: the whole pot flies to them in a burst. Yours: onto your stacks,
## glowing (your count climbs chip by chip). His: back onto his tower.
func pot_take(yours: bool) -> void:
	if _pot.is_empty():
		return
	var chips := _pot.duplicate()
	_pot.clear()
	_update_pot_label()
	focus(Vector3(0.0, 1.3, 1.25), Vector3(-0.06, TABLE_TOP + 0.08, 0.6), 50.0, 0.5 + chips.size() * 0.06)   # (the plate and your stacks, both)
	_sfx(CARD_WHOOSH, -6.0, 0.9)
	if not yours:
		_expression(0.6, 1.0)
		_grin_to(1.4, 1.2)
		await tower_gain(chips, false)
		return
	_tower_vel += Vector2(1.2, 0.3) * 2.0
	for i: int in range(chips.size()):
		var c: Node3D = chips[i]
		if not is_instance_valid(c):
			continue
		var from := c.global_position
		var to := _chip_spot(_chips.size())
		_chips.append(c)
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.6, 0.25)
		glow.light_energy = 1.8
		glow.omni_range = 0.12
		c.add_child(glow)
		var spin := _rng.randf_range(2.0, 3.0) * TAU
		var t := create_tween()
		t.tween_method(func(u: float) -> void:
			if not is_instance_valid(c):
				return
			var e := 1.0 - pow(1.0 - u, 2.0)
			c.global_transform = Transform3D(Basis(Vector3.UP, spin * e).scaled(Vector3.ONE * CHIP_SCALE * (1.0 + sin(u * PI) * 0.6)), from.lerp(to, e) + Vector3.UP * sin(u * PI) * 0.14), 0.0, 1.0, 0.34)
		t.tween_callback(func() -> void:
			if is_instance_valid(glow):
				glow.queue_free()
			_chip_count = _chips.size()
			chips_changed.emit(_chip_count)
			_sfx(CHIP_SFX[_rng.randi() % CHIP_SFX.size()], -7.0, _rng.randf_range(0.95, 1.15)))
		await get_tree().create_timer(0.05).timeout
	await get_tree().create_timer(0.4).timeout


# ------------------------------------------------------------------ the Wild's colours, in 3D
## Choosing a Wild's colour: four chunky hand-cut chips float under the raised card, each one a
## crooked seven-sided lump of painted wood with a black edge, its name typed under it. Drawn in
## the card layer (pixelated like the rest). WildPicker does the clicking: it only says where.
const TYPE_FONT := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const TOKEN_DEPTH := 0.26
var _tokens: Array[Node3D] = []
var _token_title: Label3D


static func _rough_chip_mesh(seed_v: int, radius: float, height: float) -> ArrayMesh:
	# a low prism with uneven corners: nobody turned this on a lathe
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var n := 7
	var ring: Array[Vector2] = []
	for i: int in range(n):
		var a := TAU * i / n + r.randf_range(-0.18, 0.18)
		ring.append(Vector2(cos(a), sin(a)) * radius * r.randf_range(0.86, 1.08))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := height * 0.5
	var tilt := Vector2(r.randf_range(-1, 1), r.randf_range(-1, 1)) * height * 0.25
	for i: int in range(n):
		var p0 := ring[i]
		var p1 := ring[(i + 1) % n]
		var t0 := Vector3(p0.x, top + p0.dot(tilt) / radius, p0.y)
		var t1 := Vector3(p1.x, top + p1.dot(tilt) / radius, p1.y)
		var b0 := Vector3(p0.x, -top, p0.y)
		var b1 := Vector3(p1.x, -top, p1.y)
		var tc := Vector3(0, top, 0)
		st.set_color(Color(1, 1, 1))
		st.add_vertex(tc); st.add_vertex(t1); st.add_vertex(t0)
		st.set_color(Color(0.62, 0.62, 0.62))
		st.add_vertex(t0); st.add_vertex(t1); st.add_vertex(b1)
		st.add_vertex(t0); st.add_vertex(b1); st.add_vertex(b0)
	st.generate_normals()
	return st.commit()


func _token_label(text: String, size_px: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = TYPE_FONT
	l.font_size = size_px
	l.pixel_size = 0.00022
	l.outline_size = 10
	l.outline_modulate = Color(0.05, 0.03, 0.02)
	l.modulate = col
	l.no_depth_test = true
	l.shaded = false
	l.render_priority = 4
	l.outline_render_priority = 3
	_to_hand_layer(l)
	return l


## Shows the four chips at these screen points (in this view's own coordinates).
func wild_tokens_show(points: Array, names: Array, tints: Array) -> void:
	wild_tokens_hide()
	for i: int in range(points.size()):
		var root := Node3D.new()
		camera.add_child(root)
		root.position = camera.to_local(camera.project_position(points[i] / float(PIXEL_SHRINK), TOKEN_DEPTH))
		var body := MeshInstance3D.new()
		body.mesh = _rough_chip_mesh(31 + i * 7, 0.017, 0.006)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.albedo_color = (tints[i] as Color)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		body.material_override = m
		body.set_meta("tint", tints[i])
		body.rotation = Vector3(1.15, 0.0, randf_range(-0.2, 0.2))
		root.add_child(body)
		# the black edge: the same lump a size up, just behind it
		var edge := MeshInstance3D.new()
		edge.mesh = body.mesh
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = Color(0.05, 0.03, 0.02)
		em.cull_mode = BaseMaterial3D.CULL_DISABLED
		edge.material_override = em
		edge.scale = Vector3.ONE * 1.16
		edge.position = body.basis.inverse() * Vector3(0, 0, -0.004)
		body.add_child(edge)
		var name_l := _token_label(names[i], 44, Color(0.93, 0.86, 0.72))
		name_l.position = Vector3(0, -0.023, 0)
		root.add_child(name_l)
		_to_hand_layer(root)
		root.scale = Vector3.ONE * 0.01
		var t := create_tween()
		t.tween_interval(0.08 + i * 0.06)
		t.tween_property(root, "scale", Vector3.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tokens.append(root)
	_token_title = _token_label("¿Qué color?", 60, Color(0.95, 0.88, 0.72))
	camera.add_child(_token_title)
	var mid := Vector2.ZERO
	for p: Vector2 in points:
		mid += p / points.size()
	_token_title.position = camera.to_local(camera.project_position(mid / float(PIXEL_SHRINK), TOKEN_DEPTH)) + Vector3(0, -0.042, 0)
	var hint := _token_label("Clic derecho: te la guardas", 28, Color(0.85, 0.78, 0.65, 0.7))
	hint.position = Vector3(0, -0.014, 0)
	_token_title.add_child(hint)


## Each frame: the one under the mouse lifts, tilts and trembles; chosen >= 0: it jumps, the rest drop.
func wild_tokens_update(hover: int, chosen: int, delta: float) -> void:
	for i: int in range(_tokens.size()):
		var root := _tokens[i]
		if not is_instance_valid(root) or root.get_child_count() == 0:
			continue
		var body := root.get_child(0) as Node3D
		var want := 1.35 if i == hover else (0.85 if hover >= 0 else 1.0)
		if chosen >= 0:
			want = 1.7 if i == chosen else 0.0
		var s := lerpf(body.scale.x, want, 1.0 - exp(-delta * 16.0))
		body.scale = Vector3.ONE * s
		var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.0008 if i == hover and chosen < 0 else Vector3.ZERO
		body.position = Vector3(0, 0.006 * (s - 1.0), 0) + shake
		body.rotation.z = lerpf(body.rotation.z, 0.35 if i == hover else 0.0, 1.0 - exp(-delta * 10.0))
		var name_l := root.get_child(1) as Label3D
		name_l.modulate.a = clampf(s, 0.0, 1.0)
		# the one under the mouse lights up: its paint brightens and its rim glows; the others
		# step back a little (9/12: under the dimmed table they all looked switched off)
		var tint: Color = body.get_meta("tint", Color.WHITE)
		var lit := i == hover or i == chosen
		var target := tint.lightened(0.45) if lit else (tint.darkened(0.3) if hover >= 0 else tint)
		var m := body.material_override as StandardMaterial3D
		m.albedo_color = m.albedo_color.lerp(target, 1.0 - exp(-delta * 14.0))
		if body.get_child_count() > 0:
			var em := (body.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
			var rim := Color(1.0, 0.86, 0.55) if lit else Color(0.05, 0.03, 0.02)
			em.albedo_color = em.albedo_color.lerp(rim, 1.0 - exp(-delta * 14.0))
		name_l.modulate = Color(1.0, 0.95, 0.8, name_l.modulate.a) if lit else Color(0.8, 0.74, 0.62, name_l.modulate.a)


func wild_tokens_hide() -> void:
	for root in _tokens:
		if is_instance_valid(root):
			root.queue_free()
	_tokens.clear()
	if _token_title != null and is_instance_valid(_token_title):
		_token_title.queue_free()
	_token_title = null




# ------------------------------------------------------------------ your turn's fuse
## Your turn's clock: a fuse in the bottom left corner, a real rope in the scene (it gets the
## table's pixels and the spark's light). It comes up when your turn starts, burns from the right
## with the drawn fire, and drops away when the turn is over. The last seconds are counted over
## the spark, each number harder than the one before.
## 0..1: how much of your turn is left (<0: not your turn, the fuse is away)
var fuse_left := -1.0
var _fuse: Node3D
var _fuse_segs: Array[MeshInstance3D] = []
var _fuse_spark: Node3D
var _fuse_mats: Array[ShaderMaterial] = []
var _fuse_light: OmniLight3D
var _fuse_bits: CPUParticles3D
var _fuse_num: Label3D
var _fuse_show := 0.0
var _fuse_sec := 0
var _fuse_pop := 0.0
var _fuse_rope_mats: Array = []
## Each piece of cord has its ink line (a fatter black one just behind) and its shadow on the
## table (offset down-right, see-through).
var _fuse_ink: Array[MeshInstance3D] = []
var _fuse_shadow: Array[MeshInstance3D] = []
## How many seconds a whole fuse lasts (table_stage's turn).
var fuse_seconds := 15.0
const ROPE_COLS := [Color(0.66, 0.48, 0.3), Color(0.5, 0.35, 0.21)]
const ASH := Color(0.13, 0.1, 0.085)
const EMBER := Color(1.0, 0.45, 0.12)
const FUSE_SEGS := 96
const FUSE_DEPTH := 0.32
## (9/12: "la mecha queda un poco cubierta": it was behind your cards (0.34). In front of them
## now, and every size of it scaled by this so it looks the same as it did at 0.42)
const FUSE_K := FUSE_DEPTH / 0.42
## The burnt stretch left behind the flame (share of the fuse): ember, then ash, then gone.
const FUSE_ASH := 0.06
## (9/12: "no era 100% recta sino que tenía como profundidad e iba curvándose... y el fuego lo
## seguía") the cord lies on a surface going away from you: from near on the right it snakes
## back into the distance and comes forward again, so the far bends sit higher and thinner. The
## flame runs along it, bend by bend.
## Its bends (u = 0 where it starts, on the right .. 1 its end): across (X) and into the
## distance (Z), in units of its width on screen.
const FUSE_RECEDE := Vector2(0.9, 0.35)   # the surface going away: forward, up (camera's)


func _build_fuse() -> void:
	_fuse = Node3D.new()
	_world.add_child(_fuse)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.04, 0.025, 0.02)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color(0.0, 0.0, 0.0, 0.45)
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fuse_rope_mats.clear()
	for i: int in range(FUSE_SEGS):
		var m := StandardMaterial3D.new()     # (one each: the heat and the ash color them apart)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = ROPE_COLS[(i / 2) % 2]
		_fuse_rope_mats.append(m)
		for kind: int in range(3):
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			var r: float = [0.0026, 0.0040, 0.0034][kind] * FUSE_K
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = 1.0
			cm.radial_segments = 6
			cm.rings = 1
			mi.mesh = cm
			mi.material_override = [m, ink, shade][kind]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fuse.add_child(mi)
			[_fuse_segs, _fuse_ink, _fuse_shadow][kind].append(mi)
	_fuse_spark = Node3D.new()
	_fuse.add_child(_fuse_spark)
	for layer: Array in [[Vector2(0.016, 0.026), 0.0, 0.2, 0.1], [Vector2(0.01, 0.018), 0.05, 0.63, -0.1]]:
		var fl := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = layer[0]
		quad.center_offset = Vector3(0, (layer[0] as Vector2).y * 0.35, 0)
		fl.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = FLAME_SHADER
		m.set_shader_parameter("push", layer[1])
		m.set_shader_parameter("phase", layer[2])
		m.set_shader_parameter("lean", layer[3])
		m.set_shader_parameter("speed", 2.2)
		m.set_shader_parameter("intensity", 1.0)
		fl.material_override = m
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fuse_spark.add_child(fl)
		_fuse_mats.append(m)
	# sparks spitting off the burning end
	_fuse_bits = CPUParticles3D.new()
	_fuse_bits.amount = 8
	_fuse_bits.lifetime = 0.35
	_fuse_bits.direction = Vector3(0, 1, 0)
	_fuse_bits.spread = 70.0
	_fuse_bits.initial_velocity_min = 0.08
	_fuse_bits.initial_velocity_max = 0.2
	_fuse_bits.gravity = Vector3(0, -0.35, 0)
	_fuse_bits.scale_amount_min = 0.6
	_fuse_bits.scale_amount_max = 1.0
	var bq := QuadMesh.new()
	bq.size = Vector2(0.0014, 0.0014)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bm.albedo_color = Color(1.0, 0.5, 0.18)
	bq.material = bm
	_fuse_bits.mesh = bq
	_fuse_spark.add_child(_fuse_bits)
	_fuse_light = OmniLight3D.new()
	_fuse_light.light_color = Color(1.0, 0.55, 0.22)
	_fuse_light.omni_range = 0.25
	_fuse_light.shadow_enabled = false
	_fuse_spark.add_child(_fuse_light)
	_fuse_num = Label3D.new()
	_fuse_num.font = SIGN_FONT
	_fuse_num.font_size = 64
	_fuse_num.outline_size = 16
	_fuse_num.outline_modulate = Color(0.05, 0.03, 0.025)
	_fuse_num.pixel_size = 0.00045 * FUSE_K
	_fuse_num.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_fuse_num.no_depth_test = true
	_fuse_num.shaded = false
	_fuse_num.render_priority = 6
	_fuse_num.outline_render_priority = 5
	_fuse.add_child(_fuse_num)
	# (drawn with your cards, over your hands: down here the scene is behind them)
	_fuse_layers(_fuse)


func _fuse_layers(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = HAND_CARDS_LAYER
	for c: Node in n.get_children():
		_fuse_layers(c)


## A point of the fuse (t: 0 its far end .. 1 where it starts), out in the scene in front of the
## camera: laid on a surface going away, so it has depth. extra: pushed further back (its ink);
## nudge: moved on screen, in pixels (its shadow).
func _fuse_point(t: float, drop: float, extra := 0.0, nudge := Vector2.ZERO) -> Vector3:
	var vs := camera.get_viewport().get_visible_rect().size
	var a := camera.project_position(Vector2(vs.x * 0.66, vs.y * 0.988), FUSE_DEPTH)
	var b := camera.project_position(Vector2(vs.x * 0.34, vs.y * 0.988), FUSE_DEPTH)
	var w := a.distance_to(b)
	var bs := camera.global_transform.basis
	var fwd := -bs.z
	var recede := (fwd * FUSE_RECEDE.x + bs.y * FUSE_RECEDE.y).normalized()
	var u := 1.0 - t
	# across: right to left under your cards; away: a gentle bend back and forward again
	# (9/12: "se curva mucho, tiene que quedar bien debajo de mis cartas")
	var x := 0.5 - u + 0.03 * sin(u * TAU * 1.5 + 0.3)
	var z := 0.14 * (0.5 - 0.5 * cos(u * TAU * 1.25)) + 0.02 * sin(u * TAU * 3.0)
	var p := (a + b) * 0.5 + bs.x * w * x + recede * w * maxf(z, 0.0) - bs.y * w * 0.45 * drop
	if extra == 0.0 and nudge == Vector2.ZERO:
		return p
	var d := (p - camera.global_position).dot(fwd)
	return camera.project_position(camera.unproject_position(p) + nudge, d + extra)


func _update_fuse(delta: float) -> void:
	if _fuse == null:
		if fuse_left < 0.0:
			return
		_build_fuse()
	var on := fuse_left >= 0.0
	# it comes up into the corner (and drops away when your turn is over)
	_fuse_show = move_toward(_fuse_show, 1.0 if on else 0.0, delta * (4.0 if on else 3.0))
	_fuse.visible = _fuse_show > 0.01
	if not _fuse.visible:
		return
	var e := _fuse_show * _fuse_show * (3.0 - 2.0 * _fuse_show)
	var drop := 1.0 - e
	var k := clampf(fuse_left, 0.0, 1.0) if on else 1.0
	var seconds := fuse_left * fuse_seconds
	var heat_all := clampf((4.0 - seconds) / 4.0, 0.0, 1.0) if on else 0.0
	for i: int in range(FUSE_SEGS):
		var t0 := float(i) / FUSE_SEGS
		var t1 := float(i + 1) / FUSE_SEGS
		# the cord still to burn, and behind the flame its burnt end: ember, ash, gone
		var shown := t0 < k + FUSE_ASH
		for kind: int in range(3):
			var seg: MeshInstance3D = [_fuse_segs, _fuse_ink, _fuse_shadow][kind][i]
			seg.visible = shown
			if not shown:
				continue
			var extra: float = [0.0, 0.0025, 0.004][kind] * FUSE_K
			var nudge: Vector2 = [Vector2.ZERO, Vector2.ZERO, Vector2(3.0, 5.0)][kind]
			# (overlapping a hair: no seams in the coil's tight turns)
			var a := _fuse_point(maxf(t0 - 0.002, 0.0), drop, extra, nudge)
			var b := _fuse_point(t1 + 0.002, drop, extra, nudge)
			var along := b - a
			var length := along.length()
			if length < 0.00005:
				seg.visible = false
				continue
			var up := along / length
			var side := up.cross(camera.global_transform.basis.z).normalized()
			var fwd := side.cross(up)
			seg.global_transform = Transform3D(Basis(side, up * length, fwd), (a + b) * 0.5)
		if not shown:
			continue
		var m := _fuse_rope_mats[i] as StandardMaterial3D
		var base: Color = ROPE_COLS[(i / 2) % 2]          # (pairs of two shades: the twist)
		if t0 >= k:
			# burnt: glowing right behind the flame, charred further back
			var burnt := clampf((t0 - k) / FUSE_ASH, 0.0, 1.0)
			var glow := EMBER.lerp(Color(0.5, 0.12, 0.04), clampf(burnt * 2.5, 0.0, 1.0))
			m.albedo_color = glow.lerp(ASH, clampf(burnt * 1.6, 0.0, 1.0))
			_fuse_ink[i].visible = burnt < 0.85
		else:
			# the cord near the flame heats up (and all of it, the last seconds)
			var near := clampf(1.0 - (k - t1) / 0.05, 0.0, 1.0)
			var hot_c := base.lerp(Color(0.85, 0.3, 0.1), near * 0.7 * (0.8 + 0.2 * sin(_time * 20.0 + i)))
			m.albedo_color = hot_c.lerp(Color(0.75, 0.2, 0.08), heat_all * (0.4 + 0.3 * sin(_time * 12.0)))
	# the burning end
	var tip := _fuse_point(k, drop)
	var hot := on and seconds <= 4.0
	_fuse_spark.global_position = tip
	_fuse_spark.visible = on
	_fuse_bits.emitting = on
	var flick := 0.8 + 0.2 * sin(_time * (37.0 if hot else 19.0)) * sin(_time * 8.1)
	_fuse_spark.scale = Vector3.ONE * (1.0 + (0.5 if hot else 0.0)) * flick * e * FUSE_K
	_fuse_light.light_energy = (1.4 if hot else 0.8) * flick * e
	# the countdown over the spark: each number bigger, redder and shakier than the last
	var sec := ceili(seconds) if hot else 0
	if sec != _fuse_sec:
		_fuse_sec = sec
		_fuse_pop = 1.0
	_fuse_pop = move_toward(_fuse_pop, 0.0, delta * 3.5)
	_fuse_num.visible = sec > 0
	if sec > 0:
		var level := float(5 - sec)        # 1 at "4" .. 4 at "1"
		_fuse_num.text = str(sec)
		var shake := Vector3(sin(_time * 70.0), cos(_time * 53.0), 0.0) * 0.0012 * level * FUSE_K
		_fuse_num.global_position = tip + camera.global_transform.basis.y * (0.022 + 0.004 * level) * FUSE_K + shake
		# (9/12: not bigger each second: hotter. The color goes from ember to blood, the
		# outline glows, a beat of a pulse on each tick; the spark and the cord do the rest)
		_fuse_num.scale = Vector3.ONE * (1.0 + 0.12 * _fuse_pop)
		var heat := (level - 1.0) / 3.0
		_fuse_num.modulate = Color(1.0, 0.7, 0.3).lerp(Color(1.0, 0.16, 0.06), heat)
		_fuse_num.outline_modulate = Color(0.05, 0.03, 0.025).lerp(Color(0.45, 0.05, 0.0), heat * (0.6 + 0.4 * _fuse_pop))


# ------------------------------------------------------------------ the table's notes (3D)
## What he is up to (floating over his tower) and what the card under your mouse would do
## (floating over the pile, where it would land): words in the scene itself, small and soft,
## pixelated with it. Lines start with their tone: "g:" good for you, "b:" bad, "n:" neither.
const NOTE_INTENT_AT := Vector3(-0.46, TABLE_TOP + 0.3, 0.34)
const NOTE_PREVIEW_AT := Vector3(0.0, TABLE_TOP + 0.09, 0.36)
const NOTE_TONES := {"g:": Color(0.62, 0.9, 0.48), "b:": Color(1.0, 0.42, 0.28), "n:": Color(0.95, 0.88, 0.74)}
var _notes3d := {}        # kind -> {"labels": Array[Label3D], "key": String, "a": float, "want": float, "pop": float}


func set_notes3d(kind: String, lines: Array[String]) -> void:
	if not _notes3d.has(kind):
		_notes3d[kind] = {"labels": [], "key": "", "a": 0.0, "want": 0.0, "pop": 0.0}
	var n: Dictionary = _notes3d[kind]
	var key := "|".join(lines)
	n["want"] = 1.0 if not lines.is_empty() else 0.0
	if key == n["key"] or lines.is_empty():
		return
	n["key"] = key
	n["pop"] = 1.0
	var labels: Array = n["labels"]
	while labels.size() < lines.size():
		var l := Label3D.new()
		l.font = SIGN_FONT
		l.font_size = 44
		l.outline_size = 12
		l.outline_modulate = Color(0.05, 0.03, 0.025, 0.9)
		l.pixel_size = 0.0007
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.shaded = false
		l.double_sided = true
		l.render_priority = 5
		l.outline_render_priority = 4
		_world.add_child(l)
		labels.append(l)
	for i: int in range(labels.size()):
		var l: Label3D = labels[i]
		l.visible = i < lines.size()
		if i < lines.size():
			var line: String = lines[i]
			var tone := line.substr(0, 2)
			l.text = line.substr(2) if NOTE_TONES.has(tone) else line
			l.set_meta("col", NOTE_TONES.get(tone, NOTE_TONES["n:"]))
			l.set_meta("row", i)
	n["count"] = lines.size()


func _update_notes3d(delta: float) -> void:
	for kind: String in _notes3d:
		var n: Dictionary = _notes3d[kind]
		n["a"] = move_toward(float(n["a"]), float(n["want"]), delta * (5.0 if float(n["want"]) > 0.0 else 7.0))
		n["pop"] = move_toward(float(n["pop"]), 0.0, delta * 3.0)
		var base: Vector3 = NOTE_INTENT_AT if kind == "intent" else NOTE_PREVIEW_AT
		var count: int = n.get("count", 0)
		var step := 0.032
		for l: Label3D in n["labels"]:
			if not l.visible:
				continue
			var row: int = l.get_meta("row", 0)
			var col: Color = l.get_meta("col", Color.WHITE)
			# (stacked upward from the base for the preview, downward for his intent)
			var dy := (count - 1 - row) * step if kind == "preview" else -row * step
			var bob := sin(_time * 1.6 + row * 0.9) * 0.003
			var pop := float(n["pop"])
			l.position = base + Vector3(0, dy + bob + pop * 0.01, 0)
			l.scale = Vector3.ONE * (1.0 + 0.25 * pop * pop)
			l.modulate = Color(col, float(n["a"]))
			l.outline_modulate.a = 0.9 * float(n["a"])
