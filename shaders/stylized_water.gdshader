shader_type spatial;
// Zero custom varyings on purpose, so it fits the 16-varying limit on phones.
render_mode unshaded, cull_back;

// ---------- Colors ----------
uniform vec4 shallow_color : source_color = vec4(0.38, 0.88, 0.86, 0.55);
uniform vec4 deep_color : source_color = vec4(0.05, 0.38, 0.62, 0.95);
uniform vec3 sky_color : source_color = vec3(0.75, 0.93, 1.0);
uniform float depth_distance = 3.0;      // how fast shallow turns into deep
uniform float color_steps = 0.0;         // 0 = smooth, 3-5 = hard toon bands

// ---------- Depth ----------
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool use_depth = true;           // turn off if too heavy on the phone

// ---------- Noise (assign a seamless NoiseTexture2D) ----------
uniform sampler2D noise_tex : repeat_enable, filter_linear;

// ---------- Surface lines (caustic look) ----------
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float ripple_scale = 0.08;
uniform vec2 flow_a = vec2(0.02, 0.01);
uniform vec2 flow_b = vec2(-0.015, 0.02);
uniform float line_width = 0.035;
uniform float line_strength = 0.55;

// ---------- Shore foam ----------
uniform vec4 foam_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float foam_distance = 0.6;
uniform float foam_softness = 0.04;
uniform float foam_scale = 0.12;
uniform float foam_speed = 0.03;

// ---------- Sparkle ----------
uniform float sparkle_scale = 0.35;
uniform float sparkle_threshold = 0.82;
uniform float sparkle_strength = 0.9;

// ---------- Fresnel ----------
uniform float fresnel_power = 3.0;
uniform float fresnel_strength = 0.5;

// ---------- Gentle waves ----------
uniform float wave_height = 0.06;
uniform float wave_speed = 0.8;
uniform float wave_frequency = 0.6;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * wave_frequency + TIME * wave_speed)
			+ sin(wp.z * wave_frequency * 1.3 - TIME * wave_speed * 0.8);
	VERTEX.y += w * 0.5 * wave_height;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// --- Water depth behind the surface ---
	float water_depth = 100.0;
	if (use_depth) {
		float d = texture(depth_tex, SCREEN_UV).r;
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
		vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		view.xyz /= view.w;
		water_depth = max(-view.z + VERTEX.z, 0.0);
	}

	// --- Depth gradient ---
	float depth_t = 1.0 - exp(-water_depth / max(depth_distance, 0.001));
	if (color_steps > 0.5) {
		depth_t = floor(depth_t * color_steps) / color_steps;
	}
	vec4 base = mix(shallow_color, deep_color, depth_t);

	// --- Surface lines: bright where two scrolling noises are equal ---
	vec2 uv_a = world_pos.xz * ripple_scale + TIME * flow_a;
	vec2 uv_b = world_pos.xz * ripple_scale * 0.7 - TIME * flow_b;
	float na = texture(noise_tex, uv_a).r;
	float nb = texture(noise_tex, uv_b).r;
	float lines = 1.0 - smoothstep(0.0, line_width, abs(na - nb));
	lines *= line_strength * (1.0 - depth_t * 0.6);

	// --- Sparkle ---
	vec2 uv_s = world_pos.xz * sparkle_scale + vec2(TIME * 0.05, -TIME * 0.03);
	float sp = texture(noise_tex, uv_s).r;
	float sparkle = smoothstep(sparkle_threshold, sparkle_threshold + 0.03, sp) * sparkle_strength;

	// --- Fresnel (view and normal are both view space) ---
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);

	// --- Shore foam ---
	float foam = 0.0;
	if (use_depth) {
		float fn = texture(noise_tex, world_pos.xz * foam_scale + TIME * foam_speed).r;
		float edge = foam_distance * (0.4 + fn);
		foam = 1.0 - smoothstep(edge - foam_softness, edge, water_depth);
	}

	// --- Combine ---
	vec3 col = base.rgb;
	col = mix(col, sky_color, fres * fresnel_strength);
	col = mix(col, line_color.rgb, lines);
	col += vec3(sparkle);
	col = mix(col, foam_color.rgb, foam);

	float alpha = mix(base.a, 1.0, max(foam, max(lines * 0.5, sparkle)));
	// Soft fade right where water meets the shore
	if (use_depth) {
		alpha *= smoothstep(0.0, 0.08, water_depth) ;
		alpha = max(alpha, foam * smoothstep(0.0, 0.03, water_depth));
	}

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
