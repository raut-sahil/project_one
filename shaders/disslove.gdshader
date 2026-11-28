shader_type canvas_item;

uniform sampler2D old_view : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float noise_scale = 1.5;
uniform float edge_width = 0.08;
uniform float bottom_up_bias : hint_range(0.0, 1.0) = 0.35;   // 0 = pure noise, 1 = straight sweep
uniform vec3 edge_color_a : source_color = vec3(1.0, 0.3, 0.7);   // pink
uniform vec3 edge_color_b : source_color = vec3(0.3, 0.6, 1.0);   // blue

void fragment() {
	vec4 old = texture(old_view, UV);
	float n = texture(noise_tex, UV * noise_scale).r;
	float t = mix(n, 1.0 - UV.y, bottom_up_bias);   // dissolve order per pixel

	float p = progress * (1.0 + edge_width * 2.0) - edge_width;
	float d = t - p;

	if (d < 0.0) {
		COLOR = vec4(0.0);   // already dissolved
	} else if (d < edge_width) {
		float e = d / edge_width;   // 0 at the burn front, 1 at the intact image
		vec3 glow = mix(edge_color_a, edge_color_b, n);
		vec3 c = mix(vec3(1.0), glow, smoothstep(0.0, 0.5, e));   // white-hot core
		COLOR = vec4(mix(c, old.rgb, e * e), 1.0);
	} else {
		COLOR = vec4(old.rgb, 1.0);
	}
}