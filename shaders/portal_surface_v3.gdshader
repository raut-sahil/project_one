shader_type spatial;
// Window into the other world: samples the portal SubViewport in screen space.
// No vertex() function, nothing that can make the quad disappear.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D portal_tex : source_color, filter_linear, repeat_disable;

void fragment() {
	ALBEDO = texture(portal_tex, SCREEN_UV).rgb;
}
