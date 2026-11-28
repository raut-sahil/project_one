shader_type spatial;
// Shows the portal SubViewport in SCREEN space, so the quad acts like a window
// into the other world instead of a flat picture glued to the mesh UVs.
render_mode unshaded, cull_back, shadows_disabled;

// Assign a ViewportTexture that points at the portal's SubViewport.
uniform sampler2D portal_tex : source_color, filter_linear, repeat_disable;
uniform bool use_screen_uv = true;

void fragment() {
	vec2 uv = use_screen_uv ? SCREEN_UV : UV;
	ALBEDO = texture(portal_tex, uv).rgb;
}
