shader_type canvas_item;
// The comic's captions as cut, low-poly letters (9/12: "se ven pixeladas, no low poly"): crisp
// glyphs, no pixel grid, shaded in a few flat tones like the game's flat-shaded models:
// - the face: one flat cream tone;
// - a bevel round its edges: lit on the top-left, in shade on the bottom-right (hard steps,
//   no gradient: facets);
// - the label's shadow pass (drawn first, offset down-right) becomes the letters' extruded
//   side, one dark flat tone, so they stand out of the picture like cut blocks.

uniform float bevel = 2.0;                             // bevel width, in the glyph's texels
uniform vec3 face : source_color = vec3(0.9, 0.83, 0.68);
uniform vec3 lit : source_color = vec3(1.0, 0.95, 0.84);
uniform vec3 shade : source_color = vec3(0.62, 0.5, 0.36);
uniform vec3 side : source_color = vec3(0.17, 0.09, 0.05);

void fragment() {
	vec4 here = texture(TEXTURE, UV);
	// (COLOR is vertex colour x texture: get the vertex colour back, to know which pass this is)
	vec4 vcol = here.a > 0.003 ? COLOR / max(here, vec4(0.003)) : COLOR;
	float a = smoothstep(0.35, 0.6, here.a) * clamp(vcol.a, 0.0, 1.0);
	if (a <= 0.0) {
		discard;
	}
	bool is_side = dot(vcol.rgb, vec3(0.299, 0.587, 0.114)) < 0.35;
	vec3 col;
	if (is_side) {
		col = side;
	} else {
		vec2 o = TEXTURE_PIXEL_SIZE * bevel;
		float up = texture(TEXTURE, UV + vec2(-o.x * 0.7, -o.y)).a;
		float dn = texture(TEXTURE, UV + vec2(o.x * 0.7, o.y)).a;
		col = face;
		if (dn < 0.5) {
			col = shade;          // the bevel turned away from the light
		} else if (up < 0.5) {
			col = lit;            // the bevel catching it
		}
	}
	COLOR = vec4(col, a);
}
