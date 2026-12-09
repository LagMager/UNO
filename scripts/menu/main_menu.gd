class_name MainMenu
extends Control

## The main menu is the porch of the Cantina, at the rim of Dante's Hell (InfernoRim). It is
## cozy out here: a lantern, lit windows, ash coming down slow as snow. The Forastero stands
## by the post and smokes. The options are planks nailed to a signpost (Quit is the skull that
## hangs from it), and each one sends him somewhere:
## - New Game: he walks in, cigar in hand; the camera follows at his back and stops
##   at the door. Inside, the Devil at the table lifts his head, his eyes light, and the doors
##   slam shut in your face. Then the run starts.
## - Load Game: on the crate, his revolver and a round for each saved run (an empty case for an
##   empty slot). Point at a round: a note beside it says where that run is. Click: loaded.
## - Settings: the phonograph (drag on it for the volume: the horn throws rings as loud as it
##   plays) and a card (face up, full screen). A note beside each says what it does.
## - Quit: he walks off along the cliff into the dark, smoking, as the lanterns die.
## Esc or right click goes back.

## slot: the save slot the new run goes to (-1: the first empty one).
signal play_requested(slot: int)
## A saved run picked from the posters (SaveGame slot).
signal continue_requested(slot: int)
signal debug_requested

const TITLE := "UNTITLED"          # (the game has no name yet)
## the menu's display face (title, signpost): Pirata One, a blackletter for a sign over the pit
## (Rye read as a cartoon western). The name RYE stays so every use follows.
const RYE := preload("res://assets/fonts/PirataOne-Regular.ttf")
const FELL := preload("res://assets/fonts/IMFellEnglish-Italic.ttf")
const TYPE := preload("res://assets/fonts/SpecialElite-Regular.ttf")
const HAND := preload("res://assets/fonts/PatrickHand-Regular.ttf")    # chalk and pencil (OFL)
const PAPER := Color(0.91, 0.85, 0.71)
const PEN := Color(0.12, 0.07, 0.04)
const WALL_TEX := preload("res://assets/textures/menu/wall_planks.png")
const PLANKS := preload("res://assets/textures/menu/ph_brown_planks_05.jpg")
const WOOD_TEX := preload("res://assets/textures/wood_grain.png")
const UM := "res://assets/models/menu/umbral/"
const CANTINA_SCALE := 0.8          # the Tripo building at 80 %: its door is 2.1 m tall
const PLANKS_TEX := preload("res://assets/textures/menu/umbral/um_planks.jpg")
const CARD_FACE := preload("res://assets/cards/faces/wild.png")
const CARD_BACK := preload("res://assets/cards/faces/back.png")
const PH := "res://assets/models/menu/ph/"
const MUSIC := preload("res://assets/audio/menu/menu_porch_lofi.wav")   # (the old synth loop, unused: the menu song is MusicDirector.MENU)
const DRONE := preload("res://assets/audio/menu/menu_cantina_drone.wav")
const SFX := {
	"door": preload("res://assets/audio/menu/menu_batwing.wav"),
	"step": preload("res://assets/audio/menu/menu_step.wav"),
	"crank": preload("res://assets/audio/menu/menu_crank.wav"),
	"sting": preload("res://assets/audio/menu/menu_sting.wav"),
	"whoosh": preload("res://assets/audio/menu/menu_whoosh.wav"),
	"impact": preload("res://assets/audio/menu/menu_impact.wav"),
	"scratch": preload("res://assets/audio/menu/menu_scratch.wav"),
	"rip": preload("res://assets/audio/menu/menu_rip.wav"),
	"cock": preload("res://assets/audio/menu/menu_cock.wav"),
	"knock": preload("res://assets/audio/menu/menu_knock.wav"),
	"slam": preload("res://assets/audio/menu/menu_slam.wav"),
	"shot": preload("res://assets/sfx/gunshot.wav"),
	"spin": preload("res://assets/audio/menu/menu_spin.wav"),
}
const SETTINGS_PATH := "user://settings.cfg"
const SettingsScript = preload("res://scripts/menu/settings_panel.gd")
const ForasteroScript = preload("res://scripts/menu/forastero.gd")
const RimScript = preload("res://scripts/menu/inferno_rim.gd")
const BackdropScript = preload("res://scripts/menu/backdrop_layers.gd")
const PIXEL_SHRINK := 2
const PORCH_Y := 0.664               # the top of the porch deck (the model's)
const DOOR_X := -1.4
const INTERIOR := 2                 # render layer of the inside of the Cantina
const CREAM := Color(0.9, 0.8, 0.6)
const FOG := Color("#0c0b11")
const OUTLINE := preload("res://resources/shaders/outline.gdshader")
const OUTLINE_PX := preload("res://resources/shaders/outline_px.gdshader")
const MAN_INK_PX := 2.0               # the Forastero's ink line, in pixels of the 3D (half-res) render
const PIT_SOUND := preload("res://assets/audio/menu/menu_pit.wav")
const USE_SYNTH_MUSIC := false     # (the menu song is played by MusicDirector, with fades)
const SFX_ON := true                 # (back on, 7/12/2026: the user asked for the sounds back)
const EMBER := Color(1.0, 0.45, 0.15)
const ASH := Color(0.36, 0.33, 0.3)
const INK := Color(0.14, 0.09, 0.05)
const INK_RED := Color(0.55, 0.08, 0.03)
# where he stands, where the camera looks from
const POST_SPOT := Vector3(2.12, 0.0, 2.3)     # on the ground, his back to the porch's corner post
const POST_YAW := 0.29
const PHONO_AT := Vector3(-0.25, PORCH_Y, 0.5)      # the side table under the phonograph
const CRATE_AT := Vector3(1.95, PORCH_Y, 0.45)       # the crate with his revolver and the rounds
const CRATE_TOP := CRATE_AT + Vector3(0, 0.5, 0)
const ROUND_SCALE := 1.8                             # the rounds, a little larger than life
const GUN_SCALE := 0.85                              # his revolver, behind the rounds (small enough to leave them clear)
const SPIN_CLICKS := [0.0, 0.045, 0.097, 0.158, 0.228, 0.309, 0.404, 0.514, 0.641, 0.788, 0.958]   # menu_spin.wav
const CHAMBER := Vector3(0.019, 0.0, 0.0)            # a chamber, from the cylinder's axis (the gun's own space)
const SIGN_AT := Vector3(3.3, 0.0, 4.3)       # right of him, under the title in the low porch view, on solid
                                              # ground (the lip of the bluff runs at about x = 3.9)
const SIGN_SCALE := 0.85
const EDGE_LANTERNS := [Vector3(3.8, 0.4, 1.1), Vector3(4.0, -0.3, 5.2)]   # (x, yaw, z) on the lip
const SKULL_AT := Vector3(-0.045, 0.82, 0.09)     # the skull on the signpost (its face), in the sign's space
const QUIT_WORD_AT := Vector3(-0.36, 0.81, 0.11)   # on the last plank (its middle), left of the skull
const CHAIR_SPOT := Vector3(DOOR_X, PORCH_Y, -4.35)
const TABLE_AT := Vector3(DOOR_X, PORCH_Y, -5.4)
const TABLE_H := 0.9
const DEVIL_SCALE := 1.26            # the model is 1.9 m: 2.4 m standing, a head over the Forastero
const DEVIL_SEAT := 0.6
const DEVIL_BACK := 1.02             # his chair, behind the table
const DEVIL_FACE := Vector3(0.0, 0.04, 0.055)     # his face, from his head bone, in the rig's space
const GLARE_SHADER := preload("res://resources/shaders/face_glare.gdshader")
const VIEWS := {
	"porch": [Vector3(1.0, 0.22, 4.6), Vector3(5.8, 2.3, 1.6), 58.0],     # from his boots, looking up past him and the sign to the pit
	"phono": [Vector3(2.9, 1.65, 2.55), Vector3(1.85, 1.45, 0.1), 40.0],
}
const SLOTS_SHOWN := 3
const ROMAN := ["I", "II", "III"]

var view: SubViewportContainer
var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D
var _env: Environment
var _rim: InfernoRim
var _layers: BackdropLayers
var man: Forastero
var _place := "porch"           # porch, phono, posters, held, gone
var _busy := false              # he is doing something: nothing can be picked
var _seq := 0                   # bumps when a sequence is cut short
var _targets: Array = []        # {place, node, half, action, when, label, plank, edge, heat}
var _hot := -1
var _time := 0.0
var _gaze := Vector2.ZERO
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_fov := 55.0
var _cam_goal: Array = []       # [pos, look, fov]
var _cam_follow: Callable       # while set, the camera follows it (returns [pos, look, fov])
var _cam_speed := 4.5
## How the camera gets from one place to the next (F2 switches, to compare):
## "orbit": it swings round the Forastero, who stays the pivot in the foreground;
## "rail": it slides along a rail in front of the porch, like a diorama, the layers in parallax.
var camera_mode := "rail"
var _station := "porch"
var _cam_vel := Vector3.ZERO
var _look_vel := Vector3.ZERO
var _fov_vel := 0.0
var _oyaw := 0.0
var _oyaw_v := 0.0
var _odist := 4.5
var _odist_v := 0.0
var _oh := 0.5
var _oh_v := 0.0
const STIFF := 120.0                # the springs: quick, a hair past, back
const DAMP := 15.0
var _shake := 0.0
var _volume := 0.8
var _music_vol := 0.8
var _fullscreen := false
var _saves: Array = []
var _overwrite := false
var _overwrite_slot := -1
var _load_slot := -1
# things in the scene that move
var _lantern_light: OmniLight3D
var _post_light: OmniLight3D
var _edge_lights: Array[OmniLight3D] = []
var _window_lights: Array[OmniLight3D] = []
var _rocker: Node3D
var _planks: Array[Node3D] = []
var _plank_actions: Array = []
var _plank_labels: Array[Label3D] = []
var _leaves: Array[Node3D] = []    # the batwing doors' hinges
var _door_open := 0.0
var _door_v := 0.0
var _door_push := 0.0              # how hard they are being pushed open (0: let go)
var _crank: Node3D                  # (unused: kept for the tests)
var _phono: Node3D
var _card: Node3D                   # the card on the table: face up = full screen
var _card_turn := 0.0
var _card_label: Label3D
var _static: AudioStreamPlayer
var _static_gain := 0.0
var _modal: PanelContainer         # (no longer built: the side note does it)
var _tip: PanelContainer
var _tip_title: Label
var _hint_tag: PanelContainer
var _tip_value: Label
var _tip_how: Label
var _dragging_vol := false
var _vol_slider: HSlider
var _music_slider: HSlider
var _hover_ink: ShaderMaterial
var _ink_mat: ShaderMaterial
var _devil: Node3D
var _lamp_flame: OmniLight3D
var _cranking := 0.0
var _plate_rows := {}              # "volume"/"music" -> Array of notch meshes; "screen" -> Label3D
var _rounds: Array[Node3D] = []       # one per slot: a live round, or an empty case lying down
var _round_marks: Array[Label3D] = []
var _ledger: MenuLedger            # the Load Game and Settings pages, over the dimmed scene

var _round_lift := -1                  # the round taken up to load
var _gun: Node3D
var _gun_home := Transform3D()
var _gun_spin := 0.0                  # the cylinder spinning: the gun rattles with each click
var _drum: Node3D                       # its cylinder (a part of its own: it turns on the barrel's axis)
var _cyl_angle := 0.0
var _cyl_vel := 0.0
var _title: Label
var _title_sub: Label
var _waves: CPUParticles3D             # the rings the horn throws, as loud as it plays
var _wave_mat: StandardMaterial3D
var _vol_bar: Array[ColorRect] = []
var _tip_bar: HBoxContainer
var _vol_step := -1
var _phono_kick := 0.0
var _phono_base := Vector3.ZERO
var _skull_eyes: Array[MeshInstance3D] = []
var _skull_light: OmniLight3D
var _doors: Array[Node3D] = []         # the solid doors inside the batwings: they slam at the end
var _doors_shut := 0.0
var _door_slam := false               # the batwings slam shut (no swinging through)
var _devil_eyes: Array[MeshInstance3D] = []
var _devil_eye_light: OmniLight3D
var _devil_glare := 0.0
var _devil_glare_to := 0.0
var _devil_look: LookAtModifier3D
var _devil_live: DevilLive
var _devil_shift := 6.0
var _devil_look_to := 0.0
var _spill: OmniLight3D
var _lights_out := false              # Quit: the lanterns gutter and die
var _dark := 0.0               # the night coming in through the open door
var _lamp: Node3D
var _lamp_spot: SpotLight3D
var _lamp_glow: OmniLight3D
var _lamp_kill := 0.0              # the lamp gutters when you come in
var _devil_anim: AnimationPlayer
var _devil_clip := "idle"
var _music: AudioStreamPlayer
var _pit: AudioStreamPlayer       # the roar and the wind from the pit
var _drone: AudioStreamPlayer
var _music_gain := 1.0
var _drone_gain := 0.0
var _music_to := 1.0
var _drone_to := 0.0
var _hits: Control
var _hint: Label
var _sub: Label
var _fade: ColorRect
var _fade_to := 0.0
var _butt: Node3D
var _still: TextureRect          # the shot we are leaving, dissolving away
var _still_tw: Tween
var _fade_rate := 0.45
var _music_kick := 0.0
var _lamp_kick := 0.0
var _fidget_t := 3.0
var _fidget_until := 0.0
var _last_hot := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_settings()
	_build_view()
	_build_overlay()
	_build_cantina()
	_build_porch_props()
	_build_mist()
	_build_settings_corner()
	_build_rounds()
	_build_signpost()
	_build_interior()
	_build_weather()
	man = ForasteroScript.new()
	_world.add_child(man)
	man.steps = func() -> void: _sfx("step", -14.0, randf_range(0.85, 1.15))
	_build_audio()
	_ink_outline()
	_build_ledger()
	visibility_changed.connect(func() -> void:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
		if not visible:
			MusicDirector.stop(1.5)          # (out of the menu: the next scene starts in silence)
			_music.stop()
			_pit.stop()
			_drone.stop())
	open()


func open() -> void:
	visible = true
	_seq += 1
	_busy = false
	_place = "porch"
	_overwrite = false
	_hot = -1
	_cam_follow = Callable()
	_fade_to = 0.0
	_fade_rate = 0.45
	_fade.color.a = 0.0
	if _still != null:
		_still.visible = false
	_sub.text = ""
	_door_open = 0.0
	_door_v = 0.0
	_door_push = 0.0
	_lamp_kill = 0.0
	_round_lift = -1
	if not _choices.is_empty():
		_hide_dialogs()
	for r: Node3D in _rounds:
		if r.get_parent() != _world:
			r.reparent(_world, false)
		r.visible = true
		r.scale = Vector3.ONE * ROUND_SCALE
	_gun_spin = 0.0
	_cyl_vel = 0.0
	_cyl_angle = 0.0
	_sub.text = ""
	_fill_rounds()
	_doors_shut = 0.0
	_door_slam = false
	_lights_out = false
	_dark = 0.0
	_devil_glare = 0.0
	_devil_glare_to = 0.0
	_devil_look_to = 0.0
	if _devil_live != null:
		_devil_live.amused = 0.0
	if _spill != null:
		_spill.visible = true
	if _butt != null:
		_butt.queue_free()
		_butt = null
	if man != null:
		man.visible = true
		man.reset()                          # (he may be smoking or just standing)
		man.place(POST_SPOT, POST_YAW)
	_dragging_vol = false
	if _ledger != null:
		_ledger.visible = false
		_ledger.is_open = false
	_set_view("porch", true)
	_music_to = 1.0
	_drone_to = 0.0
	_music_gain = 1.0
	_drone_gain = 0.0
	# the synthesized music stays off (the user finds it awful); the ambience is independent of it
	if _music != null and is_inside_tree():
		if USE_SYNTH_MUSIC:
			_music.play()
		# (no pit roar: the user found it noise; the menu has its own song, faded in)
		MusicDirector.play(MusicDirector.MENU, 2.5)
		_drone.stop()
	_play_devil("sit_lean")


## For tests: run a plank by index (0 New Game, 1 Load Game, 2 Settings, 3 Quit).
func choose(index: int) -> void:
	(_plank_actions[index] as Callable).call()


# ------------------------------------------------------------------ the view
func _build_view() -> void:
	view = SubViewportContainer.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.stretch = true
	view.stretch_shrink = PIXEL_SHRINK
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dither := ShaderMaterial.new()
	dither.shader = preload("res://resources/shaders/pixel_dither.gdshader")
	# a light hand on the finish: fewer, softer dither steps (the menu read as noise)
	dither.set_shader_parameter("black_crush", 0.0)
	# (lighter still: the Forastero and the background read cleaner; the grit went to the sign)
	dither.set_shader_parameter("dither_amount", 0.34)
	dither.set_shader_parameter("levels", 22.0)
	dither.set_shader_parameter("contrast", 1.06)
	view.material = dither
	add_child(view)
	_viewport = SubViewport.new()
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.own_world_3d = true
	view.add_child(_viewport)
	_world = Node3D.new()
	_viewport.add_child(_world)
	_rim = RimScript.new()
	_world.add_child(_rim)
	_rim.thunder = func() -> void: _sfx("sting", -20.0, 0.55)
	_layers = BackdropScript.new()
	_world.add_child(_layers)
	var pv: Array = VIEWS["porch"]
	_layers.build(pv[0], pv[1], pv[2], 16.0 / 9.0, Vector3(InfernoRim.CENTER.x, 0.0, InfernoRim.CENTER.y))
	# (hidden: these flat cards were cut for the old, higher porch view; from down at his boots
	# one showed as a black block over the sky. The rim's own ridges and the sky's vortex suffice)
	_layers.visible = false
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = _rim.sky_material
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#56618a")
	_env.ambient_light_energy = 0.3      # (darker: night is falling over the pit)
	_env.tonemap_exposure = 0.92
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.55
	_env.glow_bloom = 0.04
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_light_color = FOG
	_env.fog_density = 1.0
	_env.fog_depth_begin = 14.0
	_env.fog_depth_end = 110.0
	_env.fog_depth_curve = 1.1
	_env.fog_sky_affect = 0.0
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 0.92
	var we := WorldEnvironment.new()
	we.environment = _env
	_world.add_child(we)
	# dusk light from beyond the pit: it rims the crags, the posts, his hat
	var dusk := DirectionalLight3D.new()
	dusk.light_color = Color(0.7, 0.66, 0.78)        # a cold moon on the ground he stands on
	dusk.light_energy = 0.24
	dusk.shadow_enabled = true
	dusk.directional_shadow_max_distance = 40.0
	dusk.light_cull_mask = 1
	_world.add_child(dusk)
	dusk.look_at_from_position(Vector3.ZERO, Vector3(-0.15, -0.32, 1.0))
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = 600.0
	_world.add_child(_camera)
	var film := ColorRect.new()
	film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://resources/shaders/film_look.gdshader")
	fm.set_shader_parameter("grain", 0.035)
	fm.set_shader_parameter("vignette", 0.45)
	film.material = fm
	add_child(film)


# ------------------------------------------------------------------ helpers
func _mat(tex: Texture2D, tint: Color, scale := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.roughness = 1.0
	return m


func _flat(col: Color, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m


## Crisp textures on a model: nearest pixels (like the rest of the drawing) and anisotropic
## filtering, so a wall seen at an angle in the low-resolution render doesn't smear.
func _sharpen(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i: int in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null:
				mat = mat.duplicate() as BaseMaterial3D
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
				mat.metallic = 0.0
				# the Tripo paint is muddy up close: flat bands of light and a duller, darker
				# texture, so the building reads by its shapes and its light, not its smears
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
				mat.albedo_color = Color(0.66, 0.58, 0.52)
				mat.normal_scale = 0.6
				mi.set_surface_override_material(i, mat)


func _box(size: Vector3, at: Vector3, m: Material, parent: Node3D = null, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.layers = layer
	(parent if parent != null else _world).add_child(mi)
	return mi


func _cyl(r_top: float, r_bottom: float, h: float, at: Vector3, m: Material, parent: Node3D = null, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = 14
	mi.mesh = c
	mi.material_override = m
	mi.position = at
	mi.layers = layer
	(parent if parent != null else _world).add_child(mi)
	return mi


func _text(text: String, font: Font, size: int, pixel: float, col: Color, at: Vector3, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = at
	(parent if parent != null else _world).add_child(l)
	return l


## A Poly Haven model, standing on `floor` at (x, z), turned, scaled to `height` metres tall.
func _ph(name: String, at: Vector3, yaw: float, height := 0.0, parent: Node3D = null) -> Node3D:
	var scene: PackedScene = load(PH + name + "/" + name + "_1k.gltf")
	var n := scene.instantiate() as Node3D
	(parent if parent != null else _world).add_child(n)
	var box := _aabb(n)
	var s := 1.0 if height <= 0.0 or box.size.y <= 0.0 else height / box.size.y
	n.scale = Vector3.ONE * s
	n.rotation.y = yaw
	n.position = at - Vector3(0, box.position.y * s, 0)
	return n


func _aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for v: Node in root.find_children("*", "VisualInstance3D", true, false):
		var vi := v as VisualInstance3D
		var t := root.global_transform.affine_inverse() * vi.global_transform
		var b := t * vi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _set_layer(root: Node, layer: int) -> void:
	for v: Node in root.find_children("*", "VisualInstance3D", true, false):
		(v as VisualInstance3D).layers = layer
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers = layer


# ------------------------------------------------------------------ the Cantina, outside
func _build_cantina() -> void:
	# the building (Tripo, optimized in Blender): scaled so its door is the right size, its
	# front wall on z = 0 and its door on DOOR_X
	var b := (load(UM + "um_cantina_front.glb") as PackedScene).instantiate() as Node3D
	b.scale = Vector3.ONE * CANTINA_SCALE
	b.position = Vector3(DOOR_X - 0.02, 0.0, -0.92 * CANTINA_SCALE)
	_world.add_child(b)
	_sharpen(b)
	# the name on its signboard, painted
	var title := _text("CANTINA", RYE, 150, 0.0023, CREAM, Vector3(DOOR_X, 4.42, 0.2))
	title.outline_size = 14
	title.outline_modulate = Color(0.1, 0.05, 0.03, 0.9)
	# the words of the gate, cut over the door (Canto III)
	var words := _text("per me si va ne la città dolente\nlasciate ogne speranza, voi ch'intrate", FELL, 30, 0.0011,
		Color(0.16, 0.13, 0.11), Vector3(DOOR_X, PORCH_Y + 2.25, 0.08))
	words.line_spacing = -4.0
	# light in the windows and through the door
	for wx: float in [DOOR_X - 2.2, DOOR_X + 2.2]:
		var wl := OmniLight3D.new()
		wl.light_color = Color(1.0, 0.6, 0.3)
		wl.light_energy = 0.9
		wl.omni_range = 3.6
		wl.position = Vector3(wx, PORCH_Y + 1.3, 0.7)
		wl.light_cull_mask = 1
		_world.add_child(wl)
		_window_lights.append(wl)
	# the batwing doors: two leaves (one model) on hinges at the sides of the doorway
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(DOOR_X + side * 0.5, PORCH_Y + 0.3, 0.0)
		_world.add_child(hinge)
		var leaf := (load(UM + "um_batwing.glb") as PackedScene).instantiate() as Node3D
		leaf.scale = Vector3(1.0, 0.92, 0.55)
		leaf.rotation.y = -side * PI * 0.5
		leaf.position = Vector3(-side * 0.25, 0, 0)
		hinge.add_child(leaf)
		_leaves.append(hinge)
	# the night coming in through the open door (gone when the doors shut)
	_spill = OmniLight3D.new()
	_spill.light_color = Color(0.55, 0.5, 0.75)
	_spill.light_energy = 0.8
	_spill.omni_range = 4.5
	_spill.light_cull_mask = INTERIOR
	_spill.position = Vector3(DOOR_X, PORCH_Y + 1.6, -0.6)
	_world.add_child(_spill)
	# the lantern under the porch roof, by the door
	_ph("wooden_lantern_01", Vector3(DOOR_X + 0.95, PORCH_Y + 1.75, 1.35), 0.3, 0.42)
	var bulb := _cyl(0.05, 0.05, 0.12, Vector3(DOOR_X + 0.95, PORCH_Y + 1.92, 1.35), _flat(Color(1.0, 0.7, 0.35), 4.0))
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_light = OmniLight3D.new()
	_lantern_light.light_color = Color(1.0, 0.64, 0.32)
	_lantern_light.light_energy = 2.4
	_lantern_light.omni_range = 7.0
	_lantern_light.shadow_enabled = true
	_lantern_light.light_cull_mask = 1
	_lantern_light.position = Vector3(DOOR_X + 0.95, PORCH_Y + 1.85, 1.55)
	_world.add_child(_lantern_light)


## Low cloud and banks of mist drifting over the abyss, between the lip of the bluff and the far
## ridges: from down at his boots the land below the sky felt empty, and its edge read as one
## straight line. Cards that face the camera (mist_card.gdshader), at many distances and heights.
func _build_mist() -> void:
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.012
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	var rng := RandomNumberGenerator.new()
	rng.seed = 666
	var eye: Vector3 = VIEWS["porch"][0]
	var look: Vector3 = VIEWS["porch"][1]
	var fwd := Vector3(look.x - eye.x, 0.0, look.z - eye.z).normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	for i: int in range(22):
		var d := rng.randf_range(11.0, 70.0)
		var at := eye + fwd * d + side * rng.randf_range(-0.75, 0.75) * d
		at.y = rng.randf_range(-1.0, 0.6) + (rng.randf_range(1.5, 5.0) if rng.randf() < 0.3 else 0.0) + d * 0.015
		var w := rng.randf_range(0.55, 0.95) * d
		var m := ShaderMaterial.new()
		m.shader = preload("res://resources/shaders/mist_card.gdshader")
		m.set_shader_parameter("noise", nt)
		m.set_shader_parameter("seed", rng.randf() * 10.0)
		m.set_shader_parameter("drift", rng.randf_range(0.004, 0.012) * (1.0 if rng.randf() < 0.5 else -1.0))
		m.set_shader_parameter("opacity", clampf(1.15 - d / 80.0, 0.45, 0.95))
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = at
		mi.scale = Vector3(w, w * rng.randf_range(0.28, 0.42), 1.0)
		mi.sorting_offset = -d          # far ones drawn first
		_world.add_child(mi)


func _build_porch_props() -> void:
	_rocker = _ph("Rockingchair_01", Vector3(-4.3, PORCH_Y, 1.0), 0.5, 1.05)
	_ph("wine_barrel_01", Vector3(-4.95, PORCH_Y, 0.45), 0.2, 0.9)
	_ph("wooden_crate_01", Vector3(1.95, PORCH_Y, 0.45), 0.15, 0.5)
	_ph("wooden_bucket_01", SIGN_AT + Vector3(-0.45, 0.0, 0.35), 0.0, 0.32)   # by the signpost
	# a lantern hung on his post, so the warm light is on him
	_ph("wooden_lantern_01", Vector3(1.86, PORCH_Y + 1.35, 2.05), -0.4, 0.34)
	var glass := _cyl(0.04, 0.04, 0.1, Vector3(1.86, PORCH_Y + 1.49, 2.05), _flat(Color(1.0, 0.7, 0.35), 4.0))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_post_light = OmniLight3D.new()
	_post_light.light_color = Color(1.0, 0.62, 0.3)
	_post_light.light_energy = 2.6
	_post_light.omni_range = 5.5
	_post_light.light_cull_mask = 1
	_post_light.position = Vector3(1.8, PORCH_Y + 1.5, 2.35)
	_world.add_child(_post_light)
	_ph("side_table_01", PHONO_AT, 0.0, 0.7)
	# two lanterns on stakes at the cliff's edge, by the signpost: warm light on the ground he
	# stands on, and past them the drop
	for at: Vector3 in EDGE_LANTERNS:
		var y := _rim.height(at.x, at.z)
		var base := Vector3(at.x, y, at.z)
		_cyl(0.035, 0.045, 1.5, base + Vector3(0, 0.75, 0), _mat(WOOD_TEX, Color(0.3, 0.2, 0.13), 1.0))
		_box(Vector3(0.32, 0.04, 0.04), base + Vector3(0.12, 1.45, 0), _mat(WOOD_TEX, Color(0.3, 0.2, 0.13), 1.0))
		_ph("wooden_lantern_01", base + Vector3(0.26, 1.08, 0), at.y, 0.34)
		var flame := _cyl(0.04, 0.04, 0.1, base + Vector3(0.26, 1.22, 0), _flat(Color(1.0, 0.7, 0.35), 4.0))
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# a halo round the flame, so the lantern reads as lit even from down at his boots (where
		# the box hides the flame and its light only falls on the dirt)
		var halo := MeshInstance3D.new()
		var hq := QuadMesh.new()
		hq.size = Vector2(0.55, 0.55)
		halo.mesh = hq
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hm.no_depth_test = false
		var hg := Gradient.new()
		hg.set_color(0, Color(1.0, 0.62, 0.28, 0.45))
		hg.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
		var ht := GradientTexture2D.new()
		ht.gradient = hg
		ht.fill = GradientTexture2D.FILL_RADIAL
		ht.fill_from = Vector2(0.5, 0.5)
		ht.fill_to = Vector2(0.5, 0.0)
		hm.albedo_texture = ht
		halo.material_override = hm
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = base + Vector3(0.26, 1.24, 0)
		_world.add_child(halo)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = 2.4
		l.omni_range = 6.5
		l.shadow_enabled = true
		l.light_cull_mask = 1
		l.position = base + Vector3(0.26, 1.25, 0.1)
		_world.add_child(l)
		_edge_lights.append(l)


## Settings: on the side table by the door, the phonograph (volume: point at it and it hisses
## static; click it and its little panel opens) and a card (click it and it flips: face up is
## full screen, face down a window).
func _build_settings_corner() -> void:
	var top := PHONO_AT + Vector3(0, 0.7, 0)
	_phono = (load(UM + "um_phonograph.glb") as PackedScene).instantiate() as Node3D
	_phono.position = top + Vector3(0.05, 0, -0.04)
	_phono.rotation.y = PI + 0.35            # the horn to the porch
	_world.add_child(_phono)
	_build_waves()
	_lamp_flame = OmniLight3D.new()
	_lamp_flame.light_color = Color(1.0, 0.66, 0.32)
	_lamp_flame.light_energy = 0.35
	_lamp_flame.omni_range = 2.5
	_lamp_flame.light_cull_mask = 1
	_lamp_flame.position = top + Vector3(0.2, 0.6, 0.5)
	_world.add_child(_lamp_flame)
	var box := _aabb(_phono)
	var hit := Node3D.new()
	_world.add_child(hit)
	hit.global_position = _phono.global_position + Vector3(0, box.size.y * 0.5, 0)
	hit.rotation.y = 0.0
	_add_target("phono", hit, Vector2(0.28, 0.36), func() -> void: pass)
	_targets[_targets.size() - 1]["mats"] = _hover_mats(_phono)
	_targets[_targets.size() - 1]["static"] = true
	_targets[_targets.size() - 1]["tip"] = func() -> Array:
		return ["VOLUMEN", "%d%%" % roundi(_volume * 100.0),
			"Más fuerte suena, más fuerte suena todo. Arrastra arriba o abajo sobre el fonógrafo, o gira la rueda."]
	# the card: face and back, lying on the table
	_card = Node3D.new()
	_card.position = top + Vector3(-0.17, 0.004, 0.17)
	_card.rotation.y = 0.35
	_world.add_child(_card)
	for face: bool in [true, false]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.09, 0.13)
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.albedo_texture = CARD_FACE if face else CARD_BACK
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		q.material_override = m
		q.rotation.x = -PI * 0.5 if face else PI * 0.5
		q.position.y = 0.001 if face else -0.001
		_card.add_child(q)
	_add_target("phono", _card, Vector2(0.09, 0.09), func() -> void:
		_fullscreen = not _fullscreen
		_sfx("knock", -6.0, 1.6)
		_save_settings())
	_targets[_targets.size() - 1]["mats"] = _hover_mats(_card)
	_targets[_targets.size() - 1]["tip"] = func() -> Array:
		return ["PANTALLA", "Pantalla completa" if _fullscreen else "Ventana",
			"Boca arriba, pantalla completa. Boca abajo, ventana. Haz clic para voltear la carta."]
	_card_label = _text("", TYPE, 34, 0.0009, CREAM, top + Vector3(-0.17, 0.006, 0.31))
	_card_label.rotation.x = -PI * 0.5
	_card_label.rotation.y = 0.35
	_build_tip()
	_refresh_plate()


## The rings the horn throws while you point at it or drag the volume: as many, as big and as
## bright as it plays loud. At zero it is still.
func _build_waves() -> void:
	_waves = CPUParticles3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.085
	ring.outer_radius = 0.1
	ring.rings = 24
	ring.ring_segments = 4
	_wave_mat = StandardMaterial3D.new()
	_wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_mat.vertex_color_use_as_albedo = true
	_wave_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring.material = _wave_mat
	_waves.mesh = ring
	_waves.amount = 7
	_waves.lifetime = 1.1
	_waves.emitting = false
	_waves.local_coords = true
	_waves.direction = Vector3(0, 1, 0)
	_waves.spread = 0.0
	_waves.gravity = Vector3.ZERO
	_waves.initial_velocity_min = 0.45
	_waves.initial_velocity_max = 0.45
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.7))
	grow.add_point(Vector2(1, 2.6))
	_waves.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.7, 0.35, 0.0))
	fade.add_point(0.15, Color(1.0, 0.65, 0.3, 0.55))
	fade.set_color(fade.get_point_count() - 1, Color(1.0, 0.45, 0.15, 0.0))
	_waves.color_ramp = fade
	# at the horn's mouth (the phonograph's own space: the horn opens toward its -Z), the
	# rings' axis (their Y) along the horn
	_waves.position = Vector3(0.02, 0.47, -0.5)
	_waves.rotation.x = -PI * 0.5 + 0.25
	_phono.add_child(_waves)


## The materials of a thing that get an ember outline while you point at it.
func _hover_mats(root: Node) -> Array:
	var out: Array = []
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.material_override != null:
			out.append(mi.material_override)
			continue
		for i: int in range(mi.mesh.get_surface_count()):
			var src := mi.get_active_material(i)
			if src == null:
				continue
			var c := src.duplicate() as Material
			mi.set_surface_override_material(i, c)
			out.append(c)
	return out


## The note that opens beside the phonograph or the card while you point at them, and says
## what they do (the same as the old menu's, beside the chips and the card).
func _build_tip() -> void:
	# a scrap of old paper pinned beside what you point at (the default panel read as a debug box)
	_tip = PanelContainer.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.custom_minimum_size = Vector2(270, 0)
	_tip.modulate.a = 0.0
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = PEN
	paper.set_border_width_all(2)
	paper.content_margin_left = 18
	paper.content_margin_right = 18
	paper.content_margin_top = 12
	paper.content_margin_bottom = 14
	paper.shadow_color = Color(0, 0, 0, 0.55)
	paper.shadow_size = 7
	paper.shadow_offset = Vector2(5, 6)
	_tip.add_theme_stylebox_override("panel", paper)
	_tip.rotation_degrees = -1.6
	add_child(_tip)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(col)
	_tip_title = Label.new()
	_tip_title.add_theme_font_override("font", RYE)
	_tip_title.add_theme_font_size_override("font_size", 24)
	_tip_title.add_theme_color_override("font_color", Color(0.45, 0.08, 0.03))
	col.add_child(_tip_title)
	_tip_value = Label.new()
	_tip_value.add_theme_font_override("font", HAND)
	_tip_value.add_theme_font_size_override("font_size", 30)
	_tip_value.add_theme_color_override("font_color", PEN)
	col.add_child(_tip_value)
	_tip_bar = HBoxContainer.new()
	_tip_bar.add_theme_constant_override("separation", 3)
	_tip_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tip_bar)
	for k: int in range(20):
		var n := ColorRect.new()
		n.custom_minimum_size = Vector2(9, 14 + k)
		n.size_flags_vertical = Control.SIZE_SHRINK_END
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip_bar.add_child(n)
		_vol_bar.append(n)
	_tip_how = Label.new()
	_tip_how.add_theme_font_override("font", TYPE)
	_tip_how.add_theme_font_size_override("font_size", 15)
	_tip_how.add_theme_color_override("font_color", Color(0.25, 0.17, 0.11))
	_tip_how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_how.custom_minimum_size = Vector2(240, 0)
	col.add_child(_tip_how)


## Opens beside what you point at (the phonograph, the card, a round), and says what it is
## and what it does.
func _update_tip(delta: float) -> void:
	if _tip == null:
		return
	var t: Dictionary = _targets[_hot] if _hot >= 0 else {}
	var show: bool = not t.is_empty() and t.has("tip") and _enabled(t)
	if _dragging_vol:
		show = true
		for i: int in range(_targets.size()):
			if _targets[i].has("static"):
				t = _targets[i]
	_tip.modulate.a = move_toward(_tip.modulate.a, 1.0 if show else 0.0, delta * 6.0)
	if not show:
		return
	var lines: Array = (t["tip"] as Callable).call()
	_tip_title.text = lines[0]
	_tip_value.text = lines[1]
	_tip_how.text = lines[2]
	_tip_bar.visible = t.has("static")
	for k: int in range(_vol_bar.size()):
		var on := (k + 0.5) / _vol_bar.size() <= _volume
		_vol_bar[k].color = Color(1.0, 0.5 + k * 0.012, 0.18, 1.0) if on else Color(0.3, 0.26, 0.22, 0.5)
	var r := _screen_rect(t)
	var at := Vector2(r.end.x + 24, r.position.y - 10)
	at.x = minf(at.x, size.x - _tip.size.x - 16)
	at.y = clampf(at.y, 16, size.y - _tip.size.y - 60)
	_tip.position = _tip.position.lerp(at, 1.0 - exp(-delta * 18.0)) if _tip.modulate.a > 0.05 else at


func _open_modal() -> void:
	pass


func _close_modal() -> void:
	pass


## Load Game: on the crate by his post, his revolver and a round for each slot, standing up:
## a live round is a saved run, an empty case lying on its side is an empty slot. Point at a
## round and it glows, and the note beside it says where that run is; click it to load.
func _build_rounds() -> void:
	# his revolver, lying on its side behind the rounds, the barrel to the left (the model: barrel
	# to its -Z, its top to +Y); a round goes into it when you load
	_gun = (load(UM + "um_revolver.glb") as PackedScene).instantiate() as Node3D
	_gun.transform = Transform3D(Basis(Vector3.UP, Vector3(0, 0, 1), Vector3(1, 0, 0)).scaled(Vector3.ONE * GUN_SCALE),
		CRATE_TOP + Vector3(0.12, 0.036 * GUN_SCALE, -0.26))
	_world.add_child(_gun)
	_gun_home = _gun.transform
	_drum = _gun.find_child("cylinder", true, false) as Node3D
	# its two parts are a cut of one model: seen from inside, the cut shows; both faces drawn
	for n: Node in _gun.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for k: int in range(mi.mesh.get_surface_count()):
			var m := mi.get_active_material(k)
			if m is BaseMaterial3D:
				var c := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				c.cull_mode = BaseMaterial3D.CULL_DISABLED
				mi.set_surface_override_material(k, c)
	var face := _shot("rounds")
	for i: int in range(SLOTS_SHOWN):
		var r := (load(UM + "um_cartridge.glb") as PackedScene).instantiate() as Node3D
		r.scale = Vector3.ONE * ROUND_SCALE
		var home := CRATE_TOP + Vector3(-0.16, 0.0, -0.12 + i * 0.12)     # a column, I at the back
		r.position = home
		r.set_meta("home", home)
		_world.add_child(r)
		_rounds.append(r)
		# the hit: a card standing at the round, turned to the camera
		var hit := Node3D.new()
		_world.add_child(hit)
		hit.global_position = home + Vector3(0.13, 0.03, 0)      # the round and its line
		var to_cam: Vector3 = (face[0] as Vector3) - hit.global_position
		hit.rotation.y = atan2(to_cam.x, to_cam.z)
		_add_target("rounds", hit, Vector2(0.17, 0.045), _take_round.bind(i),
			func() -> bool: return _overwrite or not _slot(i).is_empty())
		var t: Dictionary = _targets[_targets.size() - 1]
		t["glow"] = _hover_mats(r)
		t["tip"] = _round_tip.bind(i)
		# its line, chalked on the crate beside it: the slot and where that run is
		# chalked on the lid, by hand (a blackletter read as a printed label)
		var mark := _text("", HAND, 40, 0.00105, Color(0.88, 0.84, 0.76, 0.92), home + Vector3(0.06, 0.002, 0.0))
		mark.rotation.x = -PI * 0.5
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		mark.outline_size = 0
		mark.visible = false          # (the page over the scene says it now)
		_round_marks.append(mark)
	_fill_rounds()


## A chamber's turn of the cylinder (or any angle), quick, as when the hammer is drawn back.
func _turn_cylinder(by: float, sec: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "_cyl_angle", _cyl_angle + by, sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _slot(i: int) -> Dictionary:
	return _saves[i] if i < _saves.size() else {}


## A live round for a saved run; an empty case on its side for an empty slot.
func _fill_rounds() -> void:
	for i: int in range(_rounds.size()):
		var r := _rounds[i]
		var empty := _slot(i).is_empty()
		var bullet := r.find_child("bullet", true, false) as Node3D
		if bullet != null:
			bullet.visible = not empty
		var home: Vector3 = r.get_meta("home")
		r.position = home + (Vector3(0, 0.0056 * ROUND_SCALE, 0) if empty else Vector3.ZERO)
		r.rotation = Vector3(0, 0.4 * i, PI * 0.5) if empty else Vector3.ZERO
		var info := _slot(i)
		var step := int(info.get("step", -1))
		_round_marks[i].text = "%s   vacía" % ROMAN[i] if empty else "%s   %s%s" % [ROMAN[i],
			str(info.get("circle_short", "El camino")).capitalize(), ", paso %d" % (step + 1) if step >= 0 else ""]
		_round_marks[i].modulate.a = 0.4 if empty else 1.0


## What the note beside a round says: [title, value, how].
func _round_tip(i: int) -> Array:
	var info := _slot(i)
	if info.is_empty():
		return ["PARTIDA %s" % ROMAN[i], "Vacía", "Nada en esta recámara todavía. Haz clic para empezar aquí la partida nueva."]
	var step := int(info.get("step", -1))
	var when := Time.get_datetime_dict_from_unix_time(int(info.get("saved_at", 0)) + _utc_offset())
	var deck: Array = info.get("deck", [])
	var upgraded := 0
	for c: Variant in deck:
		if bool((c as Dictionary).get("upgraded", false)):
			upgraded += 1
	var where := str(info.get("circle_short", "El camino")).capitalize()
	var lines := "Vida %d/%d, %d monedas
%d cartas (%d mejoradas), %d lugares
Guardada %02d/%02d %02d:%02d" % [
		int(info.get("current_health", 0)), int(info.get("max_health", 0)), int(info.get("gold", 0)),
		deck.size(), upgraded, (info.get("completed_node_ids", []) as Array).size(),
		int(when["day"]), int(when["month"]), int(when["hour"]), int(when["minute"])]
	var act := "Haz clic para botarla y hacer sitio a la nueva." if _overwrite else "Haz clic para cargarla."
	return ["PARTIDA %s" % ROMAN[i], "%s, paso %d" % [where, step + 1] if step >= 0 else where, lines + "

" + act]


func _build_signpost() -> void:
	var sign := (load(UM + "um_signpost.glb") as PackedScene).instantiate() as Node3D
	sign.position = SIGN_AT
	sign.scale = Vector3.ONE * SIGN_SCALE
	# turned to face the porch camera (low, at his boots), so the planks read straight on
	var to_cam: Vector3 = VIEWS["porch"][0] - SIGN_AT
	sign.rotation.y = atan2(to_cam.x, to_cam.z)
	_world.add_child(sign)
	# the three top planks of the model (measured in Blender): where their words go
	# the middle of each plank and its tilt (raycast on the model), so each word lies on its board
	# (the second word a little lower, smaller and turned down: it stood off the top of its board)
	var planks := [Vector3(0.02, 1.698, 0.06), Vector3(-0.04, 1.40, 0.06), Vector3(0.01, 1.123, 0.06)]
	var tilts := [3.4, -3.4, -4.9]
	var words := [["Nueva partida", _new_game], ["Cargar partida", func() -> void: _go_rounds(false)],
		["Ajustes", _go_phono]]
	for i: int in range(words.size()):
		var nail := Node3D.new()
		nail.position = planks[i]
		sign.add_child(nail)
		var l := _text(words[i][0], RYE, 64, 0.0019, CREAM, Vector3(0, 0, 0.035), nail)
		l.outline_size = 8
		l.outline_modulate = Color(0.08, 0.04, 0.02, 0.85)
		_crisp(l, tilts[i])
		if i == 1:
			l.pixel_size *= 0.9
		_planks.append(nail)
		_plank_actions.append(words[i][1])
		_add_target("porch", nail, Vector2(0.6, 0.09), words[i][1], has_saves if i == 1 else Callable())
		_targets[_targets.size() - 1]["label"] = l
	# Quit: the last plank, like the others (the skull hanging over it glows when you point at it)
	_skull_light = OmniLight3D.new()
	_skull_light.light_color = Color(1.0, 0.35, 0.1)
	_skull_light.omni_range = 0.7
	_skull_light.light_energy = 0.0
	_skull_light.position = SKULL_AT + Vector3(0, 0.03, 0.12)
	sign.add_child(_skull_light)
	var nail4 := Node3D.new()
	nail4.position = QUIT_WORD_AT
	sign.add_child(nail4)
	var q := _text("Salir", RYE, 64, 0.0019, CREAM, Vector3(0, 0, 0.0), nail4)
	q.outline_size = 8
	q.outline_modulate = Color(0.08, 0.04, 0.02, 0.85)
	_crisp(q, -2.4)
	_planks.append(nail4)
	_plank_actions.append(_quit)
	_add_target("porch", nail4, Vector2(0.3, 0.09), _quit)
	_targets[_targets.size() - 1]["label"] = q
	_targets[_targets.size() - 1]["quit"] = true


## The signpost's words, sharp: they stay 3D words on the planks (in perspective, each tilted like
## its board), but on a render layer of their own that the pixelated 3D view leaves out; a second
## camera, a copy of the menu's, draws only them at full resolution over it (the pixel dither made
## them hard to read; flat 2D words over the sign spilled off its slanted boards).
const TEXT_LAYER := 1 << 15
var _crisp_words: Array = []   # [Label3D]
var _sign_shade: TextureRect     # a soft dark pool behind the signpost's words (the sky behind is busy)
var _text_vp: SubViewport
var _text_cam: Camera3D
var _text_rect: TextureRect
var _sign_font: FontVariation


func _crisp(l: Label3D, tilt_deg: float) -> void:
	if _text_vp == null:
		_build_text_pass()
	l.layers = TEXT_LAYER
	if _sign_font == null:
		_sign_font = FontVariation.new()
		_sign_font.base_font = RYE
		_sign_font.spacing_glyph = 5           # letters set apart, like painted on a board
	l.font = _sign_font
	l.rotation.z = deg_to_rad(tilt_deg)
	# sharper glyphs for the full-resolution pass (same size on the plank)
	l.pixel_size = l.pixel_size * float(l.font_size) / 96.0
	l.font_size = 96
	l.outline_size = 14
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_crisp_words.append(l)


func _build_text_pass() -> void:
	_camera.cull_mask &= ~TEXT_LAYER
	_text_vp = SubViewport.new()
	_text_vp.transparent_bg = true
	_text_vp.msaa_3d = Viewport.MSAA_4X
	_text_vp.world_3d = _viewport.find_world_3d()
	_text_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_text_vp)
	_text_cam = Camera3D.new()
	_text_cam.cull_mask = TEXT_LAYER
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	_text_cam.environment = env
	_text_vp.add_child(_text_cam)
	_text_rect = TextureRect.new()
	_text_rect.texture = _text_vp.get_texture()
	_text_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grit := ShaderMaterial.new()
	grit.shader = preload("res://resources/shaders/sign_text_grit.gdshader")
	var gn := NoiseTexture2D.new()
	var gfn := FastNoiseLite.new()
	gfn.frequency = 0.05
	gn.noise = gfn
	gn.seamless = true
	grit.set_shader_parameter("noise", gn)
	_text_rect.material = grit
	_text_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text_rect)
	move_child(_text_rect, view.get_index() + 1)      # right over the 3D: under the fade, the title, the dialogs
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.012, 0.01, 0.62))
	g.set_color(1, Color(0.02, 0.012, 0.01, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	_sign_shade = TextureRect.new()
	_sign_shade.texture = tex
	_sign_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sign_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_sign_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign_shade.visible = false
	add_child(_sign_shade)
	move_child(_sign_shade, view.get_index() + 1)


func _update_crisp() -> void:
	if _text_vp == null:
		return
	_text_vp.size = Vector2i(maxi(int(size.x), 8), maxi(int(size.y), 8))
	_text_cam.global_transform = _camera.global_transform
	_text_cam.fov = _camera.fov
	_text_cam.near = _camera.near
	_text_cam.far = _camera.far
	# only where the camera looks at the sign from outside (inside the Cantina its walls would
	# hide it, and this pass draws over everything)
	var shown := _station in ["porch", "quit", "phono", "rounds"]
	_text_rect.visible = shown
	# the dark pool behind the words, in the porch view
	var box := Rect2()
	var any := false
	if shown and _station == "porch" and _place == "porch":
		for l: Label3D in _crisp_words:
			if not l.is_visible_in_tree() or _camera.is_position_behind(l.global_position):
				continue
			var a := _camera.unproject_position(l.global_position) * PIXEL_SHRINK
			var r := Rect2(a - Vector2(90, 22), Vector2(180, 44))
			box = r if not any else box.merge(r)
			any = true
	_sign_shade.visible = any
	if any:
		var grown := box.grow_individual(box.size.x * 0.3, box.size.y * 0.3, box.size.x * 0.3, box.size.y * 0.3)
		_sign_shade.position = grown.position
		_sign_shade.size = grown.size


# ------------------------------------------------------------------ the Cantina, inside
func _build_interior() -> void:
	var L := INTERIOR
	var dark := _mat(PLANKS, Color(0.4, 0.29, 0.22), 0.6)     # (the 1k planks: the old 512 px wall read blurry)
	var floor_m := _mat(PLANKS_TEX, Color(0.55, 0.45, 0.38), 0.5)
	var x0 := -3.4
	var x1 := 0.6
	var z1 := -9.0
	_box(Vector3(x1 - x0, 0.04, -z1), Vector3((x0 + x1) * 0.5, PORCH_Y + 0.0, z1 * 0.5), floor_m, null, L)
	for x: float in [x0, x1]:
		_box(Vector3(0.1, 3.3, -z1), Vector3(x, PORCH_Y + 1.65, z1 * 0.5), dark, null, L)
	_box(Vector3(x1 - x0, 3.3, 0.1), Vector3((x0 + x1) * 0.5, PORCH_Y + 1.65, z1), dark, null, L)
	_box(Vector3(x1 - x0, 0.1, -z1), Vector3((x0 + x1) * 0.5, PORCH_Y + 3.3, z1 * 0.5), dark, null, L)
	# the back bar along the right wall: shelves of bottles
	for row: int in range(2):
		var y := PORCH_Y + 1.25 + row * 0.5
		_box(Vector3(0.28, 0.04, 3.2), Vector3(x1 - 0.2, y, -6.6), _mat(WOOD_TEX, Color(0.26, 0.17, 0.12), 0.8), null, L)
		for k: int in range(6):
			var b := _cyl(0.035, 0.04, 0.26, Vector3(x1 - 0.2, y + 0.15, -5.3 - k * 0.5 - row * 0.2),
				_flat(Color(0.12, 0.2, 0.12) if k % 2 else Color(0.25, 0.14, 0.07)), null, L)
			b.scale.y = 1.0 + 0.2 * sin(k * 2.3 + row)
	_box(Vector3(0.6, 0.85, 0.05), Vector3(DOOR_X, PORCH_Y + 1.9, z1 + 0.06), _flat(Color(0.08, 0.05, 0.04)), null, L)
	# the round table; the empty chair for you, and his: high-backed, too big for a man
	var wood := _mat(WOOD_TEX, Color(0.42, 0.27, 0.16), 1.0)
	_cyl(0.78, 0.78, 0.06, TABLE_AT + Vector3(0, TABLE_H, 0), wood, null, L)
	_cyl(0.08, 0.12, TABLE_H, TABLE_AT + Vector3(0, TABLE_H * 0.5, 0), wood, null, L)
	_cyl(0.35, 0.4, 0.04, TABLE_AT + Vector3(0, 0.02, 0), wood, null, L)
	for z: float in [-DEVIL_BACK, 0.98]:
		var his := z < 0.0
		var c := TABLE_AT + Vector3(0, 0, z)
		var seat := DEVIL_SEAT if his else 0.5
		var w := 0.7 if his else 0.46
		_box(Vector3(w, 0.06, 0.5), c + Vector3(0, seat, 0), wood, null, L)
		for lx: float in [-w * 0.45, w * 0.45]:
			for lz: float in [-0.21, 0.21]:
				_box(Vector3(0.05, seat, 0.05), c + Vector3(lx, seat * 0.5, lz), wood, null, L)
		var back := -1.0 if his else 1.0
		var bh := 1.5 if his else 0.55
		_box(Vector3(w, bh, 0.05), c + Vector3(0, seat + bh * 0.5, back * 0.24), wood, null, L)
		if his:
			for sx: float in [-1.0, 1.0]:      # the posts of his chair, ending in points
				_cyl(0.0, 0.04, 0.3, c + Vector3(sx * w * 0.46, seat + bh + 0.15, back * 0.24), wood, null, L)
	# cards and the deck, waiting
	_box(Vector3(0.09, 0.03, 0.13), TABLE_AT + Vector3(0.25, TABLE_H + 0.07, 0.25), _flat(Color(0.8, 0.75, 0.66)), null, L)
	# the Devil (Tripo, rigged in Mixamo; Mixamo's "Seated hands on table"): bigger than a man,
	# leaning over the table at you
	_devil = (load(UM + "um_devil.glb") as PackedScene).instantiate() as Node3D
	_devil.scale = Vector3.ONE * DEVIL_SCALE
	_devil.position = TABLE_AT + Vector3(0, 0, -DEVIL_BACK + 0.12)
	_world.add_child(_devil)
	_build_devil_eyes()
	_set_layer(_devil, L)
	var players := _devil.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_devil_anim = players[0]
		for clip: String in ["sit_idle", "sit_lean"]:
			if _devil_anim.has_animation(clip):
				_devil_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	# the one lamp, straight over the table
	_lamp = Node3D.new()
	_lamp.position = TABLE_AT + Vector3(0, 3.25, 0)
	_world.add_child(_lamp)
	_cyl(0.006, 0.006, 0.9, Vector3(0, -0.45, 0), _flat(Color(0.06, 0.05, 0.04)), _lamp, L)
	_cyl(0.06, 0.28, 0.2, Vector3(0, -0.98, 0), _flat(Color(0.2, 0.16, 0.1)), _lamp, L)
	_cyl(0.05, 0.05, 0.05, Vector3(0, -1.08, 0), _flat(Color(1.0, 0.8, 0.5), 5.0), _lamp, L)
	_lamp_spot = SpotLight3D.new()
	_lamp_spot.light_color = Color(1.0, 0.75, 0.45)
	_lamp_spot.light_energy = 7.5
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.9, 0.55, 0.3)
	fill.light_energy = 1.1
	fill.omni_range = 6.0
	fill.light_cull_mask = L
	fill.position = Vector3(DOOR_X, PORCH_Y + 2.2, -1.2)
	_world.add_child(fill)
	# a cold light behind him at the table, so his white stands out of the dark
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.75, 0.8, 1.0)
	rim.light_energy = 3.0
	rim.omni_range = 2.8
	rim.light_cull_mask = L
	rim.position = TABLE_AT + Vector3(0.35, 2.5, -DEVIL_BACK - 0.7)
	# a candle in front of him: it lights his hands and, from below, under the hat brim
	_cyl(0.025, 0.028, 0.16, TABLE_AT + Vector3(-0.18, TABLE_H + 0.11, -0.3), _flat(Color(0.75, 0.68, 0.55)), null, L)
	_cyl(0.008, 0.012, 0.03, TABLE_AT + Vector3(-0.18, TABLE_H + 0.21, -0.3), _flat(Color(1.0, 0.55, 0.2), 6.0), null, L)
	var candle := OmniLight3D.new()
	candle.light_color = Color(1.0, 0.38, 0.12)
	candle.light_energy = 2.6
	candle.omni_range = 2.2
	candle.light_cull_mask = L
	candle.position = TABLE_AT + Vector3(-0.18, TABLE_H + 0.3, -0.2)
	_world.add_child(candle)
	_world.add_child(rim)
	_lamp_spot.spot_range = 5.0
	_lamp_spot.spot_angle = 42.0
	_lamp_spot.shadow_enabled = true
	_lamp_spot.light_cull_mask = L
	_lamp_spot.position = Vector3(0, -1.08, 0)
	_lamp_spot.rotation.x = -PI * 0.5
	_lamp.add_child(_lamp_spot)
	_lamp_glow = OmniLight3D.new()
	_lamp_glow.light_color = Color(1.0, 0.6, 0.3)
	_lamp_glow.light_energy = 0.5
	_lamp_glow.omni_range = 5.5
	_lamp_glow.light_cull_mask = L
	_lamp_glow.position = Vector3(0, -1.2, 0)
	_lamp.add_child(_lamp_glow)


## His eyes: two coals under the hat brim, dark until you come in. And his head turns to follow
## the one who comes in (a look-at on his head bone).
func _build_devil_eyes() -> void:
	var skel := _devil.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head := -1
	for b: int in range(skel.get_bone_count()):
		if skel.get_bone_name(b).ends_with("Head"):
			head = b
	if head < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_idx = head
	skel.add_child(att)
	var rest := skel.get_bone_global_rest(head)
	# no face: a white glare where it should be, too bright to look into
	var glare := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(0.09, 0.11)
	glare.mesh = gq
	var gm := ShaderMaterial.new()
	gm.shader = GLARE_SHADER
	glare.material_override = gm
	glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var to_skel := Forastero.rig_to_skel(skel)
	var face := rest.origin + to_skel.basis * DEVIL_FACE
	glare.transform = rest.affine_inverse() * Transform3D(Basis(), face)
	glare.visible = false                   # v2: his face is a grin in the dark, the glare would hide it
	att.add_child(glare)
	_devil_eyes.append(glare)
	_devil_eye_light = OmniLight3D.new()
	_devil_eye_light.light_color = Color(0.95, 0.95, 1.0)
	_devil_eye_light.omni_range = 1.6
	_devil_eye_light.light_energy = 0.0
	_devil_eye_light.position = rest.affine_inverse() * (face + to_skel.basis * Vector3(0, 0, 0.06))
	att.add_child(_devil_eye_light)
	_devil_look = LookAtModifier3D.new()
	_devil_look.bone = head
	_devil_look.forward_axis = SkeletonModifier3D.BONE_AXIS_PLUS_Z
	_devil_look.duration = 0.6
	_devil_look.transition_type = Tween.TRANS_SINE
	_devil_look.influence = 0.0
	skel.add_child(_devil_look)
	_devil_live = DevilLive.new()           # drums the table, tips his head; laughs when you come in
	skel.add_child(_devil_live)
	_devil_look.target_node = _devil_look.get_path_to(man_head())


## Where the Devil looks: the Forastero's face (or, before he is built, the door).
var _man_head: Node3D
func man_head() -> Node3D:
	if _man_head == null:
		_man_head = Node3D.new()
		_world.add_child(_man_head)
		_man_head.global_position = Vector3(DOOR_X, PORCH_Y + 1.7, 0.0)
	return _man_head


func _play_devil(clip: String, _again := false) -> void:
	if _devil_anim == null or not _devil_anim.has_animation(clip):
		return
	_devil_clip = clip
	_devil_anim.play(clip, 1.2)              # slow: one seated pose into the other


func _build_weather() -> void:
	# ash coming down slow, like snow
	var ash := CPUParticles3D.new()
	ash.amount = 120
	ash.lifetime = 14.0
	ash.preprocess = 14.0
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(18, 1, 16)
	ash.position = Vector3(1, 9, 4)
	ash.direction = Vector3(0.3, -1, 0)
	ash.spread = 25.0
	ash.gravity = Vector3(0.05, -0.12, 0)
	ash.initial_velocity_min = 0.2
	ash.initial_velocity_max = 0.5
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.42, 0.39, 0.37)
	q.material = m
	ash.mesh = q
	_world.add_child(ash)
	# moths round the lantern
	var moths := CPUParticles3D.new()
	moths.amount = 6
	moths.lifetime = 5.0
	moths.preprocess = 5.0
	moths.position = Vector3(-0.35, PORCH_Y + 2.05, 1.85)
	moths.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	moths.emission_sphere_radius = 0.25
	moths.gravity = Vector3.ZERO
	moths.radial_accel_min = -0.7
	moths.radial_accel_max = -0.4
	moths.tangential_accel_min = 0.5
	moths.tangential_accel_max = 0.9
	moths.initial_velocity_min = 0.0
	moths.initial_velocity_max = 0.05
	moths.local_coords = true
	var mq := QuadMesh.new()
	mq.size = Vector2(0.03, 0.02)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.albedo_color = Color(0.95, 0.88, 0.75)
	mq.material = mm
	moths.mesh = mq
	_world.add_child(moths)


## A drawn outline round the porch, the props, the inside (the outline shader as a second
## pass); the land, the painted layers and the lights are left alone.
func _ink_outline() -> void:
	var ink := ShaderMaterial.new()
	ink.shader = OUTLINE
	ink.set_shader_parameter("grow", 0.012)
	_ink_mat = ink
	_hover_ink = ShaderMaterial.new()
	_hover_ink.shader = OUTLINE
	_hover_ink.set_shader_parameter("grow", 0.014)
	_hover_ink.set_shader_parameter("color", Color(1.0, 0.5, 0.16, 1.0))
	var done := {}
	for n: Node in _world.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if _rim.is_ancestor_of(mi) or _layers.is_ancestor_of(mi) or man.is_ancestor_of(mi):
			continue
		if _rounds.any(func(r: Node3D) -> bool: return r.is_ancestor_of(mi)) or _gun.is_ancestor_of(mi):
			continue
		if mi.material_override is StandardMaterial3D:
			var m := mi.material_override as StandardMaterial3D
			if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or m.emission_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			if not done.has(m):
				m.next_pass = ink
				done[m] = true
		elif mi.material_override == null and mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var cur := mi.get_surface_override_material(s)
				if cur != null:
					cur.next_pass = ink     # already its own copy (the hover outline swaps it)
					continue
				var src := mi.get_active_material(s) as BaseMaterial3D
				if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					continue
				var c := src.duplicate() as BaseMaterial3D
				c.next_pass = ink
				mi.set_surface_override_material(s, c)
	# the Forastero: a thick ink line of his own, so he reads as a drawing in 3D (measured on
	# screen: his rig is in centimetres, a line grown in its own units came out invisible).
	# Only his body (the Tripo mesh): the cigar and its coal stay without ink
	var man_ink := ShaderMaterial.new()
	man_ink.shader = OUTLINE_PX
	man_ink.set_shader_parameter("width", MAN_INK_PX)
	for n: Node in man.find_children("tripo*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count()):
			var src := mi.get_active_material(s) as BaseMaterial3D
			if src == null:
				continue
			var c := src.duplicate() as BaseMaterial3D
			c.next_pass = man_ink
			mi.set_surface_override_material(s, c)


func _build_audio() -> void:
	SettingsScript.ensure_buses()
	_pit = AudioStreamPlayer.new()
	var ps := PIT_SOUND.duplicate() as AudioStreamWAV
	ps.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ps.loop_begin = 0
	ps.loop_end = int(ps.get_length() * ps.mix_rate)
	_pit.stream = ps
	_pit.volume_db = -5.0
	add_child(_pit)
	_static = AudioStreamPlayer.new()
	var st := (load("res://assets/audio/menu/menu_static.wav") as AudioStreamWAV).duplicate() as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = int(st.get_length() * st.mix_rate)
	_static.stream = st
	add_child(_static)
	_music = AudioStreamPlayer.new()
	var ms := MUSIC.duplicate() as AudioStreamWAV
	ms.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ms.loop_begin = 0
	ms.loop_end = int(ms.get_length() * ms.mix_rate)
	_music.stream = ms
	_music.bus = SettingsScript.MUSIC_BUS
	add_child(_music)
	_drone = AudioStreamPlayer.new()
	var ds := DRONE.duplicate() as AudioStreamWAV
	ds.loop_mode = AudioStreamWAV.LOOP_FORWARD
	ds.loop_begin = 0
	ds.loop_end = int(ds.get_length() * ds.mix_rate)
	_drone.stream = ds
	_drone.bus = SettingsScript.MUSIC_BUS
	add_child(_drone)


func _sfx(key: String, db := 0.0, pitch := 1.0) -> void:
	if not SFX_ON:
		return
	var p := AudioStreamPlayer.new()
	p.stream = SFX[key]
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _build_overlay() -> void:
	_hits = Control.new()
	_hits.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hits)
	_sub = Label.new()
	_sub.add_theme_font_override("font", TYPE)
	_sub.add_theme_font_size_override("font_size", 30)
	_sub.add_theme_color_override("font_color", Color(0.9, 0.86, 0.78))
	_sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.offset_top = -120
	_sub.offset_bottom = -70
	_sub.offset_left = -500
	_sub.offset_right = 500
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sub)
	# the hint: a small tag of paper at the bottom (shown while it has something to say)
	_hint_tag = PanelContainer.new()
	var ts := StyleBoxFlat.new()
	ts.bg_color = PAPER
	ts.border_color = PEN
	ts.set_border_width_all(2)
	ts.content_margin_left = 16
	ts.content_margin_right = 16
	ts.content_margin_top = 5
	ts.content_margin_bottom = 6
	ts.shadow_color = Color(0, 0, 0, 0.5)
	ts.shadow_size = 4
	ts.shadow_offset = Vector2(3, 4)
	_hint_tag.add_theme_stylebox_override("panel", ts)
	_hint_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_tag.visible = false
	add_child(_hint_tag)
	_hint = Label.new()
	_hint.add_theme_font_override("font", TYPE)
	_hint.add_theme_font_size_override("font_size", 17)
	_hint.add_theme_color_override("font_color", PEN)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_tag.add_child(_hint)
	_build_title()
	_build_dialogs()
	# the last frame of the shot we leave, laid over the view and dissolved away
	_still = TextureRect.new()
	_still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_still.stretch_mode = TextureRect.STRETCH_SCALE
	_still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_still.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_still.visible = false
	add_child(_still)
	move_child(_still, view.get_index() + 1)
	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	var debug := Button.new()
	debug.text = "debug"
	debug.flat = true
	debug.focus_mode = Control.FOCUS_NONE
	debug.add_theme_font_size_override("font_size", 14)
	debug.add_theme_color_override("font_color", Color(0.42, 0.38, 0.33))
	debug.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	debug.offset_left = -110
	debug.offset_top = -46
	debug.offset_right = -20
	debug.offset_bottom = -14
	debug.pressed.connect(func() -> void: debug_requested.emit())
	add_child(debug)


func _utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## The saved runs, from SaveGame.peek() of each slot: the posters are rewritten, and "Load
## Game" is greyed out when there is none.
func set_saves(saves: Array) -> void:
	_saves = saves
	if not _rounds.is_empty():
		_fill_rounds()


func has_saves() -> bool:
	for s: Dictionary in _saves:
		if not s.is_empty():
			return true
	return false


## The name of the game, over the pit on the porch shot: bone letters that burn at the foot,
## bitten by the heat (menu_title.gdshader), with a line of Dante under it.
func _build_title() -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left = -900
	box.offset_right = -70
	box.offset_top = 40
	box.add_theme_constant_override("separation", -8)
	add_child(box)
	_title = Label.new()
	_title.text = TITLE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ls := LabelSettings.new()
	var wide := FontVariation.new()
	wide.base_font = RYE
	wide.spacing_glyph = 12      # (Pirata One, set wide: it reads as lettering on a sign)
	ls.font = wide
	ls.font_size = 96
	ls.font_color = Color(1, 1, 1)
	ls.outline_size = 14
	ls.outline_color = Color(0.05, 0.015, 0.01)
	ls.shadow_size = 0
	ls.shadow_color = Color(0, 0, 0, 0.75)
	ls.shadow_offset = Vector2(6, 8)
	_title.label_settings = ls
	var tm := ShaderMaterial.new()
	tm.shader = preload("res://resources/shaders/menu_title.gdshader")
	tm.set_shader_parameter("height", 150.0)
	_title.material = tm
	box.add_child(_title)
	_title_sub = Label.new()
	_title_sub.text = "lasciate ogne speranza"
	_title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_title_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ss := LabelSettings.new()
	var airy := FontVariation.new()
	airy.base_font = FELL
	airy.spacing_glyph = 3
	ss.font = airy
	ss.font_size = 30
	ss.font_color = Color(0.82, 0.62, 0.45, 0.85)
	ss.outline_size = 6
	ss.outline_color = Color(0.04, 0.02, 0.02, 0.8)
	_title_sub.label_settings = ss
	box.add_child(_title_sub)


# ------------------------------------------------------------------ settings
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	_volume = float(cfg.get_value("audio", "volume", 0.8))
	_music_vol = float(cfg.get_value("audio", "music", 0.8))
	_fullscreen = bool(cfg.get_value("video", "fullscreen", false))


func _save_settings() -> void:
	SettingsScript._apply(_volume, _fullscreen, _music_vol)
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", _volume)
	cfg.set_value("audio", "music", _music_vol)
	cfg.set_value("video", "fullscreen", _fullscreen)
	cfg.save(SETTINGS_PATH)
	_refresh_plate()


func _step_setting(key: String, by: float) -> void:
	if key == "volume":
		_volume = clampf(snappedf(_volume + by, 0.1), 0.0, 1.0)
	else:
		_music_vol = clampf(snappedf(_music_vol + by, 0.1), 0.0, 1.0)
	_sfx("crank", -12.0, 1.6)
	_save_settings()


func _refresh_plate() -> void:
	if _vol_slider != null:
		_vol_slider.set_value_no_signal(_volume)
		_music_slider.set_value_no_signal(_music_vol)
	if _card_label != null:
		_card_label.text = "Pantalla completa" if _fullscreen else "Ventana"


# ------------------------------------------------------------------ picking
## Something on screen you can point at and click. `half`: half its size on its own plane.
func _add_target(place: String, node: Node3D, half: Vector2, action: Callable, when := Callable()) -> void:
	var hit := Control.new()
	hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hits.add_child(hit)
	_targets.append({"place": place, "node": node, "half": half, "action": action, "when": when,
		"label": null, "plank": null, "edge": null, "heat": 0.0, "hit": hit})


func _enabled(t: Dictionary) -> bool:
	var when: Callable = t["when"]
	return when.is_null() or bool(when.call())


func _screen_rect(t: Dictionary) -> Rect2:
	var n: Node3D = t["node"]
	var h: Vector2 = t["half"]
	var r := Rect2()
	var first := true
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var w := n.global_transform * Vector3(c.x * h.x, c.y * h.y, 0)
		if _camera.is_position_behind(w):
			return Rect2()
		var s := _camera.unproject_position(w) * PIXEL_SHRINK
		if first:
			r = Rect2(s, Vector2.ZERO)
			first = false
		else:
			r = r.expand(s)
	return r.grow(4.0)


## For screenshots and tests: point at this target as if the mouse were on it (-1: the mouse).
var force_hot := -1


func _pick() -> void:
	_hot = -1
	if force_hot >= 0:
		_hot = force_hot
		return
	if _busy or not is_visible_in_tree():
		return
	var m := get_local_mouse_position()
	for i: int in range(_targets.size()):
		var t: Dictionary = _targets[i]
		if t["place"] != _place or not _enabled(t):
			continue
		var n: Node3D = t["node"]
		if not n.is_visible_in_tree():
			continue
		if _screen_rect(t).has_point(m):
			_hot = i


func _gui_input(event: InputEvent) -> void:
	# the phonograph: drag up or down on it, or turn the wheel over it, for the volume
	var over_phono: bool = _hot >= 0 and (_targets[_hot] as Dictionary).has("static")
	if event is InputEventMouseButton and event.pressed and over_phono and \
			event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_set_volume(_volume + (0.05 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.05))
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_dragging_vol = false
			return
		_pick()
		if _hot >= 0 and _targets[_hot].has("static"):
			_dragging_vol = true
			accept_event()
			return
		if _hot >= 0:
			(_targets[_hot]["action"] as Callable).call()
			accept_event()
		return
	if event is InputEventMouseMotion and _dragging_vol:
		_set_volume(_volume - event.relative.y * 0.004)
		accept_event()


## The volume, from the phonograph: each notch of 5 % clicks, and the phonograph jumps.
func _set_volume(v: float) -> void:
	_volume = clampf(v, 0.0, 1.0)
	var notch := roundi(_volume * 20.0)
	if notch != _vol_step:
		_vol_step = notch
		_phono_kick = 1.0
		_sfx("crank", -14.0 + _volume * 6.0, 0.8 + _volume * 0.8)
	_save_settings()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		camera_mode = "rail" if camera_mode == "orbit" else "orbit"
		_hint.text = "cámara: " + camera_mode
		get_viewport().set_input_as_handled()
		return
	var back: bool = (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if back and not _busy:
		if _place == "confirm":
			_keep_run()
		elif _place == "rounds":
			_overwrite = false
			_hide_dialogs()
			_back_to_post()
		elif _place == "phono":
			_back_to_post()
		elif _place == "ledger" and _ledger.confirming:
			_ledger.cancel_confirm()
		elif _place in ["ledger", "settings"]:
			_leave_ledger()
		else:
			return
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ what he does
func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _begin() -> int:
	_seq += 1
	_busy = true
	_hot = -1
	return _seq


func _set_view(key: String, snap := false) -> void:
	_station = key
	_cam_follow = Callable()
	if snap:
		var g := _shot(key)
		_cam_pos = g[0]
		_cam_look = g[1]
		_cam_fov = g[2]
		_cam_vel = Vector3.ZERO
		_look_vel = Vector3.ZERO
		var o := _orbit(key)
		_oyaw = o[0]
		_odist = o[1]
		_oh = o[2]


## What each place is about, for the orbit: the point the shot is on.
func _station_target(key: String) -> Vector3:
	match key:
		"phono":
			return Vector3(PHONO_AT.x - 0.05, PORCH_Y + 1.62, 0.02)
		"rounds":
			return CRATE_TOP
		"door":
			return Vector3(DOOR_X, PORCH_Y + 1.3, 0.0)
		"quit":
			return man.global_position + Vector3(sin(POST_YAW), 1.5, cos(POST_YAW)) * 3.0
	return Vector3(InfernoRim.CENTER.x, -20.0, InfernoRim.CENTER.y)


func _pivot() -> Vector3:
	return POST_SPOT + Vector3(0, 1.4, 0)


## The orbit round him for a place: [yaw of the camera round him, distance, height, fov].
func _orbit(key: String) -> Array:
	var pv := _pivot()
	if key == "porch":
		var c: Vector3 = VIEWS["porch"][0]
		var d := c - pv
		return [atan2(d.x, d.z), Vector2(d.x, d.z).length(), d.y, 52.0]
	if key == "quit":
		return [POST_YAW + 0.15, 2.3, 0.25, 50.0]
	var t := _station_target(key)
	var d := pv - t
	var yaw := atan2(d.x, d.z)
	match key:
		"phono":
			return [yaw + 0.35, 2.6, 0.35, 44.0]
		"rounds":
			return [yaw + 0.12, 1.6, 0.2, 30.0]
		"door":
			return [yaw + 0.18, 1.7, 0.3, 46.0]
	return [yaw, 3.0, 0.4, 50.0]


## The rail: in front of the porch, always looking the same way (into the porch and past
## its end, to the pit); each place is a stop along it.
const PORCH_LOOK := Vector3(5.8, 2.3, 1.6)
const RAIL_DIR := Vector3(0.5, -0.32, -1.0)        # down and to the right: the pit is below the cliff
## porch: down at his boots, looking up past him and the signpost to the sky over the pit
## (the abyss's vortex fills the top of the screen, the glow of the pit on the horizon)
const RAIL := {"porch": [1.0, 4.6, 58.0, PORCH_LOOK, 0.22],
	"phono": [0.55, 2.35, 40.0, Vector3(-0.25, 1.45, 0.45), 1.95],
	"rounds": [1.98, 1.05, 30.0, CRATE_TOP + Vector3(-0.02, 0.0, 0.0), 1.72],
	"door": [-1.9, 3.6, 44.0, Vector3(-1.2, 1.3, 0.0), 2.25], "quit": [1.0, 4.9, 54.0, Vector3(4.6, 2.0, 1.8), 0.3]}   # quit: the porch view, a little wider (he stays smoking; the lights go out)


## [camera position, look-at point, fov] for a place, in the current mode.
func _shot(key: String) -> Array:
	if camera_mode == "rail":
		var r: Array = RAIL.get(key, RAIL["porch"])
		var pos := Vector3(float(r[0]), float(r[4]) if r.size() > 4 else 1.75, float(r[1]))
		var look: Vector3 = r[3] if r.size() > 3 else pos + RAIL_DIR.normalized() * 10.0
		return [pos, look, float(r[2])]
	var o := _orbit(key)
	var pv := _pivot()
	var pos := pv + Vector3(sin(o[0]) * o[1], o[2], cos(o[0]) * o[1])
	var look: Vector3 = VIEWS["porch"][1] if key == "porch" else pv.lerp(_station_target(key), 0.72)
	return [pos, look, float(o[3])]


func _new_game() -> void:
	_overwrite_slot = -1
	if _saves.size() >= SLOTS_SHOWN and _saves.all(func(s: Dictionary) -> bool: return not s.is_empty()):
		_go_rounds(true)        # no empty slot left: pick the run to write over
		return
	_go_inside()


## A hit: the view shakes a little.
func _impact(strength := 1.0) -> void:
	_shake = 0.025 * strength


## Turn to a place: the camera swings there on a stiff spring (quick, a hair past, back).
func _turn_to(key: String) -> void:
	_station = key
	_cam_follow = Callable()
	_sfx("whoosh", -16.0, randf_range(0.9, 1.1))


## Back to the porch: he is still at his post.
func _back_to_post() -> void:
	var s := _begin()
	_hint.text = ""
	man.look_target = null
	man.visible = true
	_turn_to("porch")       # (he stays as he is: no turning when you pick an option)
	await _wait(0.3)
	if s != _seq:
		return
	_place = "porch"
	_busy = false


func _go_phono() -> void:
	var s := _begin()
	_turn_to("phono")
	await _wait(0.35)
	if s != _seq:
		return
	_place = "settings"
	_hint.text = ""
	_ledger.show_settings(_volume, _music_vol, _fullscreen)
	_busy = false


func _go_rounds(overwrite: bool) -> void:
	_overwrite = overwrite
	var s := _begin()
	man.visible = false        # (from over the crate only his hat showed, cut off at the bottom)
	_turn_to("rounds")
	await _wait(0.35)
	if s != _seq:
		return
	_place = "ledger"
	_hint.text = ""
	_ledger.show_saves(_ledger_rows(), overwrite)
	_busy = false


# ------------------------------------------------------------------ all three slots taken
var _choices: Array[Label3D] = []      # chalked on the crate: "Throw it away", "Keep it"


## When all three slots hold a run, the new one needs a chamber: the warning is a typed line, and
## the confirmation is chalk on the crate (the round you picked held up over it).
func _build_dialogs() -> void:
	var words := [["Botarla", func() -> void: _take_round(_load_slot)], ["Guardarla", _keep_run]]
	for k: int in range(words.size()):
		var at := CRATE_TOP + Vector3(-0.08, 0.003, -0.02 + k * 0.11)
		var l := _text(words[k][0], RYE, 40, 0.0013, Color(0.85, 0.8, 0.7), at)
		l.rotation.x = -PI * 0.5
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.outline_size = 0
		l.visible = false
		_choices.append(l)
		var hit := Node3D.new()
		_world.add_child(hit)
		hit.global_position = at + Vector3(0.12, 0.02, 0)
		var to_cam: Vector3 = (_shot("rounds")[0] as Vector3) - hit.global_position
		hit.rotation.y = atan2(to_cam.x, to_cam.z)
		_add_target("confirm", hit, Vector2(0.15, 0.04), words[k][1])
		_targets[_targets.size() - 1]["label"] = l


## The pages: built once, over everything but the fade.
func _build_ledger() -> void:
	_ledger = MenuLedger.new()
	add_child(_ledger)
	move_child(_ledger, _fade.get_index())
	_ledger.back.connect(_leave_ledger)
	_ledger.ticked.connect(func() -> void: _sfx("knock", -22.0, 2.2))
	_ledger.load_chosen.connect(func(i: int) -> void:
		_ledger.close()
		if _overwrite:
			_place = "confirm"          # (asked on the page already)
		else:
			_place = "rounds"
		_take_round(i))
	_ledger.volume_changed.connect(_set_volume)
	_ledger.music_changed.connect(func(v: float) -> void:
		_music_vol = v
		_save_settings())
	_ledger.fullscreen_set.connect(func(on: bool) -> void:
		_fullscreen = on
		_sfx("knock", -6.0, 1.6)
		_save_settings())


func _leave_ledger() -> void:
	_ledger.close()
	_overwrite = false
	_hide_dialogs()
	_back_to_post()


## One line per slot for the Load Game page: the numeral, where the run is, and its state.
func _ledger_rows() -> Array:
	var rows := []
	for i: int in range(SLOTS_SHOWN):
		var info := _slot(i)
		if info.is_empty():
			rows.append({"num": ROMAN[i], "title": "Vacía", "detail": "Sin partida guardada", "when": "", "empty": true})
			continue
		var step := int(info.get("step", -1))
		var when := Time.get_datetime_dict_from_unix_time(int(info.get("saved_at", 0)) + _utc_offset())
		var where := str(info.get("circle_short", "El camino")).capitalize()
		rows.append({"num": ROMAN[i], "empty": false,
			"title": "%s, paso %d" % [where, step + 1] if step >= 0 else where,
			"detail": "%d/%d de vida, %d monedas, %d cartas" % [
				int(info.get("current_health", 0)), int(info.get("max_health", 0)), int(info.get("gold", 0)),
				(info.get("deck", []) as Array).size()],
			"when": "%02d/%02d  %02d:%02d" % [int(when["day"]), int(when["month"]), int(when["hour"]), int(when["minute"])]})
	return rows


func _show_notice(on: bool) -> void:
	if on:
		_type_sub("No hay espacio libre. Elige qué partida reemplazar.")


func _hide_dialogs() -> void:
	for c: Label3D in _choices:
		c.visible = false
	_round_lift = -1


## You picked the run to throw away: it comes up off the crate, and the crate asks.
func _ask_erase(i: int) -> void:
	_load_slot = i
	var info := _slot(i)
	var step := int(info.get("step", -1))
	_round_lift = i
	_type_sub("¿Borrar la partida %s (%s%s)?" % [ROMAN[i],
		str(info.get("circle_short", "El camino")).capitalize(), ", paso %d" % (step + 1) if step >= 0 else ""])
	for m: Label3D in _round_marks:
		m.visible = false
	for c: Label3D in _choices:
		c.visible = true
	_place = "confirm"
	_sfx("knock", -8.0, 0.8)


func _keep_run() -> void:
	_hide_dialogs()
	_place = "rounds"
	_type_sub("No hay espacio libre. Elige qué partida reemplazar.")


## Load: the round comes up off the crate and turns in the light, its name is written out,
## the hammer is cocked, the camera goes down to the pit, and down you go.
func _take_round(i: int) -> void:
	_load_slot = i
	if _overwrite and _place != "confirm":
		_ask_erase(i)
		return
	if _overwrite:
		_hide_dialogs()
		_sub.text = ""
		_overwrite_slot = i
		_overwrite = false
		_go_inside()
		return
	var s := _begin()
	_place = "gone"
	_hint.text = ""
	_round_lift = i
	var info := _slot(i)
	_type_sub("Partida %s: %s" % [ROMAN[i], str(info.get("circle_short", "El camino")).capitalize()])
	# the camera comes down over the revolver. Half-cock (the gate opens), a chamber clicks round
	# to it; the round comes up off the crate, turns, and is pushed in from behind; the cylinder
	# is spun (click-click-click... clack) and the hammer goes back.
	# only the gun and the round in the shot: the chalk on the crate goes
	for m: Label3D in _round_marks:
		create_tween().tween_property(m, "modulate:a", 0.0, 0.25)
	var axis := _drum.global_position
	# from behind the cylinder, close: you see the chambers and the round going in
	_cam_follow = func() -> Array: return [axis + Vector3(0.24, 0.2, 0.17), axis, 24.0]
	_sfx("cock", -9.0, 0.75)
	await _wait(0.3)
	if s != _seq:
		return
	_turn_cylinder(-TAU / 6.0, 0.18)
	_sfx("knock", -14.0, 2.6)
	await _wait(0.3)
	if s != _seq:
		return
	var r := _rounds[i]
	_round_lift = -2                         # (the tweens move it now)
	r.reparent(_drum)
	var size := Vector3.ONE * 1.36           # a round's true size in the gun's own units: it fits the chamber
	var point := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)).scaled(size)   # its tip down the chamber
	var mouth := CHAMBER.rotated(Vector3(0, 0, 1), -_cyl_angle) + Vector3(0, 0, 0.032)       # the back of the cylinder
	var tw := create_tween()
	tw.tween_property(r, "position", r.position + _drum.global_transform.basis.inverse() * Vector3(0, 0.1, 0), 0.22).set_trans(Tween.TRANS_SINE)
	tw.tween_property(r, "transform", Transform3D(point, mouth + Vector3(0, 0, 0.07)), 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_property(r, "transform", Transform3D(point, mouth), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _wait(0.68)
	if s != _seq:
		return
	_sfx("knock", -6.0, 2.0)                 # seated: it is in the chamber
	_impact(0.15)
	r.visible = false
	await _wait(0.35)
	if s != _seq:
		return
	_sfx("spin", -1.0)
	# spun with the palm: a ratchet, a chamber at each click of the sound (quick, then slower), and
	# the last one lands on a whole turn (the round back on top)
	var settle := ceilf(_cyl_angle / TAU) * TAU + TAU * 2.0
	var step := (settle - _cyl_angle) / SPIN_CLICKS.size()
	var sp := create_tween()
	var t0 := 0.0
	for k: int in range(SPIN_CLICKS.size()):
		var at: float = SPIN_CLICKS[k]
		sp.tween_interval(maxf(at - t0, 0.0))
		sp.tween_property(self, "_cyl_angle", _cyl_angle + step * (k + 1), 0.025)
		t0 = at + 0.025
	_gun_spin = 1.0
	await _wait(1.05)
	if s != _seq:
		return
	_sfx("cock", -2.0)
	_impact(0.35)
	await _wait(0.45)
	if s != _seq:
		return
	_cam_follow = func() -> Array: return [Vector3(5.5, 2.4, 3.0), Vector3(InfernoRim.CENTER.x, -25.0, InfernoRim.CENTER.y), 46.0]
	_sfx("whoosh", -12.0, 0.8)
	_music_to = 0.0
	_fade_rate = 1.6
	_fade_to = 1.0
	await _wait(0.8)
	if s != _seq:
		return
	continue_requested.emit(_load_slot)


## New Game: he walks to the door, the cigar in his hand; the camera comes in behind him,
## at his back, closer and closer. He shoves the batwings open and walks in, and the camera
## stops at the door: in there, at the table, the Devil lifts his head to him and his eyes
## light. Then the doors slam shut in your face.
## New Game: no long walk any more (it made the start slow): every eye in the dark opens on
## him, the porch light gutters, and the page turns to the comic (prototype_ui plays it).
func _go_inside() -> void:
	var s := _begin()
	_place = "gone"
	_hint.text = ""
	_music_to = 0.0
	_drone_to = 1.0
	_lamp_kill = 0.6
	await _wait(1.1)
	if s != _seq:
		return
	_fade_rate = 2.4
	_fade_to = 1.0
	await _wait(0.5)
	if s != _seq:
		return
	man.stop()
	play_requested.emit(_overwrite_slot)


## In through the middle of the doorway (clear of the open leaves); once inside, a step to the side
## of the table.
func _through_door(s: int) -> void:
	await _wait(0.25)
	if s != _seq:
		return
	await man.walk_to(Vector3(DOOR_X, PORCH_Y, -1.1))
	if s != _seq:
		return
	man.walk_to(Vector3(DOOR_X + 0.42, PORCH_Y, TABLE_AT.z + 1.9))


## The camera at his back, `back` metres behind him and a little over his right shoulder,
## looking where he goes.
func _behind_him(back: float, height: float, fov: float) -> Array:
	var fwd := Vector3(sin(man.rotation.y), 0, cos(man.rotation.y))
	var right := fwd.cross(Vector3.UP)
	var p := man.global_position
	return [p - fwd * back + right * 0.35 + Vector3(0, height, 0), p + fwd * 4.0 + Vector3(0, 1.3, 0), fov]


func _type_sub(text: String) -> void:
	_sub.text = text
	_sub.visible_ratio = 0.0
	var tw := create_tween()
	tw.tween_property(_sub, "visible_ratio", 1.0, 0.03 * text.length())


func _drop_butt(at: Vector3, into: Variant = null) -> void:
	if _butt != null:
		_butt.queue_free()
	_butt = Node3D.new()
	_world.add_child(_butt)
	_butt.global_position = at
	var stick := _cyl(0.008, 0.008, 0.06, Vector3.ZERO, _flat(Color(0.3, 0.2, 0.12)), _butt)
	stick.rotation.z = PI * 0.5
	var ember := _cyl(0.009, 0.009, 0.008, Vector3(0.032, 0, 0), _flat(Color(1.0, 0.4, 0.1), 4.0), _butt)
	ember.rotation.z = PI * 0.5
	var land := at + man.global_transform.basis * Vector3(-1.2, 0, 0.9)
	land.y = 0.012
	var far := into != null
	if far:
		land = into
	var arc := func(k: float) -> void:
		if _butt == null:
			return
		var p := at.lerp(land, k)
		p.y = lerpf(at.y, land.y, k * k if far else k) + sin(k * PI) * (0.7 if far else 0.45)
		_butt.global_position = p
		_butt.rotation.z = k * 12.0
	var tw := create_tween()
	tw.tween_method(arc, 0.0, 1.0, 1.6 if far else 0.4)


## Quit: he walks off along the cliff into the dark, smoking, while the lanterns go out behind
## him: at the end only the coal of his cigar, going away.
func _quit() -> void:
	var s := _begin()
	_place = "gone"
	_hint.text = ""
	_turn_to("quit")
	_music_to = 0.0
	MusicDirector.stop(4.6)                  # the song goes with the lights, all the way to black
	# he stays at his post, smoking (no walking off): only the lights go, then the dark
	await _wait(1.2)
	if s != _seq:
		return
	_lights_out = true                       # the lanterns gutter behind him, one by one
	await _wait(2.2)
	if s != _seq:
		return
	_fade_rate = 0.6
	_fade_to = 1.0
	await _wait(1.8)
	if s != _seq:
		return
	get_tree().quit()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if size.x > 0.0:
		var m := get_local_mouse_position() / size * 2.0 - Vector2.ONE
		_gaze = _gaze.lerp(m.clamp(Vector2(-1, -1), Vector2(1, 1)), 1.0 - exp(-delta * 2.0))
	_pick()
	_update_targets(delta)
	_update_man(delta)
	_update_scene(delta)
	_update_camera(delta)
	_update_audio(delta)
	_layers.show_near(_place == "porch" and not _busy)
	_layers.update(delta, _rim.flash)
	_env.fog_light_color = FOG.lerp(Color(0.2, 0.18, 0.25), _rim.flash * 0.18)
	_fade.color.a = move_toward(_fade.color.a, _fade_to, delta * _fade_rate)
	var title_on := 1.0 if _place == "porch" and not _busy else 0.0
	_title.modulate.a = move_toward(_title.modulate.a, title_on, delta * (1.5 if title_on > 0.5 else 4.0))
	_title_sub.modulate.a = _title.modulate.a
	_update_fidget(delta)
	_update_tip(delta)
	_update_crisp()
	if _hint_tag != null:
		_hint_tag.visible = _hint.text != ""
		if _hint_tag.visible:
			_hint_tag.reset_size()
			_hint_tag.position = Vector2((size.x - _hint_tag.size.x) * 0.5, size.y - _hint_tag.size.y - 18.0)


func _update_targets(delta: float) -> void:
	for i: int in range(_targets.size()):
		var t: Dictionary = _targets[i]
		var hot := i == _hot
		t["heat"] = move_toward(float(t["heat"]), 1.0 if hot else 0.0, delta * (7.0 if hot else 2.5))
		var heat: float = t["heat"]
		var l: Label3D = t["label"]
		var enabled := _enabled(t)
		if l != null:
			if t["place"] in ["porch", "confirm"]:
				l.modulate = CREAM.lerp(Color(1.0, 0.82, 0.55), heat) if enabled else ASH
				l.outline_modulate = Color(0.08, 0.04, 0.02, 0.85).lerp(Color(EMBER, 0.95), heat)
			else:
				l.modulate = INK_RED.lerp(Color(0.9, 0.25, 0.05), heat)
				l.scale = Vector3.ONE * (1.0 + 0.12 * heat)
		if t["edge"] != null:
			(t["edge"] as Node3D).visible = hot
		if t["plank"] != null:
			# the plank you point at rocks on its nail
			var n: Node3D = t["plank"]
			n.rotation.z = sin(_time * 7.0 + i) * 0.05 * heat
	if _hot != _last_hot:
		if _hot >= 0 and _targets[_hot]["place"] in ["porch", "rounds"]:
			_sfx("knock", -10.0, randf_range(0.9, 1.25))     # the plank knocks on its nail
		_last_hot = _hot
	# the phonograph and the card glow when you point at them; the phonograph hisses
	var hiss := false
	for i: int in range(_targets.size()):
		var t: Dictionary = _targets[i]
		if t.has("mats"):
			var on := i == _hot
			for m: Material in t["mats"]:
				m.next_pass = _hover_ink if on else _ink_mat
			if on and t.has("static"):
				hiss = true
	for i: int in range(_targets.size()):
		var t: Dictionary = _targets[i]
		if t.has("glow"):
			var lit := i == _hot or i == _round_lift
			for m: Material in t["glow"]:
				var bm := m as BaseMaterial3D
				bm.emission_enabled = true
				bm.emission = Color(1.0, 0.55, 0.2)
				bm.emission_energy_multiplier = move_toward(bm.emission_energy_multiplier, 0.9 if lit else 0.0, delta * 5.0)
	_static_gain = move_toward(_static_gain, 1.0 if (hiss or _dragging_vol) else 0.0, delta * 4.0)
	if _waves != null:
		var on := (hiss or _dragging_vol) and _volume > 0.01
		_waves.emitting = on
		_waves.speed_scale = 0.6 + _volume * 1.2
		_waves.scale = Vector3.ONE * (0.5 + _volume * 0.9)
		_wave_mat.albedo_color = Color(1, 1, 1, 0.25 + _volume * 0.75)
	if _static != null:
		if SFX_ON and _static_gain > 0.001 and not _static.playing:
			_static.play()
		_static.volume_db = linear_to_db(maxf(_static_gain, 0.0001)) - 14.0
		if _static_gain <= 0.001 and _static.playing:
			_static.stop()


## While he waits on the porch he is never still: a look at you, a look down at the pit, a
## hand to the hat, a hand to the gun.
func _update_fidget(_delta: float) -> void:
	pass


func _end_fidget_hand(_side: String, _after: float) -> void:
	pass


func _floor_y(p: Vector3) -> float:
	if p.z < 2.08 and p.x > -5.4 and p.x < 2.55:
		return PORCH_Y
	return 0.0 if Vector2(p.x + 1.0, p.z - 2.0).length() < 9.0 else _rim.height(p.x, p.z)


func _update_man(delta: float) -> void:
	if man == null:
		return
	man_head().global_position = man.global_position + Vector3(0, 1.75, 0)
	var y := _floor_y(man.global_position)
	man.global_position.y = lerpf(man.global_position.y, y, 1.0 - exp(-delta * 10.0))
	# the round taken to load: up off the crate, turning in the light
	for i: int in range(_rounds.size()):
		if _round_lift == -2:
			break
		var r := _rounds[i]
		var up := i == _round_lift
		var base: Vector3 = r.get_meta("home")
		r.position = r.position.lerp(base + (Vector3(0, 0.12, 0.04) if up else Vector3.ZERO), 1.0 - exp(-delta * 9.0))
		if up:
			r.rotation.y += delta * 5.0


func _update_scene(delta: float) -> void:
	var flick := 0.88 + 0.12 * sin(_time * 9.3) * sin(_time * 3.7 + 1.0)
	_dark = move_toward(_dark, 1.0 if _lights_out else 0.0, delta * 0.4)
	var alive := (1.0 - _dark) * (1.0 if _dark < 0.05 else 0.7 + 0.3 * sin(_time * 37.0))
	_lantern_light.light_energy = 3.0 * flick * alive
	_post_light.light_energy = 2.6 * (0.9 + 0.1 * sin(_time * 8.1 + 2.0) * sin(_time * 2.9)) * alive
	for k: int in range(_edge_lights.size()):
		_edge_lights[k].light_energy = 2.4 * (0.9 + 0.1 * sin(_time * 7.3 + k * 1.9) * sin(_time * 3.1 + k)) * alive
	for k: int in range(_window_lights.size()):
		_window_lights[k].light_energy = 0.9 * (0.92 + 0.08 * sin(_time * 5.1 + k * 2.0))
	if _rocker != null:
		_rocker.rotation.x = sin(_time * 0.9) * 0.035       # an empty rocking chair, in the wind
	_lamp_flame.light_energy = 0.35 * (0.9 + 0.1 * sin(_time * 12.0))
	# the card turns over (full screen face up)
	_card_turn = move_toward(_card_turn, 0.0 if _fullscreen else 1.0, delta * 4.0)
	var k := _card_turn * _card_turn * (3.0 - 2.0 * _card_turn)
	_card.rotation.z = k * PI
	_card.position.y = PHONO_AT.y + 0.704 + sin(k * PI) * 0.06
	# the batwing doors: pushed, they swing; let go, they swing back and forth till they settle
	# double-acting hinges with a spring in them: held by his hands they open without overshoot;
	# let go, they swing back through shut, out, in, smaller each time (about one swing a second)
	var want := 1.45 * _door_push
	var damp := lerpf(2.2, 9.0, clampf(_door_push, 0.0, 1.0))
	_door_v += ((want - _door_open) * 38.0 - _door_v * damp) * delta
	_door_open += _door_v * delta
	_leaves[0].rotation.y = _door_open
	_leaves[1].rotation.y = -_door_open
	# the heavy doors: folded back against the wall, or slammed shut (a hard stop, a bounce)
	var swing := (1.0 - _doors_shut) * PI * 0.5
	for d: int in range(_doors.size()):
		_doors[d].rotation.y = swing if d == 0 else -swing
	# the lamp over the table: it sways, and gutters when you come in
	_lamp_kick = move_toward(_lamp_kick, 0.0, delta * 0.5)
	_lamp.rotation.x = sin(_time * 0.8) * 0.05 + sin(_time * 3.1) * 0.09 * _lamp_kick
	_lamp.rotation.z = sin(_time * 0.63 + 1.0) * 0.04
	var e := 1.0
	if _lamp_kill > 0.0:
		_lamp_kill = maxf(0.0, _lamp_kill - delta * 0.7)
		var g := 1.0 - _lamp_kill
		e = clampf(g * 1.3 - 0.2 + 0.4 * sin(_time * 40.0) * _lamp_kill, 0.05, 1.0)
	_lamp_spot.light_energy = 7.5 * e * (0.95 + 0.05 * sin(_time * 11.0))
	_lamp_glow.light_energy = 0.5 * e
	# the Devil: his eyes kindle, his head comes round to the one coming in
	_devil_glare = move_toward(_devil_glare, _devil_glare_to, delta * 1.6)
	var glow := (0.35 + 0.65 * _devil_glare) * (0.92 + 0.08 * sin(_time * 5.0))
	for g: MeshInstance3D in _devil_eyes:
		(g.material_override as ShaderMaterial).set_shader_parameter("power", glow)
	if _devil_eye_light != null:
		_devil_eye_light.light_energy = 1.5 * glow
	if _devil_look != null:
		_devil_look.influence = move_toward(_devil_look.influence, _devil_look_to * 0.9, delta * 1.2)
	# the skull's sockets smoulder; pointed at, they flare
	var skull_hot := 0.0
	for t: Dictionary in _targets:
		if t.has("quit"):
			skull_hot = float(t["heat"])
	_skull_light.light_energy = 1.4 * skull_hot
	# the revolver: its cylinder spins down; the gun rattles a little with it
	_gun_spin = move_toward(_gun_spin, 0.0, delta * 1.0)
	if _drum != null:
		_drum.rotation.z = _cyl_angle
	if _gun != null:
		var tick := absf(sin(_cyl_angle * 3.0)) * _gun_spin
		_gun.transform = _gun_home * Transform3D(Basis(Vector3(0, 0, 1), tick * 0.025), Vector3.ZERO)
	# the phonograph jumps a little at each notch of the volume
	_phono_kick = move_toward(_phono_kick, 0.0, delta * 4.0)
	_phono.scale = Vector3.ONE * (1.0 + 0.04 * sin(_phono_kick * PI * 3.0) * _phono_kick)


func _update_camera(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var goal: Array
	if _cam_follow.is_valid():
		goal = _cam_follow.call()
		_spring_pos(goal[0], dt)
	elif camera_mode == "orbit":
		# round him: the angle springs, so the camera arcs instead of cutting through him
		var o := _orbit(_station)
		var dy := wrapf(float(o[0]) - _oyaw, -PI, PI)
		_oyaw_v += (dy * STIFF - _oyaw_v * DAMP) * dt
		_oyaw += _oyaw_v * dt
		_odist_v += ((float(o[1]) - _odist) * STIFF - _odist_v * DAMP) * dt
		_odist += _odist_v * dt
		_oh_v += ((float(o[2]) - _oh) * STIFF - _oh_v * DAMP) * dt
		_oh += _oh_v * dt
		goal = _shot(_station)
		_cam_pos = _pivot() + Vector3(sin(_oyaw) * _odist, _oh, cos(_oyaw) * _odist)
	else:
		goal = _shot(_station)
		_spring_pos(goal[0], dt)
	_look_vel += ((goal[1] - _cam_look) * STIFF - _look_vel * DAMP) * dt
	_cam_look += _look_vel * dt
	_fov_vel += ((float(goal[2]) - _cam_fov) * STIFF - _fov_vel * DAMP) * dt
	_cam_fov += _fov_vel * dt
	var right := (_cam_look - _cam_pos).cross(Vector3.UP).normalized()
	var drift := 1.0 if _place == "porch" and not _busy else 0.35
	var gaze := (right * _gaze.x * 0.35 + Vector3.UP * -_gaze.y * 0.18) * drift
	var sway := Vector3(sin(_time * 0.31) * 0.03, sin(_time * 0.47) * 0.018, 0)
	_shake = move_toward(_shake, 0.0, delta * 0.12)
	var jolt := Vector3(sin(_time * 90.0), cos(_time * 73.0), 0) * _shake
	_camera.fov = clampf(_cam_fov, 10.0, 90.0)
	_camera.look_at_from_position(_cam_pos + sway + gaze * 0.25 + jolt, _cam_look + gaze + sway * 0.5 + jolt)


func _spring_pos(to: Vector3, dt: float) -> void:
	_cam_vel += ((to - _cam_pos) * STIFF - _cam_vel * DAMP) * dt
	_cam_pos += _cam_vel * dt


func _update_audio(delta: float) -> void:
	_music_gain = move_toward(_music_gain, _music_to, delta * 0.8)
	_drone_gain = move_toward(_drone_gain, _drone_to, delta * 0.6)
	# the record is on the porch: closer to it, louder; inside, muffled and gone
	var d := _cam_pos.distance_to(Vector3(DOOR_X, 1.5, -1.0))
	var near := clampf(4.0 / maxf(d, 0.5), 0.8, 1.0)
	_music.volume_db = linear_to_db(maxf(_music_gain * near, 0.0001))
	_pit.volume_db = linear_to_db(maxf(_music_gain, 0.0001)) - 5.0
	_music_kick = move_toward(_music_kick, 0.0, delta * 0.9)
	_music.pitch_scale = 1.0 + _music_kick
	if _drone_gain > 0.001 and not _drone.playing:
		_drone.play()
	_drone.volume_db = linear_to_db(maxf(_drone_gain, 0.0001))
