shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// The light at the bottom of the pit, seen from above: a hot core in flat rings (like the fire,
// no smooth gradient: the screen's dither breaks the bands), breathing slowly.

uniform vec4 hot : source_color = vec4(1.0, 0.55, 0.18, 1.0);
uniform vec4 deep : source_color = vec4(0.6, 0.06, 0.02, 1.0);

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float breathe = 0.85 + 0.15 * sin(TIME * 0.7) * sin(TIME * 1.9 + 1.0);
	float band = floor((1.0 - r) * 5.0) / 5.0;
	float a = clamp(band, 0.0, 1.0) * breathe;
	vec3 c = mix(deep.rgb, hot.rgb, a * a);
	ALBEDO = c * a * 1.6;
}
