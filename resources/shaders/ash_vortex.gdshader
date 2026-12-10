shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;
// The whirl of ash that rises out of the funnel, drawn like an anime cloud: hard edges, three
// flat tones and an ink line where it frays; warm at the bottom (the pit) and cold at the top.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float speed = 0.012;      // turns per second
uniform float rise = 0.02;
uniform float twist = 1.6;
uniform float cut = 0.5;          // how much of it is cloud (lower: more)
uniform vec3 ink : source_color = vec3(0.05, 0.04, 0.04);
uniform vec3 dark : source_color = vec3(0.13, 0.1, 0.1);
uniform vec3 mid : source_color = vec3(0.24, 0.19, 0.17);
uniform vec3 lit : source_color = vec3(0.42, 0.33, 0.27);
uniform vec3 pit : source_color = vec3(0.75, 0.25, 0.08);
uniform float flash = 0.0;
uniform float seed = 0.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;              // 0 at the bottom of the pit, 1 up in the sky
	vec2 p = vec2(u * 3.0 + v * twist + TIME * speed + seed, v * 1.6 - TIME * rise);
	float n = texture(noise, p).r * 0.62 + texture(noise, p * vec2(2.0, 2.6) + vec2(seed * 3.1, TIME * 0.01)).r * 0.38;
	float fade = smoothstep(0.0, 0.1, v) * (1.0 - smoothstep(0.72, 1.0, v));
	float c = n * (0.55 + 0.45 * fade);
	if (c < cut) {
		discard;
	}
	vec3 col = c > cut + 0.16 ? lit : (c > cut + 0.07 ? mid : dark);
	if (c < cut + 0.018) {
		col = ink;
	}
	float warm = pow(1.0 - v, 3.0);
	col = mix(col, pit * (c > cut + 0.07 ? 1.0 : 0.55), warm * 0.75);
	col += vec3(0.75, 0.72, 0.85) * flash * (c > cut + 0.07 ? 0.9 : 0.35);
	ALBEDO = col;
}
