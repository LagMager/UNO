shader_type canvas_item;
// The signpost's words (drawn sharp, at full resolution, over the 3D) made to look burnt into the
// wood, not printed on it: the letters a dark scorched brown with the grain showing through, a
// light worn bevel along their lower edge and a shadow along the upper one (cut in), their edges
// eaten a little, a dither and a grain like the rest of the menu.
// What the label draws tells what it is: its fill is cream (or grey when the option is off), its
// outline dark, and on hover the outline goes ember: that becomes a glow in the cut.

uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec3 burnt : source_color = vec3(0.07, 0.035, 0.018);
uniform vec3 bevel : source_color = vec3(0.62, 0.44, 0.27);
uniform vec3 ember : source_color = vec3(1.0, 0.42, 0.12);
uniform float levels = 8.0;
uniform float grain = 0.16;

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}

void fragment() {
	// on the menu's own pixel grid (the 3D is drawn at half size): no HD letters on a pixel picture
	vec2 cell = TEXTURE_PIXEL_SIZE * 2.0;
	vec2 uv = (floor(UV / cell) + 0.5) * cell;
	vec4 t = texture(TEXTURE, uv);
	if (t.a < 0.02) {
		discard;
	}
	float lum = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	// (the ember outline on hover first: it is bright too, and would pass for the fill)
	bool hot = t.r > 0.55 && t.b < 0.3 && t.r - t.b > 0.4;
	bool is_fill = !hot && lum > 0.22;
	bool off = is_fill && lum < 0.5;                       // the greyed option
	vec2 px = TEXTURE_PIXEL_SIZE;
	// the cut: where the letter is, lit from above: shadow just under its upper edge, a pale
	// worn bevel along its lower edge
	vec4 ta = texture(TEXTURE, uv - vec2(0.0, px.y * 2.0));
	vec4 tb = texture(TEXTURE, uv + vec2(0.0, px.y * 2.0));
	float above = ta.a * step(0.22, dot(ta.rgb, vec3(0.299, 0.587, 0.114)));
	float below = tb.a * step(0.22, dot(tb.rgb, vec3(0.299, 0.587, 0.114)));
	float grain_n = texture(noise, FRAGCOORD.xy * vec2(0.004, 0.03)).r;   // long wood grain
	vec3 col;
	float a = t.a;
	if (is_fill) {
		col = burnt * (0.75 + 0.5 * grain_n);
		col = mix(col, col * 0.55, (1.0 - above) * 0.6);
		col = mix(col, bevel * (0.9 + 0.3 * grain_n), (1.0 - below) * 0.75);
		if (off) {
			col = mix(col, bevel * 0.55, 0.45);
			a *= 0.75;
		}
		// pointed at: the menu warms the word (cream -> a warmer tint); in the cut that is an
		// ember glowing in the burnt wood
		float heat = smoothstep(0.31, 0.44, t.r - t.b);
		col = mix(col, ember * (0.85 + 0.25 * sin(TIME * 7.0)), heat * 0.85);
	} else if (hot) {
		col = ember * 1.1;
	} else {
		// the outline: a faint scorch round the cut
		col = burnt * 0.8;
		a *= 0.6;
	}
	vec2 p2 = floor(FRAGCOORD.xy / 2.0);
	col = floor(col * levels + bayer4(p2)) / levels;
	col *= 1.0 + (texture(noise, FRAGCOORD.xy / 3.0).r - 0.5) * grain;
	// worn: specks of the wood come through the burn
	float wear = step(0.78, texture(noise, FRAGCOORD.xy / 9.0).r);
	a *= 1.0 - wear * 0.6;
	COLOR = vec4(col, a);
}
