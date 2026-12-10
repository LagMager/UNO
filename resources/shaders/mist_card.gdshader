shader_type spatial;
// A bank of low cloud or mist floating over the abyss, seen from the porch: a card that always
// faces the camera, its shape torn out of noise that slowly drifts, drawn like the sky's clouds
// (two flat tones and an ink edge), warm underneath from the pit's glow.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 dark : source_color = vec3(0.09, 0.05, 0.045);
uniform vec3 lit : source_color = vec3(0.3, 0.16, 0.1);
uniform vec3 glow : source_color = vec3(0.5, 0.14, 0.05);
uniform vec3 ink : source_color = vec3(0.035, 0.02, 0.02);
uniform float seed = 0.0;
uniform float drift = 0.01;
uniform float opacity = 0.9;

void vertex() {
	// billboard: keep the card's size, turn it to the camera (only round the vertical axis)
	vec3 cam_right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 world = MODEL_MATRIX[3].xyz + cam_right * VERTEX.x * scale.x + up * VERTEX.y * scale.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = UV * vec2(0.9, 0.45) + vec2(seed + TIME * drift, seed * 0.37);
	float n = texture(noise, p).r * 0.65 + texture(noise, p * 2.3 + vec2(0.0, TIME * drift * 0.5)).r * 0.35;
	// a soft lens: thick in the middle, torn at the edges, flatter on the bottom
	vec2 c = (UV - vec2(0.5, 0.55)) * vec2(2.0, 2.4);
	float shape = n + 0.12 - dot(c, c) * 0.5;
	if (shape < 0.32) {
		discard;
	}
	vec3 col = shape > 0.44 ? lit : dark;
	col = mix(col, glow, smoothstep(0.45, 1.0, UV.y) * 0.55);      // the pit's red from below
	if (shape < 0.345) {
		col = ink;
	}
	ALBEDO = col;
	ALPHA = opacity;
}
