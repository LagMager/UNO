shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
// Smoke drawn like the fire (toon_flame.gdshader): each particle is a puff of a few round
// lobes, two flat tones (lit above, shade below) with an ink rim, no soft edges. As it ages
// (the particle colour's alpha going 1 -> 0) the noise eats it from the edges until it is gone.
// Use it on the quads of a CPUParticles3D; the quad turns to the camera here.

uniform vec4 lit : source_color = vec4(0.8, 0.76, 0.72, 1.0);
uniform vec4 shade : source_color = vec4(0.45, 0.42, 0.45, 1.0);
uniform vec4 ink : source_color = vec4(0.09, 0.06, 0.06, 1.0);
uniform float rim = 0.09;

varying float life;
varying float seed;

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * s.x, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * s.y, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * s.z, 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	life = COLOR.a;
	seed = fract(float(INSTANCE_ID) * 0.6180339);
}

float hash(vec2 p) {
	p = fract(p * vec2(233.34, 851.73));
	p += dot(p, p + 23.45);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	// three lobes, placed by the particle's seed
	float a = seed * 6.283;
	vec2 c1 = vec2(cos(a), sin(a)) * 0.28;
	vec2 c2 = vec2(cos(a + 2.2), sin(a + 2.2)) * 0.3;
	vec2 c3 = vec2(cos(a + 4.1), sin(a + 4.1)) * 0.22;
	float d = min(min(length(p - c1) / 0.55, length(p - c2) / 0.5), length(p - c3) / 0.48);
	float n = vnoise(p * 3.0 + vec2(seed * 17.0, TIME * 0.4));
	float body = 1.0 - d + (n - 0.5) * 0.35;
	float cut = mix(0.0, 0.75, 1.0 - life);      // it thins out, then breaks up, as it ages
	if (body < cut) {
		discard;
	}
	// light from above: the lower edge of each lobe in shade
	float up = dot(normalize(p - c1 * 0.5 + 0.0001), vec2(0.35, 0.94));
	vec3 col = mix(shade.rgb, lit.rgb, step(0.05, up + (n - 0.5) * 0.4));
	col = mix(col, ink.rgb, step(body, cut + rim));
	ALBEDO = col;
}
