shader_type spatial;
// pixel-art light: a few bands of light, dithered between them (light() below), and the
// edges of his shapes going darker, so he has volume (the clean texture has no baked shading)
render_mode specular_disabled;
// The Devil in the duel: a clean texture (colour averaged and smoothed over the mesh, baked in
// diablo_v2_duelo.blend) read on a coarse grid, toon lit, and the shadow of his hat over his
// face: a gradient in a few steps, dithered between them, deepest on the face and fading down
// his neck onto the collar.
// The mask is painted on the model in Blender (colour attribute "mask"):
//   red   = his mouth (the grin's band); inside it, whatever is light in the ORIGINAL
//           texture (teeth_tex) is a tooth
//   green = how deep in the shadow that spot is (a smooth gradient)
//   blue  = outside the mouth: his hat (out of the shadow and lifted, so it reads in the dark);
//           inside the mouth (red): its lower half, which drops while he talks
// `talk` (0..1 a syllable at a time) can part his teeth (jaw_drop) and brighten them (talk_glow);
// both are 0: his grin keeps still while he speaks.

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap;
uniform sampler2D teeth_tex : source_color, filter_linear_mipmap;
uniform sampler2D grime_tex : filter_nearest, repeat_enable;   // the same grain as the other rivals' clothes
uniform float grime = 0.22;
uniform sampler2D fabric_tex : filter_nearest, repeat_enable;  // the weave of his coat
uniform float fabric = 0.6;
uniform float coat_dark = 0.68;     // the pale coat, darker: richer, and its weave reads
uniform float detail = 0.12;        // how much of the original texture's folds and wear comes back
uniform vec3 tint = vec3(0.82, 0.78, 0.76);
uniform float texels = 1024.0;      // the texture's own grid (a coarser one read across the edges of its
                                    // small pieces and made blotches; the half-res render makes the pixels)
uniform float levels = 6.0;
uniform float light_bands = 3.0;    // steps of the light on him
uniform float rim_dark = 0.55;      // what is left of the colour at the edges of his shapes
uniform float hatch_dark = 0.42;    // ink hatching in his shadows (like the comic panels): what is left under a line
uniform float hatch_step = 4.0;     // pixels of the 3D render between hatch lines
uniform float hell = 0.0;           // the lamp gone to sulphur: his grin goes red-hot (0..1)
uniform float dot_step = 5.0;       // halftone dots (comic print) in the half-shade, pixels apart         // steps of the shadow's gradient, dithered between them (pixel art)
uniform float darkness = 0.05;      // what is left of the colour at the deepest of the shadow
uniform float teeth_glow = 0.6;
uniform float hat_lift = 0.6;       // the hat: this much brighter, plus a faint glow of its own
uniform float tooth_width = 0.022;  // metres: the gaps between his teeth, across the grin
uniform float talk = 0.0;           // 0 quiet .. 1 on a syllable
uniform float talk_glow = 0.0;      // extra glow on a syllable
uniform float jaw_drop = 0.0;       // metres: the lower teeth, fully open

varying vec3 world_pos;
varying vec2 origin_px;   // where he stands on screen: the hatching moves with him
varying float jaw_v;   // 0 upper teeth .. 1 lower teeth: in between is the seam that opens

void vertex() {
	float jaw = COLOR.b * step(0.5, COLOR.r);
	jaw_v = jaw;
	vec3 down = (inverse(MODEL_MATRIX) * vec4(0.0, -1.0, 0.0, 0.0)).xyz;
	VERTEX += down * jaw * talk * jaw_drop;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 o = PROJECTION_MATRIX * VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	origin_px = vec2(o.x / o.w * 0.5 + 0.5, 0.5 - o.y / o.w * 0.5) * VIEWPORT_SIZE;
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	vec2 uv_px = (floor(UV * texels) + 0.5) / texels;
	vec3 c = texture(albedo_tex, uv_px).rgb;
	// some of the original texture's folds and wear (softened one mip, so its specks stay away)
	c = mix(c, textureLod(teeth_tex, uv_px, 1.0).rgb, detail) * tint;
	// a coarse grain over him, read on the same chunky grid (pixel look; no blotches)
	c *= 1.0 + grime * (texture(grime_tex, floor(UV * texels * 0.5) / (texels * 0.5) * 30.0).r - 0.5);
	// the pale cloth (the coat) darker, the dark things (hat band, gloves, boots) as they are
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c *= mix(1.0, coat_dark, smoothstep(0.2, 0.45, lum) * (1.0 - step(0.5, COLOR.r)));
	// cloth: a woven grain on the coat and hat (not on the teeth), on the chunky grid too
	vec2 uv_f = floor(UV * texels) / texels;
	c *= 1.0 + fabric * (texture(fabric_tex, uv_f * 40.0).r - 0.5) * (1.0 - step(0.5, COLOR.r));
	float mouth = smoothstep(0.35, 0.65, COLOR.r);
	// the teeth: the original texture, blurred (two mips up) so its dark specks
	// vanish, and a soft threshold so the edge of the grin is clean, not ragged
	// (linear colour: the teeth are ~0.45, the dark of the mouth ~0.05)
	// (a softer edge: one more mip of blur, a wider threshold, and a slight hand-drawn waver
	// along it, so it is neither the jagged staircase nor a perfect vector curve)
	vec2 waver = vec2(sin(UV.y * 140.0 + UV.x * 37.0), cos(UV.x * 120.0)) * 0.0016;
	float lit = dot(textureLod(teeth_tex, UV + waver, 2.6).rgb, vec3(0.299, 0.587, 0.114));
	float teeth = mouth * smoothstep(0.08, 0.21, lit);
	// the strip between the upper and lower teeth (the faces the jaw stretches open): there
	// the texture's own dark line between the rows is kept, sharp (not blurred away), so when
	// the jaw drops it opens into dark mouth
	float strip = step(0.04, jaw_v) * step(jaw_v, 0.96);
	float sharp = smoothstep(0.1, 0.18, dot(texture(teeth_tex, UV).rgb, vec3(0.299, 0.587, 0.114)));
	teeth = mix(teeth, mouth * min(sharp, smoothstep(0.1, 0.18, lit)), strip);
	// the shadow: a smooth gradient, the mouth's band as deep as the face around it
	float depth = max(COLOR.g, mouth) * (1.0 - teeth);
	// a gradient in steps, ordered-dithered between them (in the 3D's own pixels)
	float shade = smoothstep(0.0, 1.0, depth);
	shade = clamp(floor(shade * levels + bayer4(FRAGCOORD.xy)) / levels, 0.0, 1.0);
	ALBEDO = c * mix(1.0, darkness, shade);
	float hat = COLOR.b * (1.0 - step(0.5, COLOR.r));
	ALBEDO *= 1.0 + hat_lift * hat;
	// a thin gap between teeth, so they read one by one
	float gap = step(fract(world_pos.x / tooth_width), 0.1);
	// (old, tobacco-stained bone: the yellow of his coat, not a toothpaste white)
	vec3 tooth = mix(vec3(0.84, 0.7, 0.45), vec3(0.1, 0.07, 0.06), gap);
	ALBEDO = mix(ALBEDO, tooth, teeth);
	// the sulphur: the grin goes red-hot (a hot orange, brighter); the gaps stay dark (a deep
	// coal red), so the teeth still read one by one in the red light
	ALBEDO = mix(ALBEDO, mix(vec3(0.95, 0.22, 0.05), vec3(0.16, 0.02, 0.01), gap), teeth * hell);
	EMISSION = mix(vec3(0.9, 0.7, 0.38), vec3(1.0, 0.18, 0.03) * 1.4, hell) * (teeth_glow + talk_glow * talk) * teeth * (1.0 - gap);
	EMISSION += c * 0.18 * hat;
	// volume: the edges of his shapes (where they turn away from the eye) go darker, in steps
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = 1.0 - smoothstep(0.05, 0.7, facing);
	edge = floor(edge * 3.0 + bayer4(FRAGCOORD.xy)) / 3.0;
	ALBEDO *= mix(1.0, rim_dark, clamp(edge, 0.0, 1.0) * (1.0 - teeth));
	// ink hatching, like the panels: single diagonal lines in the half-shade, crossed lines in
	// the deep shade. How dark a spot is: turned away from the lamp overhead and the light in
	// front, and how dark the baked shading (the folds' occlusion) already makes it
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float key = clamp(dot(n_world, normalize(vec3(0.15, 0.85, 0.5))), 0.0, 1.0);
	float dim = clamp((0.6 - key) * 1.6, 0.0, 1.0) + clamp((0.32 - lum) * 2.0, 0.0, 0.6);
	vec2 hp = FRAGCOORD.xy - origin_px;
	float l1 = step(fract((hp.x + hp.y) / hatch_step), 1.0 / hatch_step);
	float l2 = step(fract((hp.x - hp.y) / hatch_step), 1.0 / hatch_step);
	float hatch = max(l1 * step(0.38, dim), l2 * step(0.72, dim)) * (1.0 - teeth) * (1.0 - shade);
	ALBEDO *= mix(1.0, hatch_dark, hatch);
	// ink lines along the folds, like the panels' pen work: where the baked shading of the coat
	// crosses into its darker creases (a narrow band of brightness), a dark stroke
	float crease = (1.0 - smoothstep(0.0, 0.022, abs(lum - 0.2))) * (1.0 - step(0.5, COLOR.r)) * (1.0 - shade);
	ALBEDO = mix(ALBEDO, vec3(0.05, 0.035, 0.03), crease * 0.75);
	// halftone dots, like old comic print, in the half-shade (where the hatching hasn't begun)
	vec2 dp = hp / dot_step;
	vec2 cell = fract(dp + vec2(0.5 * mod(floor(dp.y), 2.0), 0.0)) - 0.5;
	float half_shade = smoothstep(0.12, 0.38, dim) * (1.0 - step(0.38, dim));
	float dots = step(length(cell), 0.22 + 0.18 * half_shade) * step(0.12, dim) * (1.0 - step(0.38, dim));
	ALBEDO *= mix(1.0, 0.62, dots * (1.0 - teeth) * (1.0 - shade));
	// the hat: worn felt, ink specks and scratches on it (and a darker crease line where it bends)
	float speck = step(0.8, texture(grime_tex, UV * 22.0).r) * hat;
	ALBEDO = mix(ALBEDO, vec3(0.06, 0.045, 0.035), speck * 0.7);
	ROUGHNESS = 1.0;
}

void light() {
	// banded light, dithered from one band to the next (pixel art); the side turned away
	// still gets a little of it, so his shadows are never a flat black
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float band = clamp(floor(ndl * light_bands + bayer4(FRAGCOORD.xy)) / light_bands, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(0.12, 1.0, band) / PI;
}
