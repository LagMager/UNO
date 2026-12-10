shader_type spatial;
render_mode diffuse_toon, specular_toon;
// The Acheron: black, slow water that goes round the funnel, with pale threads of current.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 water : source_color = vec3(0.03, 0.045, 0.05);
uniform vec3 thread : source_color = vec3(0.3, 0.36, 0.38);
uniform vec2 center = vec2(18.0, -80.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d = wpos.xz - center;
	float a = atan(d.y, d.x);
	float r = length(d);
	vec2 p = vec2(a * 9.0 - TIME * 0.03, r * 0.35);
	float n = texture(noise, p * 0.25).r;
	float t = smoothstep(0.62, 0.66, n) * (1.0 - smoothstep(0.66, 0.72, n));
	ALBEDO = water + thread * t * 0.6;
	ROUGHNESS = 0.25;
	SPECULAR = 0.6;
	EMISSION = thread * t * 0.08;
}
