shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
// One painted layer of the menu's backdrop (a card in the 3D scene, so it has parallax): it can
// drift sideways, sway from a pivot (branches, thorns), light up with the lightning and fade.

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec2 scroll = vec2(0.0);       // UV per second
uniform float repeat_x = 1.0;
uniform float sway = 0.0;              // metres at the far end from the pivot
uniform float sway_speed = 0.7;
uniform vec2 pivot = vec2(0.5, 1.0);   // UV that stays put
uniform vec4 tint : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform float flash_gain = 0.35;
uniform float fade = 1.0;

void vertex() {
	if (sway > 0.0) {
		float k = distance(UV, pivot);
		VERTEX.x += sin(TIME * sway_speed + k * 2.0) * sway * k * k;
		VERTEX.y += cos(TIME * sway_speed * 0.8 + k * 3.0) * sway * 0.3 * k * k;
	}
}

void fragment() {
	vec2 uv = vec2(UV.x * repeat_x, UV.y) + scroll * TIME;
	vec4 c = texture(tex, uv);
	ALBEDO = c.rgb * tint.rgb + vec3(0.78, 0.74, 0.9) * flash * flash_gain * c.a;
	ALPHA = c.a * tint.a * fade;
}
