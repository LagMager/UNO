shader_type canvas_item;

// Everything drawn under it (the duel's 2D: the soul bar, the card in play, the log, captions)
// is resampled in blocks of `px` screen pixels: the same chunky pixels as the 3D, so almost
// nothing on the table is crisp.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float px = 2.0;

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 cell = (floor(SCREEN_UV * res / px) + 0.5) * px / res;
	COLOR = vec4(texture(screen_tex, cell).rgb, 1.0);
}
