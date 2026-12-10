shader_type canvas_item;
// Old ledger paper for the menu's panels: the flat colour of the panel, with a fibre grain,
// faint blotches and edges browned by age (darker at the corners). Clean in the middle, where
// the writing is, so it stays legible.

uniform vec2 card_size = vec2(640.0, 480.0);
uniform float grain = 0.05;
uniform float burn = 0.32;
uniform vec4 burn_col : source_color = vec4(0.42, 0.24, 0.1, 1.0);

varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	local = VERTEX;
}

uniform float px = 3.0;          // the paper's grain on a coarse pixel grid, like the scene's

void fragment() {
	vec2 q = floor(local / px) * px;
	vec2 uv = q / card_size;
	// (outside the card: the drop shadow, left as it is)
	float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
	vec3 c = COLOR.rgb;
	// fibres: long thin streaks across, and a fine tooth
	float fib = noise(vec2(q.x * 0.04, q.y * 0.6)) * 0.6 + noise(q * 0.35) * 0.4;
	c *= 1.0 - grain + fib * grain * 1.4;
	// blotches, large and soft
	float blot = noise(q * 0.012 + 3.1) * 0.65 + noise(q * 0.03 + 7.7) * 0.35;
	c = mix(c, c * vec3(0.92, 0.87, 0.78), smoothstep(0.6, 0.9, blot) * 0.4);
	// the edges browned, unevenly
	vec2 e = min(uv, 1.0 - uv);
	float edge = min(e.x * card_size.x, e.y * card_size.y);
	float ragged = edge + (noise(q * 0.05) - 0.5) * 18.0;
	float b = 1.0 - smoothstep(0.0, 46.0, ragged);
	float corner = 1.0 - smoothstep(0.0, 0.2, length(e));
	c = mix(c, burn_col.rgb, clamp(b * burn + corner * burn * 0.6, 0.0, 0.85));
	c = floor(c * 20.0 + 0.5) / 20.0;    // fewer shades, as in the scene
	COLOR = vec4(mix(COLOR.rgb, c, inside), COLOR.a);
}
