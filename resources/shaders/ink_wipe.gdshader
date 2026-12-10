shader_type canvas_item;
// Black ink over the screen that recedes from the middle out, with a torn, inky edge (noise),
// revealing what is under it. progress 0: all ink; 1: all gone.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec4 ink : source_color = vec4(0.02, 0.015, 0.012, 1.0);
uniform vec4 edge : source_color = vec4(0.45, 0.1, 0.04, 1.0);   // a thin ember rim on the ink's edge

void fragment() {
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float d = length((UV - 0.5) * aspect) / length(vec2(0.5) * aspect);
	float n = texture(noise, UV * 1.3).r * 0.42 + texture(noise, UV * 3.2 + 0.3).r * 0.16;
	float m = d * 0.75 + n;                  // where the ink still lies
	float front = progress * 1.45;
	if (m < front - 0.045) {
		discard;
	}
	COLOR = m < front ? edge : ink;
}
