shader_type canvas_item;
// Dirty, hand-made lettering for the comic's captions (no pixel grid): the letter edges waver
// a little like a brush that dragged, the paint is uneven (lighter and darker blotches), bits
// of it are worn off, and there are a few specks of dirt. Read in screen space so the wear does
// not stretch with the glyphs.

uniform float waver = 0.9;      // px the edges are pushed about
uniform float wear = 0.6;       // how much paint is missing in the worn patches
uniform float blotch = 0.34;    // how uneven the paint is

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 sp = FRAGCOORD.xy;
	// the wavering edge: sample the glyph a hair off, by a slow noise
	vec2 px = vec2(abs(dFdx(UV.x)), abs(dFdy(UV.y)));
	vec2 off = (vec2(vnoise(sp / 7.0), vnoise(sp / 7.0 + 31.0)) - 0.5) * 2.0 * waver * px;
	vec4 here = texture(TEXTURE, UV);
	vec4 t = texture(TEXTURE, UV + off);
	// COLOR comes in as vertex colour x texture: the vertex colour back, the new texture on it
	vec4 vcol = here.a > 0.003 ? COLOR / max(here, vec4(0.003)) : COLOR;
	vec4 c = clamp(vcol, 0.0, 1.0) * t;
	// uneven paint: lighter and darker blotches
	float bl = vnoise(sp / 18.0) * 0.7 + vnoise(sp / 5.0) * 0.3;
	c.rgb *= 1.0 + (bl - 0.5) * 2.0 * blotch;
	// worn patches and dry-brush streaks (horizontal-ish), and dirt specks
	float worn = smoothstep(0.62, 0.9, vnoise(vec2(sp.x / 9.0, sp.y / 3.0)));
	c.a *= 1.0 - wear * worn;
	c.a *= 1.0 - 0.6 * step(0.985, hash(floor(sp / 2.0)));
	COLOR = c;
}
