shader_type spatial;
// Shows the (static) viewport picture on a QuadMesh, like albedo, but can grow to fill the
// whole screen. portal_enter.gd animates `fullscreen` from 0 to 1 when you walk into the quad.
// At 1 the picture covers the screen exactly like the destination camera's view,
// so swapping the player into that camera is invisible.
render_mode unshaded, cull_disabled;

uniform sampler2D portal_tex : source_color, filter_linear, repeat_disable;
uniform float fullscreen : hint_range(0.0, 1.0) = 0.0;
uniform bool flip_y = false;             // flip if the picture appears upside down when fullscreen

void vertex() {
	vec4 p = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (fullscreen > 0.0) {
		vec2 ndc = p.xy / max(p.w, 0.05);
		vec2 screen_corner = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
		if (flip_y) {
			screen_corner.y = -screen_corner.y;
		}
		POSITION = vec4(mix(ndc, screen_corner, fullscreen), 1.0, 1.0);
	} else {
		POSITION = p;
	}
}

void fragment() {
	ALBEDO = texture(portal_tex, SCREEN_UV).rgb;
}
