shader_type canvas_item;
// Laid over the menu's page: what is under it, half read back on a coarse pixel grid with a
// light ordered dither, so the page shares the scene's chunky finish but the writing still reads.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float px = 2.0;          // the size of one pixel, in screen pixels
uniform float levels = 32.0;
uniform float dither_amount = 0.25;
uniform float amount = 0.5;      // 0: crisp, 1: all pixels

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec3 crisp = texture(screen, SCREEN_UV).rgb;
	vec2 cell = floor(FRAGCOORD.xy / px);
	vec3 c = texture(screen, (cell + 0.5) * px * SCREEN_PIXEL_SIZE).rgb;
	ivec2 p = ivec2(cell);
	float t = (BAYER[(p.y % 4) * 4 + (p.x % 4)] + 0.5) / 16.0 - 0.5;
	c = floor(c * levels + 0.5 + t * dither_amount) / levels;
	COLOR = vec4(mix(crisp, c, amount), 1.0);
}
