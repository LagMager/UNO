shader_type spatial;
// A thick ink line around a character, like a drawing: the model pushed out along its normals
// with its front faces hidden, but the push is measured on screen (in pixels), so the line is
// as thick on a rig in centimetres as on one in metres, near or far.
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 color : source_color = vec4(0.05, 0.035, 0.03, 1.0);
uniform float width = 2.5;     // pixels of the 3D render

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 n_clip = normalize((PROJECTION_MATRIX * vec4(n_view, 0.0)).xy + vec2(1e-6));
	clip.xy += n_clip * width * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = color.rgb;
}
