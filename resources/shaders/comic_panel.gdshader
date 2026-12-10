shader_type canvas_item;
// The comic's panels, printed cheap and handled a lot: a coarse pixel grid, a fine ordered
// dither into fewer shades, the red and blue plates out of register, paper grain; and the mess:
// the line "boils" (the drawing wobbles a hair a few times a second, as if redrawn by hand each
// frame), the ink bleeds into the paper (the dark spreads a little), and the page has stains,
// a dirty thumb-worn edge and a few scratches.

uniform float px = 2.0;              // one pixel of the grid, in screen pixels
uniform float levels = 20.0;
uniform float dither_amount = 0.35;
uniform float misreg = 1.4;          // the plates' offset, in grid pixels
uniform float grain = 0.06;
uniform float boil = 1.3;            // how far the drawing wobbles, in grid pixels
uniform float boil_fps = 6.0;
uniform float bleed = 0.55;          // 0: clean ink, 1: the dark spreads a full grid pixel
uniform float stains = 0.22;
uniform float edge_dirt = 0.35;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 duv = vec2(abs(dFdx(UV.x)), abs(dFdy(UV.y))) * px;
	duv = max(duv, vec2(1e-6));
	vec2 cell = floor(UV / duv);
	vec2 uv = (cell + 0.5) * duv;
	// the boil: a slow, blotchy displacement that jumps to a new shape a few times a second
	float step_t = floor(TIME * boil_fps);
	vec2 q = cell / 22.0 + step_t * 17.31;
	vec2 wob = vec2(vnoise(q), vnoise(q + 41.7)) - 0.5;
	uv += wob * duv * boil * 2.0;
	vec3 c;
	c.r = texture(TEXTURE, uv + vec2(duv.x * misreg, 0.0)).r;
	c.g = texture(TEXTURE, uv).g;
	c.b = texture(TEXTURE, uv - vec2(0.0, duv.y * misreg)).b;
	// ink bleed: the darkest of the neighbours seeps in
	vec3 m = c;
	m = min(m, texture(TEXTURE, uv + vec2(duv.x, 0.0)).rgb);
	m = min(m, texture(TEXTURE, uv - vec2(duv.x, 0.0)).rgb);
	m = min(m, texture(TEXTURE, uv + vec2(0.0, duv.y)).rgb);
	m = min(m, texture(TEXTURE, uv - vec2(0.0, duv.y)).rgb);
	float seep = bleed * vnoise(cell / 9.0 + 3.3);
	c = mix(c, m, seep);
	// stains: big soft blotches of tea-coloured dirt
	float st = smoothstep(0.55, 0.9, vnoise(UV * 5.0 + 7.1)) * stains;
	c = mix(c, c * vec3(0.78, 0.62, 0.45), st);
	// the edge, worn by thumbs: darker and blotchy
	vec2 e = min(UV, 1.0 - UV);
	float edge = 1.0 - smoothstep(0.0, 0.06 + 0.05 * vnoise(UV * 18.0), min(e.x, e.y));
	c *= 1.0 - edge * edge_dirt;
	// a few long scratches (white, thin, vertical-ish)
	float sx = UV.x * 60.0 + sin(UV.y * 9.0) * 0.6;
	float scr = step(0.985, hash(vec2(floor(sx), 3.0))) * step(abs(fract(sx) - 0.5), 0.06) * step(0.4, vnoise(vec2(floor(sx), UV.y * 6.0)));
	c = mix(c, vec3(0.9, 0.86, 0.78), scr * 0.35);
	float n = hash(cell + step_t);
	c += (n - 0.5) * grain;
	ivec2 p = ivec2(mod(cell, 4.0));
	float t = (BAYER[p.y * 4 + p.x] + 0.5) / 16.0 - 0.5;
	c = floor(c * levels + 0.5 + t * dither_amount) / levels;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0) * COLOR;
}
