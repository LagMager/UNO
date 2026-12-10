shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
// A drawn fire, like a painted cel: long torn tongues leaning with the heat, flat bands of
// color with hard edges (no soft blends), a dark ink rim round the outside, chunky pixels,
// and it moves on "drawn frames" (a few per second), so it boils like hand animation.
// The quad always turns to the camera around its vertical axis.

uniform vec4 ink : source_color = vec4(0.09, 0.035, 0.03, 1.0);
uniform vec4 maroon : source_color = vec4(0.3, 0.07, 0.05, 1.0);
uniform vec4 rust : source_color = vec4(0.56, 0.17, 0.08, 1.0);
uniform vec4 orange : source_color = vec4(0.82, 0.36, 0.12, 1.0);
uniform vec4 lick : source_color = vec4(0.95, 0.66, 0.3, 1.0);
uniform float intensity = 1.0;     // driven by the script: the fire breathes and flares
uniform float speed = 1.0;         // how fast the tongues rise
uniform float push = 0.0;          // meters toward the camera
uniform float phase = 0.0;         // time and noise offset, so two layers never match
uniform float fps = 9.0;           // drawn frames per second
uniform float lean = 0.18;         // the tongues lean this way as they go up
uniform vec2 pixels = vec2(160.0, 220.0);   // (fine: the screen's own pixelation is enough)

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)) * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[3].z += push;     // view space: +z is toward the camera
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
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
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// the heat at a point: a column narrowing upward, cut into long vertical tongues
float heat_at(vec2 p, float t) {
	vec2 q = vec2(p.x - p.y * lean, p.y);
	float width = 0.42 * pow(max(1.0 - p.y, 0.0), 0.55) + 0.03;
	float shape = 1.0 - abs(q.x) / width;
	// noise stretched tall: streaks, not blobs
	float tongues = fbm(vec2(q.x * 7.0 + phase * 7.0, q.y * 1.3 - t * 1.9));
	float tear = vnoise(vec2(q.x * 15.0 - phase * 3.0, q.y * 2.6 - t * 3.1));
	float h = shape * (1.1 - p.y * 0.55) + (tongues - 0.5) * 1.1 + (tear - 0.5) * 0.35;
	h *= 0.75 + 0.3 * intensity;
	return h - smoothstep(0.6, 1.0, p.y) * 0.6;
}

void fragment() {
	// drawn frames: time moves in steps, and each frame is a fresh drawing of the same fire
	float frame = floor(TIME * fps + phase * 37.0);
	float t = frame / fps * speed + hash(vec2(frame, phase)) * 0.06;
	vec2 uv = (floor(UV * pixels) + 0.5) / pixels;     // chunky
	vec2 p = vec2(uv.x - 0.5, 1.0 - uv.y);
	float h = heat_at(p, t);
	if (h < 0.16) {
		discard;
	}
	// flat bands, hard edges: ink rim, maroon, rust, orange, and a few bright licks low down
	vec3 c = ink.rgb;
	if (h > 0.24) { c = maroon.rgb; }
	if (h > 0.4) { c = rust.rgb; }
	if (h > 0.62) { c = orange.rgb; }
	if (h > 0.9 && p.y < 0.45) { c = lick.rgb; }
	ALBEDO = c * (0.8 + 0.25 * intensity);
}
