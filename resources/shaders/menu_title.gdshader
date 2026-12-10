shader_type canvas_item;

// The game's name over the pit: letters of bone that burn at the foot, eaten by the heat
// (a pixel noise bites their edges), breathing like coals. Works on a Label (the font atlas
// in TEXTURE; the outline comes through as the dark colour).

uniform vec4 bone : source_color = vec4(0.93, 0.85, 0.7, 1.0);
uniform vec4 ember : source_color = vec4(1.0, 0.42, 0.12, 1.0);
uniform vec4 char : source_color = vec4(0.32, 0.06, 0.02, 1.0);
uniform float height = 120.0;     // the label's height in pixels (the gradient runs over it)
uniform float bite = 0.16;        // how much of the letters the heat eats
uniform float px = 3.0;           // size of the noise's pixels

varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float a = tex.a * COLOR.a;
	vec2 cell = floor(local / px);
	float y = clamp(local.y / height, 0.0, 1.0);
	// bone at the top, ember at the foot, charred where it meets the dark
	float heat = smoothstep(0.35, 1.0, y);
	float breathe = 0.85 + 0.15 * sin(TIME * 1.7 + cell.x * 0.05) * sin(TIME * 0.9);
	vec3 col = mix(bone.rgb, ember.rgb * (1.0 + 0.6 * breathe), heat);
	float n = noise(cell * 0.22 + vec2(0.0, TIME * 0.35)) * 0.7 + hash(cell) * 0.3;
	// the outline (the label's dark colour) stays dark; the letter's face gets the fire
	float face = smoothstep(0.25, 0.6, dot(COLOR.rgb, vec3(0.33)));
	col = mix(COLOR.rgb, col, face);
	// the heat bites the letters from below: a charred rim, then holes
	float eat = bite * (0.3 + heat);
	col = mix(col, char.rgb, face * smoothstep(eat + 0.12, eat, n) * 0.85);
	a *= step(eat * 0.55, n);
	COLOR = vec4(col, a);
}
