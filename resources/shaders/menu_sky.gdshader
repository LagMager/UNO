shader_type sky;
// "Aere senza stelle": no stars, no moon. A dull band of dusk low over the land, smoke above,
// and over the funnel the clouds are dragged into a slow spiral, in flat anime bands.

uniform vec3 top_col : source_color = vec3(0.02, 0.018, 0.02);
uniform vec3 horizon_col : source_color = vec3(0.09, 0.06, 0.05);
uniform vec3 band_col : source_color = vec3(0.38, 0.2, 0.09);
uniform vec3 cloud_dark : source_color = vec3(0.07, 0.055, 0.05);
uniform vec3 cloud_lit : source_color = vec3(0.2, 0.14, 0.11);
uniform vec3 vortex_dir = vec3(0.1, 0.3, -1.0);   // (unused now; kept for the old calls)
// the eye of the spiral on a ceiling of cloud one unit above the eye: (x, z) / height of the
// point over the pit, so the spiral lies flat overhead and foreshortens toward the horizon
uniform vec2 vortex_center = vec2(0.4, -0.35);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float flash = 0.0;
uniform float swirl = 0.02;      // how fast the clouds turn into the spiral over the pit

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_col, top_col, smoothstep(-0.05, 0.55, h));
	col = mix(col, band_col, exp(-abs(h - 0.015) * 24.0) * 0.85);
	// drifting smoke over everything
	vec2 q = d.xz / max(h + 0.25, 0.08);
	float s = texture(noise, q * 0.18 + vec2(TIME * 0.012, 0.0)).r;
	col = mix(col, cloud_dark, step(0.56, s) * smoothstep(-0.02, 0.2, h) * 0.8);
	// the spiral over the pit, lying on a ceiling of cloud high above (seen from below, in
	// perspective: the eye overhead, the turns flattening toward the horizon)
	vec2 onc = d.xz / max(h, 0.02);
	vec2 rel = onc - vortex_center;
	float ad = length(rel);
	float a = atan(rel.y, rel.x);
	float sp = a / 6.2831853 + log(ad + 0.04) * 0.6 - TIME * swirl;
	float n = texture(noise, vec2(sp * 3.0, ad * 1.4)).r * 0.7 + texture(noise, vec2(sp * 7.0, ad * 3.0 + 0.3)).r * 0.3;
	float mask = smoothstep(3.2, 0.3, ad) * smoothstep(0.02, 0.14, h);
	float band = n * mask;
	if (band > 0.36) {
		col = mix(col, cloud_dark, 0.85);
	}
	if (band > 0.47) {
		col = cloud_lit;
	}
	if (band > 0.36 && band < 0.375) {
		col = vec3(0.03, 0.025, 0.025);     // the ink at the edge of a band
	}
	// a little of the pit's red at the eye of the spiral
	col += vec3(0.4, 0.1, 0.03) * smoothstep(0.6, 0.0, ad) * 0.5;
	col += vec3(0.6, 0.58, 0.7) * flash * mask * (band > 0.36 ? 0.55 : 0.15);
	COLOR = col;
}
