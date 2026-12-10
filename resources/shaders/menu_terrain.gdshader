shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// The ground outside the Cantina and the funnel of Hell: dirt on the flats, rock on the
// slopes (triplanar, so the cliffs don't stretch), darker the deeper it goes, and a dull red
// from the bottom of the pit that you only half see.

uniform sampler2D dirt_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float dirt_scale = 0.18;
uniform float rock_scale = 0.05;
uniform vec3 dirt_tint : source_color = vec3(0.62, 0.5, 0.4);
uniform vec3 rock_tint : source_color = vec3(0.55, 0.5, 0.47);
uniform vec3 deep_glow : source_color = vec3(0.55, 0.12, 0.04);
uniform float flash = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri(sampler2D t, vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return texture(t, p.zy * s).rgb * w.x + texture(t, p.xz * s).rgb * w.y + texture(t, p.xy * s).rgb * w.z;
}

void fragment() {
	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);
	vec3 dirt = texture(dirt_tex, wpos.xz * dirt_scale).rgb * dirt_tint;
	vec3 rock = tri(rock_tex, wpos, wnrm, rock_scale) * rock_tint;
	float r = smoothstep(0.28, 0.5, slope);
	vec3 col = mix(dirt, rock, r);
	// deeper is darker (the light never gets down there)
	float deep = smoothstep(-12.0, -75.0, wpos.y);
	col *= mix(1.0, 0.32, deep);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	float pulse = 0.8 + 0.2 * sin(TIME * 0.7 + wpos.x * 0.05);
	EMISSION = deep_glow * pow(smoothstep(-40.0, -95.0, wpos.y), 1.5) * 1.6 * pulse + vec3(0.55, 0.5, 0.62) * flash * 0.12 * (1.0 - deep * 0.5);
}
