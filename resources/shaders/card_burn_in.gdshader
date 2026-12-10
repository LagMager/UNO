shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;
// A card burning INTO existence (the Devil's conjured Wild): the paper appears from a few
// points outward, the growing edge glowing ember with a charred rim, until it is whole.

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float progress = 0.0;      // 0 nothing .. 1 the whole card
uniform vec2 seed = vec2(3.1, 7.7);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + 1.3;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// where the paper is: the middle first, the corners last, ragged by noise
	float d = length((UV - 0.5) * vec2(1.0, 1.4)) * 0.9 + fbm(UV * 6.0 + seed) * 0.55;
	float edge = progress * 1.35 - d;
	if (edge < 0.0) {
		discard;
	}
	vec3 c = texture(tex, UV).rgb;
	float ember = 1.0 - smoothstep(0.0, 0.05, edge);
	float char_ = 1.0 - smoothstep(0.04, 0.12, edge);
	c = mix(c, vec3(0.08, 0.04, 0.03), char_ * (1.0 - ember) * step(progress, 0.999));
	ALBEDO = c;
	EMISSION = vec3(1.0, 0.42, 0.08) * 4.0 * ember * step(progress, 0.999);
}
