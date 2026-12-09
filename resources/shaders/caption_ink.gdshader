shader_type canvas_item;
// The comic's captions as old rusty tin lettering, on the same coarse pixels as the pictures
// (9/12: "le falta verse más pixelada y rusty, incluso 3D"):
// - the glyphs are sampled on a grid of `cell` screen pixels (no HD letters on a pixel picture);
// - the face is worn cream paint with rust coming through in patches, dithered, chipped;
// - the label's shadow pass (drawn first, offset down-right) becomes the letters' dark rusted
//   side, so they stand out of the picture like cut tin.

uniform float cell = 3.0;                              // screen pixels per pixel
uniform vec3 paint : source_color = vec3(0.92, 0.84, 0.66);
uniform vec3 rust : source_color = vec3(0.62, 0.29, 0.12);
uniform vec3 rust_dark : source_color = vec3(0.32, 0.13, 0.06);
uniform vec3 side : source_color = vec3(0.16, 0.07, 0.04);
uniform float rustiness = 0.45;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	// the glyph, read on the coarse grid
	vec2 step_uv = TEXTURE_PIXEL_SIZE * cell;
	vec2 uv = (floor(UV / step_uv) + 0.5) * step_uv;
	vec4 here = texture(TEXTURE, UV);
	vec4 t = texture(TEXTURE, uv);
	// (COLOR is vertex colour x texture: get the vertex colour back, to know which pass this is)
	vec4 vcol = here.a > 0.003 ? COLOR / max(here, vec4(0.003)) : COLOR;
	float a = step(0.45, t.a) * clamp(vcol.a, 0.0, 1.0);
	if (a <= 0.0) {
		discard;
	}
	vec2 g = floor(FRAGCOORD.xy / cell);                 // one value per big pixel
	float d = bayer4(g);
	bool is_side = dot(vcol.rgb, vec3(0.299, 0.587, 0.114)) < 0.35;
	vec3 col;
	if (is_side) {
		// the cut edge: dark, rusted, a little lighter toward the face
		float n = vnoise(g / 3.0);
		col = mix(side, rust_dark, step(d, n * 0.6));
	} else {
		// the painted face: patches of rust (big, slow noise) and pits (small), dithered
		float patches = vnoise(g / 9.0) * 0.65 + vnoise(g / 3.0) * 0.35;
		float r = smoothstep(0.62, 0.95, patches) * rustiness * 1.6;
		col = paint * (0.9 + 0.12 * vnoise(g / 2.0));
		col = mix(col, rust, step(d, r));
		col = mix(col, rust_dark, step(d, r * r * 0.7));
		// chips: the paint and the tin are both gone, the picture shows through
		if (hash(g) > 0.988 || (r > 0.6 && hash(g + 7.0) > 0.85)) {
			discard;
		}
	}
	COLOR = vec4(col, a);
}
