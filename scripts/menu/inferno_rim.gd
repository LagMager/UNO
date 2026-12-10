class_name InfernoRim
extends Node3D

## What lies outside the Cantina's door: the rim of Dante's Hell, after Canto III and Doré, not
## the lava-and-pitchforks one.
## - The land is broken and uneven (noise), with crags and far ridges, never round hills.
## - Past it the ground falls into the funnel: broken terraces, each a ledge and a cliff, that
##   go down into a dark you can't see the end of, where something glows a dull red.
## - Round its lip runs the Acheron, black and slow; a lantern crosses it, back and forth.
## - A line of pale souls walks to the river behind no one, and further on, a spiral of tiny
##   lights goes down the terraces.
## - Out of the pit rises a whirl of ash drawn like an anime cloud, and the sky over it is
##   dragged into the same spiral. Now and then dry lightning flashes inside it.
## The Cantina stands at the origin, facing +Z, on a bluff: just behind it the land drops
## away (DROP metres) to the river, so from its porch you look down into the funnel.

const DIRT := preload("res://assets/textures/menu/umbral/um_ground_a.jpg")
const ROCK := preload("res://assets/textures/menu/ph_dark_rock.jpg")
const CENTER := Vector2(62.0, -44.0)   # the funnel, on the plain under the cliff (x, z)
const RIM := 34.0
const DEPTH := 55.0
const STEPS := 9.0                     # the nine circles
const RIVER_R := RIM + 8.0
const DROP := 34.0                     # the cliff: how far below the Cantina the river lies
const WATER_Y := -DROP - 1.15
const SHORE := Vector2(26.0, -14.0)    # where the souls go down to the water

var flash := 0.0                       # 0..1, the lightning right now
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _rimn := FastNoiseLite.new()
var _noise_tex: NoiseTexture2D
var _terrain_mat: ShaderMaterial
var _vortex_mats: Array[ShaderMaterial] = []
var _bolt: OmniLight3D
var _next_bolt := 6.0
var _bolt_t := -1.0
var _souls: MultiMesh
var _lights: MultiMesh
var _path: PackedVector3Array = []     # the souls' way: to the river, then down the spiral
var _path_len: PackedFloat32Array = []
var _boat: Node3D
var _time := 0.0
var sky_material: ShaderMaterial
var thunder: Callable                  # called a moment after each flash
## The nine circles, top to bottom, each a ring of lights round its ledge in its own colour:
## Limbo, Lust, Gluttony, Greed, Wrath, Heresy (the burning tombs), Violence (the river of
## blood), Fraud (the pits of pitch and sulphur), Treachery (the ice of Cocytus, at the bottom).
## Only fire, from the dull coals of the top ledges to the hot ones below; the bottom is the ice,
## a cold grey without colour.
const CIRCLES := [Color(0.42, 0.13, 0.07), Color(0.5, 0.15, 0.07), Color(0.58, 0.18, 0.07), Color(0.68, 0.22, 0.08),
	Color(0.78, 0.26, 0.08), Color(0.86, 0.3, 0.09), Color(0.95, 0.36, 0.1), Color(1.0, 0.45, 0.14), Color(0.5, 0.5, 0.52)]
const DEPTH_GLOW := preload("res://resources/shaders/pit_glow.gdshader")
const SOUL_DIR := "res://assets/models/menu/umbral/um_soul_"
## The damned: the Forastero's own body, pale, frozen in poses from Mixamo clips (Blender:
## Idea videojuego/herramientas/blender_mcp/umbral/): bent (and pushing a weight round the ledge,
## like the misers), weeping into a hand, brooding, huddled on the rock. What each ledge does:
const LEDGE_POSES := ["brood", "weep", "huddle", "bent", "weep", "huddle", "bent", "brood"]
const SOUL_SCALE := 1.35                # a little larger than a man, to read from the porch
var _damned: Array = []                 # [{mm, pose, items: [[angle, radius, speed, phase]]}]
var _circle_mats: Array[StandardMaterial3D] = []
var _haze: ShaderMaterial


## The dusk of the pit, and over it a smoke gone yellow, poisoned, turning into the spiral.
func _sky_colours() -> void:
	sky_material.set_shader_parameter("horizon_col", Color(0.2, 0.075, 0.05))
	# (a dull, deep red: a bright orange band read as a stripe along the bottom of the menu)
	sky_material.set_shader_parameter("band_col", Color(0.36, 0.1, 0.045))
	sky_material.set_shader_parameter("top_col", Color(0.045, 0.03, 0.035))
	sky_material.set_shader_parameter("cloud_dark", Color(0.12, 0.09, 0.06))
	sky_material.set_shader_parameter("cloud_lit", Color(0.46, 0.33, 0.15))
	sky_material.set_shader_parameter("swirl", 0.02)


func _init() -> void:
	_noise.seed = 11
	_noise.frequency = 0.03
	_noise.fractal_octaves = 4
	_detail.seed = 12
	_detail.frequency = 0.17
	_ridge.seed = 13
	_ridge.frequency = 0.011
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 4
	_rimn.seed = 14
	_rimn.frequency = 0.9


func _ready() -> void:
	_noise_tex = NoiseTexture2D.new()
	_noise_tex.seamless = true
	_noise_tex.width = 256
	_noise_tex.height = 256
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.012
	n.fractal_octaves = 4
	_noise_tex.noise = n
	_build_terrain()
	_build_river()
	_build_vortex()
	_build_souls()
	_build_circles()
	_build_damned()
	_build_rims()
	_build_depths()
	_build_lip()
	_build_embers()
	_build_boat()
	_build_sky()
	_bolt = OmniLight3D.new()
	_bolt.light_color = Color(0.78, 0.76, 0.95)
	_bolt.omni_range = 260.0
	_bolt.omni_attenuation = 0.6
	_bolt.light_energy = 0.0
	_bolt.position = Vector3(CENTER.x, 30.0, CENTER.y)
	add_child(_bolt)


## The height of the land at (x, z): what the Cantina, the souls and the camera stand on.
func height(x: float, z: float) -> float:
	var base := 0.35 + _noise.get_noise_2d(x, z) * 0.9 + _detail.get_noise_2d(x, z) * 0.45
	base += maxf(0.0, _ridge.get_noise_2d(x * 9.0, z * 9.0) - 0.25) * 0.9      # stones and ridges of dirt
	# flat only right by the porch, the path to it and the signpost
	var yard := smoothstep(3.5, 9.0, Vector2(x - 0.5, z - 3.0).length())
	base *= yard
	# rocks and crags behind and to the left, ridges far off: never round
	var far := smoothstep(70.0, 140.0, Vector2(x - 10.0, z).length())
	var r := 1.0 - absf(_ridge.get_noise_2d(x, z))
	base += pow(r, 3.0) * 16.0 * far     # low: the painted ridges stand behind them
	var left := smoothstep(-12.0, -40.0, x) * smoothstep(-6.0, -30.0, z)
	base += pow(maxf(0.0, _ridge.get_noise_2d(x * 2.6, z * 2.6) + 0.2), 1.5) * 14.0 * left
	# the funnel
	var to := Vector2(x, z) - CENTER
	var dist := to.length()
	var th := atan2(to.y, to.x)
	var rim := RIM * (1.0 + 0.12 * _rimn.get_noise_2d(cos(th) * 2.0, sin(th) * 2.0))
	var u := dist / rim + _noise.get_noise_2d(x * 1.7 + 40.0, z * 1.7) * 0.045
	# its lip stands a little proud, in crags
	var lip := smoothstep(1.25, 1.0, u) * (1.6 + maxf(0.0, _ridge.get_noise_2d(x * 3.0, z * 3.0)) * 4.0)
	base = base * smoothstep(1.0, 1.3, u) + lip
	# the Acheron: a channel round it
	var rd := dist - (rim + 8.0)
	base -= 2.6 * exp(-rd * rd / 14.0)
	# the cliff: just past the signpost the land falls away, down to the plain of the
	# vestibule where the river and the funnel are (it runs back past the Cantina's side)
	# its line wanders and bites into the ground (never straight), and just before it the rock
	# rises in broken teeth
	var bite := maxf(0.0, _ridge.get_noise_2d(z * 0.9, 3.0)) * 2.2
	var edge := x - (6.4 + maxf(0.0, -z) * 0.25) + _noise.get_noise_2d(13.0, z * 0.35) * 2.0 \
		+ _detail.get_noise_2d(x * 0.7, z * 0.7) * 1.1 + bite
	var teeth := smoothstep(-2.6, -0.5, edge) * (1.0 - smoothstep(-0.5, 0.5, edge))
	base += teeth * (0.2 + maxf(0.0, _ridge.get_noise_2d(x * 4.0, z * 4.0)) * 1.3)
	# flat where the Forastero stands at his post (the rocks of the edge buried his boot)
	base *= smoothstep(1.6, 3.0, Vector2(x - 2.12, z - 2.3).length())
	base -= DROP * smoothstep(0.0, 2.6, edge)
	if u >= 1.0:
		return base
	# terraces: each a wide ledge, then a cliff; the noise breaks them so none is a circle
	var v := (1.0 - u) * STEPS
	var f := v - floorf(v)
	var s := floorf(v) + smoothstep(0.6, 1.0, f)
	var depth := DEPTH * pow(s / STEPS, 1.05)
	depth += _detail.get_noise_2d(x * 0.6, z * 0.6) * 1.4 * (1.0 - smoothstep(0.62, 1.0, f))
	if u < 0.1:
		depth += (0.1 - u) * 400.0      # the shaft, straight down into the dark
	return lip - depth - DROP


func _build_terrain() -> void:
	var x0 := -50.0
	var x1 := 130.0
	var z0 := -150.0
	var z1 := 30.0
	var stp := 1.0
	var nx := int((x1 - x0) / stp) + 1
	var nz := int((z1 - z0) / stp) + 1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(nx * nz)
	uvs.resize(nx * nz)
	for j: int in range(nz):
		for i: int in range(nx):
			var x := x0 + i * stp
			var z := z0 + j * stp
			# the grid wobbles a little so no line of it reads straight
			var jx := x + _detail.get_noise_2d(x * 3.0, z * 3.0) * 0.5
			var jz := z + _detail.get_noise_2d(z * 3.0, x * 3.0) * 0.5
			verts[j * nx + i] = Vector3(jx, height(jx, jz), jz)
			uvs[j * nx + i] = Vector2(jx, jz)
	var idx := PackedInt32Array()
	for j: int in range(nz - 1):
		for i: int in range(nx - 1):
			var a := j * nx + i
			idx.append_array([a, a + 1, a + nx, a + 1, a + nx + 1, a + nx])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in range(verts.size()):
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	for k: int in idx:
		st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = preload("res://resources/shaders/menu_terrain.gdshader")
	_terrain_mat.set_shader_parameter("dirt_tex", DIRT)
	_terrain_mat.set_shader_parameter("rock_tex", ROCK)
	_terrain_mat.set_shader_parameter("deep_glow", Color(0.25, 0.45, 0.6))
	_terrain_mat.set_shader_parameter("dirt_tint", Color(0.5, 0.45, 0.42))
	_terrain_mat.set_shader_parameter("rock_tint", Color(0.5, 0.5, 0.54))
	mi.material_override = _terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# boulders on the flats, so the yard isn't a carpet
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var rock_m := StandardMaterial3D.new()
	rock_m.albedo_texture = ROCK
	rock_m.uv1_triplanar = true
	rock_m.uv1_scale = Vector3(0.4, 0.4, 0.4)
	rock_m.albedo_color = Color(0.55, 0.5, 0.47)
	rock_m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	rock_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var placed := 0
	while placed < 70:
		var x := rng.randf_range(-40.0, 60.0)
		var z := rng.randf_range(-30.0, 30.0)
		if Vector2(x + 1.0, z - 2.0).length() < 11.0:
			continue
		var to := Vector2(x, z) - CENTER
		if to.length() < RIVER_R + 6.0:
			continue
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := rng.randf_range(0.3, 1.6) * (1.6 if rng.randf() < 0.15 else 1.0)
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 7
		sm.rings = 4
		b.mesh = sm
		b.material_override = rock_m
		b.scale = Vector3(rng.randf_range(0.8, 1.5), rng.randf_range(0.45, 0.9), rng.randf_range(0.8, 1.4))
		b.rotation = Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)
		b.position = Vector3(x, height(x, z) - r * 0.25, z)
		add_child(b)
		placed += 1


func _build_river() -> void:
	# a ring of water at the bottom of the channel, ragged at both edges (the ground hides them)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 160
	var y := WATER_Y
	for k: int in range(seg):
		var a0 := float(k) / seg * TAU
		var a1 := float(k + 1) / seg * TAU
		var pts := []
		for a: float in [a0, a1]:
			var rim := RIM * (1.0 + 0.12 * _rimn.get_noise_2d(cos(a) * 2.0, sin(a) * 2.0))
			for r: float in [rim + 3.0, rim + 13.0]:
				pts.append(Vector3(CENTER.x + cos(a) * r, y, CENTER.y + sin(a) * r))
		for p: int in [0, 2, 1, 1, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(pts[p])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://resources/shaders/acheron.gdshader")
	m.set_shader_parameter("noise", _noise_tex)
	m.set_shader_parameter("center", CENTER)
	mi.material_override = m
	add_child(mi)


func _build_vortex() -> void:
	# three tubes, one inside the other, flaring as they rise: they turn at their own speeds
	var layers := [[1.0, 0.012, 0.6, 0.0], [0.78, -0.018, 0.63, 0.37]]
	for L: Array in layers:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var seg := 48
		var rings := 24
		var y0 := -95.0
		var y1 := 150.0
		for j: int in range(rings):
			for k: int in range(seg):
				var quad := []
				for dj: int in [0, 1]:
					for dk: int in [0, 1]:
						var t := float(j + dj) / rings
						var a := float(k + dk) / seg * TAU
						var r := lerpf(5.0, 34.0, pow(t, 1.4)) * float(L[0])
						var y := lerpf(y0, y1, t)
						quad.append([Vector3(CENTER.x + cos(a) * r, y, CENTER.y + sin(a) * r), Vector2(float(k + dk) / seg, t)])
				for p: int in [0, 1, 2, 1, 3, 2]:
					st.set_uv(quad[p][1])
					st.add_vertex(quad[p][0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := ShaderMaterial.new()
		m.shader = preload("res://resources/shaders/ash_vortex.gdshader")
		m.set_shader_parameter("noise", _noise_tex)
		m.set_shader_parameter("speed", L[1])
		m.set_shader_parameter("cut", L[2])
		m.set_shader_parameter("seed", L[3])
		m.set_shader_parameter("pit", Color(1.0, 0.36, 0.12))
		m.set_shader_parameter("dark", Color(0.1, 0.06, 0.055))
		m.set_shader_parameter("mid", Color(0.22, 0.12, 0.09))
		m.set_shader_parameter("lit", Color(0.42, 0.22, 0.14))
		m.set_shader_parameter("ink", Color(0.04, 0.025, 0.025))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vortex_mats.append(m)
		add_child(mi)
	# the glow at the bottom of it all
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.9, 0.28, 0.1)
	glow.omni_range = 120.0
	glow.light_energy = 6.0
	# a red haze rising out of the pit, drawn as light on a card that always faces the porch
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.35, 0.12, 1.0))
	g.set_color(1, Color(0.3, 0.02, 0.0, 0.0))
	tex.gradient = g
	_haze = ShaderMaterial.new()
	_haze.shader = preload("res://resources/shaders/menu_layer_add.gdshader")
	_haze.set_shader_parameter("tex", tex)
	_haze.set_shader_parameter("soft_edges", 0.0)
	# (faint: from the porch, low at his boots, the haze lay along the horizon as an orange band)
	_haze.set_shader_parameter("tint", Color(1.0, 0.34, 0.12, 0.3))
	var card := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(RIM * 2.6, RIM * 1.4)
	card.mesh = q
	card.material_override = _haze
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card)
	var at := Vector3(CENTER.x, -DROP - 18.0, CENTER.y)
	var f := Vector3(3.2, 1.75, 6.4) - at
	f.y = 0.0
	f = f.normalized()
	card.global_transform = Transform3D(Basis(Vector3.UP.cross(f).normalized(), Vector3.UP, f), at)
	glow.position = Vector3(CENTER.x, -70.0, CENTER.y)
	add_child(glow)


func _build_souls() -> void:
	# the way: from the right of the yard to the river's near shore, then (across) down the spiral
	var shore_dir := (SHORE - CENTER).normalized()
	var a0 := atan2(shore_dir.y, shore_dir.x)
	var pts: Array[Vector2] = [Vector2(13.0, 18.0), Vector2(16.0, 6.0), Vector2(19.0, -4.0), Vector2(23.0, -16.0),
		CENTER + shore_dir * (RIVER_R + 6.0), CENTER + shore_dir * (RIVER_R + 3.5)]
	for k: int in range(1, 260):
		var s := float(k) / 260.0
		var a := a0 + s * TAU * 2.4
		var r := RIM * (0.97 - 0.8 * s)
		pts.append(CENTER + Vector2(cos(a), sin(a)) * r)
	_path.clear()
	_path_len.clear()
	var total := 0.0
	for k: int in range(pts.size()):
		var p := pts[k]
		var p3 := Vector3(p.x, height(p.x, p.y), p.y)
		if k > 0:
			total += p3.distance_to(_path[k - 1])
		_path.append(p3)
		_path_len.append(total)
	_souls = MultiMesh.new()
	_souls.transform_format = MultiMesh.TRANSFORM_3D
	_souls.instance_count = 300
	_souls.mesh = _soul_mesh("weep")
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _souls
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	var dot := SphereMesh.new()
	dot.radius = 0.22
	dot.height = 0.44
	dot.radial_segments = 6
	dot.rings = 3
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1.0, 0.62, 0.28)
	dot.material = dm
	_lights = MultiMesh.new()
	_lights.transform_format = MultiMesh.TRANSFORM_3D
	_lights.instance_count = 300 / 6
	_lights.mesh = dot
	var lmi := MultiMeshInstance3D.new()
	lmi.multimesh = _lights
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lmi)


var _soul_mat: StandardMaterial3D


## One of the frozen bodies, with the pale material of the damned.
func _soul_mesh(pose: String) -> Mesh:
	if _soul_mat == null:
		_soul_mat = StandardMaterial3D.new()
		# dark figures against the glow (pale ones read as white specks, noise, from the porch)
		_soul_mat.albedo_color = Color(0.2, 0.13, 0.11)
		_soul_mat.emission_enabled = true
		_soul_mat.emission = Color(0.3, 0.07, 0.03)
		_soul_mat.emission_energy_multiplier = 0.4
		_soul_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		_soul_mat.disable_fog = true
	var sc := (load(SOUL_DIR + pose + ".glb") as PackedScene).instantiate()
	var mi := sc.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var m := mi.mesh.duplicate() as Mesh
	sc.free()
	for k: int in range(m.get_surface_count()):
		m.surface_set_material(k, _soul_mat)
	return m


## The damned on the ledges, each doing what its circle makes it do.
func _build_damned() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var rock := SphereMesh.new()
	rock.radius = 0.75
	rock.height = 1.4
	rock.radial_segments = 7
	rock.rings = 4
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.2, 0.13, 0.1)
	rm.disable_fog = true
	rock.material = rm
	for k: int in range(LEDGE_POSES.size()):
		var pose: String = LEDGE_POSES[k]
		var u := 1.0 - (float(k) + 0.55) / STEPS
		var n := int(8 + 26 * u)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = n
		mm.mesh = _soul_mesh(pose)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var rocks: MultiMesh = null
		if pose == "bent":
			rocks = MultiMesh.new()
			rocks.transform_format = MultiMesh.TRANSFORM_3D
			rocks.instance_count = n
			rocks.mesh = rock
			var ri := MultiMeshInstance3D.new()
			ri.multimesh = rocks
			ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ri)
		var items: Array = []
		for i: int in range(n):
			var spd := rng.randf_range(0.01, 0.018) if pose == "bent" else 0.0
			items.append([rng.randf() * TAU, RIM * u * rng.randf_range(0.96, 1.03), spd, rng.randf() * TAU])
		_damned.append({"mm": mm, "rocks": rocks, "pose": pose, "items": items})


func _update_damned() -> void:
	for d: Dictionary in _damned:
		var mm: MultiMesh = d["mm"]
		var rocks: MultiMesh = d["rocks"]
		var items: Array = d["items"]
		for i: int in range(items.size()):
			var it: Array = items[i]
			var spd: float = it[2]
			var a: float = float(it[0]) + spd * _time
			var r: float = it[1]
			var x := CENTER.x + cos(a) * r
			var z := CENTER.y + sin(a) * r
			var p := Vector3(x, height(x, z) - 0.05, z)
			var yaw: float = it[3]
			if spd > 0.0:
				var tangent := Vector3(-sin(a), 0, cos(a))     # the way round they push
				yaw = atan2(tangent.x, tangent.z)
				p.y += absf(sin(_time * 1.6 + yaw * 3.0)) * 0.08   # heaving
			var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * SOUL_SCALE)
			mm.set_instance_transform(i, Transform3D(b, p))
			if rocks != null:
				var fwd := Vector3(sin(yaw), 0, cos(yaw))
				var rp := p + fwd * 1.3
				rp.y = height(rp.x, rp.z) + 0.6
				rocks.set_instance_transform(i, Transform3D(Basis(fwd.cross(Vector3.UP).normalized(), -spd * _time * 60.0), rp))


## The lip of each circle, drawn in fire: a thin line of embers along every ledge, so the
## funnel reads as what it is, nine rings going down.
func _build_rims() -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k: int in range(int(STEPS)):
		var u := 1.0 - (float(k) + 0.08) / STEPS
		var c: Color = CIRCLES[mini(k, CIRCLES.size() - 1)]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var segs := 160
		for i: int in range(segs + 1):
			var a := float(i) / segs * TAU
			var rim := RIM * (1.0 + 0.12 * _rimn.get_noise_2d(cos(a) * 2.0, sin(a) * 2.0))
			for side: float in [0.0, 1.0]:
				var r := rim * u + side * 0.55
				var x := CENTER.x + cos(a) * r
				var z := CENTER.y + sin(a) * r
				st.set_color(Color(c.r * 1.05, c.g * 0.9, c.b * 0.9))
				st.add_vertex(Vector3(x, height(x, z) + 0.12, z))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## The bottom of the pit glows: a red core far down, its light coming up the funnel, so the eye
## reads a hole going down and down, darker at the lip, hotter at the bottom.
func _build_depths() -> void:
	var bottom := Vector3(CENTER.x, height(CENTER.x, CENTER.y) + 1.0, CENTER.y)
	var core := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(RIM * 1.1, RIM * 1.1)
	core.mesh = q
	var m := ShaderMaterial.new()
	m.shader = DEPTH_GLOW
	core.material_override = m
	core.position = bottom
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	for k: int in range(3):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.3, 0.08).lerp(Color(1.0, 0.55, 0.2), k * 0.3)
		l.light_energy = 10.0 - k * 2.0
		l.omni_range = 26.0 + k * 18.0
		l.omni_attenuation = 1.3
		l.position = bottom + Vector3(0, 2.0 + k * 9.0, 0)
		add_child(l)


## The face of the cliff he stands by, lit from below by the pit's glow: red light down the drop,
## so the ground (lit by the lanterns) and the fall never melt into one dark.
func _build_lip() -> void:
	var pts: Array[Vector3] = []
	var z := 16.0
	while z > -46.0:
		var x := 0.0
		var top := height(0.0, z)
		while x < 30.0 and height(x, z) > top - 3.0:
			x += 0.15
		if x < 30.0:
			pts.append(Vector3(x - 0.25, height(x - 0.6, z) + 0.06, z))
		z -= 0.6
	if pts.size() < 2:
		return
	for i: int in range(0, pts.size(), 12):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.32, 0.1)
		l.light_energy = 2.2
		l.omni_range = 7.0
		l.position = pts[i] + Vector3(1.5, -4.0, 0)
		add_child(l)


func _build_circles() -> void:
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 6
	dot.rings = 3
	for k: int in range(CIRCLES.size()):
		var u := 1.0 - (float(k) + 0.32) / STEPS
		var n := int(14 + 50 * u)        # fires along the ledge, not a line
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = n
		mm.mesh = dot
		var rng := RandomNumberGenerator.new()
		rng.seed = 300 + k
		for i: int in range(n):
			var a := (float(i) + rng.randf() * 0.6) / n * TAU
			var rim := RIM * (1.0 + 0.12 * _rimn.get_noise_2d(cos(a) * 2.0, sin(a) * 2.0))
			var r := rim * u * rng.randf_range(0.97, 1.02)
			var x := CENTER.x + cos(a) * r
			var z := CENTER.y + sin(a) * r
			var sc := rng.randf_range(0.5, 1.0)
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), Vector3(x, height(x, z) + 0.7, z)))
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = CIRCLES[k]
		m.disable_fog = true
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_circle_mats.append(m)
		# a light for each circle, so its ledge is lit in its colour
		var l := OmniLight3D.new()
		l.light_color = CIRCLES[k]
		l.light_energy = 4.5
		l.omni_range = RIM * u * 1.3 + 8.0
		l.omni_attenuation = 1.6
		l.position = Vector3(CENTER.x, height(CENTER.x + RIM * u, CENTER.y) + 6.0, CENTER.y)
		add_child(l)


func _build_embers() -> void:
	var p := CPUParticles3D.new()
	p.amount = 140
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(26.0, 6.0, 30.0)
	p.position = Vector3(26.0, -DROP + 4.0, -14.0)
	p.direction = Vector3(0, 1, 0)
	p.spread = 20.0
	p.gravity = Vector3(0.3, 1.2, 0)
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5
	p.damping_min = 0.1
	p.damping_max = 0.4
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.3, 1.0))
	g.add_point(0.4, Color(1.0, 0.35, 0.08, 0.9))
	g.set_color(g.get_point_count() - 1, Color(0.5, 0.05, 0.0, 0.0))
	p.color_ramp = g
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.3))
	p.scale_amount_curve = curve
	add_child(p)
	var under := OmniLight3D.new()
	under.light_color = Color(0.95, 0.3, 0.1)
	under.light_energy = 2.6
	under.omni_range = 32.0
	under.omni_attenuation = 1.4
	under.position = Vector3(14.0, -DROP + 2.0, -6.0)
	add_child(under)


func _path_at(d: float) -> Array:
	var total := _path_len[_path_len.size() - 1]
	d = fposmod(d, total)
	var lo := 0
	var hi := _path_len.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _path_len[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := maxf(_path_len[hi] - _path_len[lo], 0.0001)
	var t := (d - _path_len[lo]) / seg
	return [_path[lo].lerp(_path[hi], t), (_path[hi] - _path[lo]).normalized(), lo]


func _build_boat() -> void:
	_boat = Node3D.new()
	add_child(_boat)
	var hull := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.9, 0.3, 2.6)
	hull.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.08, 0.07)
	hull.material_override = m
	_boat.add_child(hull)
	var ferryman := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = 0.22
	c.height = 1.7
	ferryman.mesh = c
	ferryman.material_override = m
	ferryman.position = Vector3(0, 0.95, -0.7)
	_boat.add_child(ferryman)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.65, 0.3)
	lamp.omni_range = 9.0
	lamp.light_energy = 1.6
	lamp.position = Vector3(0.3, 1.6, 1.1)
	_boat.add_child(lamp)
	var bulb := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.09
	s.height = 0.18
	bulb.mesh = s
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(1.0, 0.75, 0.4)
	bulb.material_override = bmat
	bulb.position = lamp.position
	_boat.add_child(bulb)


func _build_sky() -> void:
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://resources/shaders/menu_sky.gdshader")
	sky_material.set_shader_parameter("noise", _noise_tex)
	_sky_colours()
	var eye := Vector3(1.0, 0.22, 4.6)    # the porch camera (low, at the Forastero's boots)
	sky_material.set_shader_parameter("vortex_dir", (Vector3(CENTER.x, 95.0, CENTER.y) - eye).normalized())
	# the eye of the spiral, on the cloud ceiling high over the pit (see menu_sky.gdshader)
	var over := Vector3(CENTER.x, 160.0, CENTER.y) - eye
	sky_material.set_shader_parameter("vortex_center", Vector2(over.x, over.z) / over.y)


func _process(delta: float) -> void:
	_time += delta
	_update_damned()
	# the line of souls: slow, all at the same pace, never stopping
	var total := _path_len[_path_len.size() - 1]
	var n := _souls.instance_count
	var shore := _path_len[5]
	for i: int in range(n):
		var d := fposmod(float(i) / n * total + _time * 0.55, total)
		var at: Array = _path_at(d)
		var p: Vector3 = at[0]
		var dir: Vector3 = at[1]
		var bob := sin(_time * 2.2 + i * 1.7) * 0.04
		var hide := 1.0
		if d > shore - 1.5 and d < shore + 30.0:
			hide = 0.0                     # they wait for the boat; the river takes them across
		var b := Basis.looking_at(Vector3(dir.x, 0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.01 else Vector3.FORWARD, Vector3.UP)
		b = b * Basis(Vector3.UP, PI)       # (the bodies face their +Z)
		_souls.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * hide * 0.9), p + Vector3(0, bob, 0)))
		if i % 6 == 0 and i / 6 < _lights.instance_count:
			var lp := p + b * Vector3(0.25, 0.65, -0.3)
			_lights.set_instance_transform(i / 6, Transform3D(Basis().scaled(Vector3.ONE * hide * (0.85 + 0.15 * sin(_time * 9.0 + i))), lp))
	# the boat crosses the river where they wait, and comes back
	var shore_dir := (SHORE - CENTER).normalized()
	var k := 0.5 - 0.5 * cos(_time * 0.12)
	var r := lerpf(RIVER_R + 4.0, RIVER_R - 4.0, k)
	var side := Vector2(-shore_dir.y, shore_dir.x) * 3.0
	var bp := CENTER + shore_dir * r + side
	_boat.position = Vector3(bp.x, WATER_Y + 0.1 + sin(_time * 1.3) * 0.05, bp.y)
	_boat.rotation.y = atan2(shore_dir.x, shore_dir.y)
	# dry lightning inside the whirl, now and then: a flash, a flicker, and later the roll of it
	_next_bolt -= delta
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(5.0, 10.0)
		_bolt_t = 0.0
		_bolt.position = Vector3(CENTER.x + randf_range(-25, 25), randf_range(10.0, 60.0), CENTER.y + randf_range(-25, 25))
	if _bolt_t >= 0.0:
		_bolt_t += delta
		var f := exp(-_bolt_t * 9.0) + 0.6 * exp(-maxf(0.0, _bolt_t - 0.18) * 12.0) * float(_bolt_t > 0.18)
		flash = clampf(f, 0.0, 1.0)
		if _bolt_t - delta < 1.6 and _bolt_t >= 1.6 and thunder.is_valid():
			thunder.call()
		if _bolt_t > 2.0:
			_bolt_t = -1.0
			flash = 0.0
	_bolt.light_energy = flash * 2.2
	for m: ShaderMaterial in _vortex_mats:
		m.set_shader_parameter("flash", flash)
	_terrain_mat.set_shader_parameter("flash", flash)
	sky_material.set_shader_parameter("flash", flash)
	_haze.set_shader_parameter("fade", 0.75 + 0.25 * sin(_time * 0.9) * sin(_time * 0.37))
	for ci: int in range(_circle_mats.size()):
		var f := 0.8 + 0.2 * sin(_time * (2.0 + ci * 0.7) + ci)
		var c: Color = CIRCLES[ci]
		_circle_mats[ci].albedo_color = Color(c.r * f, c.g * f, c.b * f) * 1.3
