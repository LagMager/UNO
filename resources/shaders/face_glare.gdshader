shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Where his face should be: a white glare you cannot look into. A hard white core, a halo in
// flat rings (like the fire, no smooth gradient: the screen's dither does the rest). Turns to
// the camera. `power` is driven by the script (dim while he waits, full when you come in).

uniform float power = 0.4;
uniform vec4 core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 halo : source_color = vec4(0.75, 0.8, 1.0, 1.0);

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * s.x, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * s.y, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * s.z, 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y *= 0.85;
	float r = length(p);
	float flick = 0.94 + 0.06 * sin(TIME * 23.0) * sin(TIME * 7.0);
	float rings = floor((1.0 - r) * 4.0) / 4.0;          // flat bands
	float a = clamp(rings, 0.0, 1.0) * power * flick;
	vec3 c = mix(halo.rgb, core.rgb, step(0.7, 1.0 - r));
	ALBEDO = c * a * 2.0;
}
