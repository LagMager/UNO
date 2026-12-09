shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_add;
// A painted layer that adds light: the speed lines round the whirl, the bolt.

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec2 scroll = vec2(0.0);
uniform vec2 repeat = vec2(1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float fade = 1.0;
uniform float flip = 0.0;
uniform float soft_edges = 1.0;

void fragment() {
	vec2 uv = UV;
	if (flip > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec4 c = texture(tex, uv * repeat + scroll * TIME);
	// the lines thin out toward the edges of the card
	float edge = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x) * smoothstep(0.0, 0.2, UV.y) * smoothstep(1.0, 0.8, UV.y);
	edge = mix(1.0, edge, soft_edges);
	ALBEDO = c.rgb * tint.rgb * c.a * tint.a * fade * edge;
}
