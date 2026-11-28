shader_type spatial;
// Zero custom varyings so it fits the phone's varying limit.
render_mode unshaded, cull_back;

// ---------- Depth colors (shore -> turquoise -> deep blue) ----------
uniform vec3 shore_color : source_color = vec3(0.80, 0.95, 0.80);
uniform vec3 shallow_color : source_color = vec3(0.25, 0.85, 0.82);
uniform vec3 deep_color : source_color = vec3(0.04, 0.32, 0.62);
uniform float shore_width = 0.8;
uniform float depth_distance = 3.0;
uniform float color_steps = 4.0;
uniform float step_softness = 0.25;
uniform float shore_opacity = 0.45;
uniform float shallow_opacity = 0.6;
uniform float deep_opacity = 0.95;

// ---------- Textures ----------
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D noise_tex : repeat_enable, filter_linear;

// ---------- Waves ----------
uniform float wave_height = 0.08;
uniform float wave_speed = 0.9;
uniform float wave_frequency = 0.5;
uniform float normal_strength = 2.0;
uniform float refract_strength = 0.03;

// ---------- Surface lines ----------
uniform vec3 line_color : source_color = vec3(1.0);
uniform float ripple_scale = 0.08;
uniform vec2 flow_a = vec2(0.02, 0.01);
uniform vec2 flow_b = vec2(-0.015, 0.02);
uniform float line_width = 0.025;
uniform float line_strength = 0.35;

// ---------- Shore foam ----------
uniform vec3 foam_color : source_color = vec3(1.0);
uniform float foam_distance = 0.7;
uniform float foam_wobble = 0.35;
uniform float foam_scale = 0.2;
uniform float foam_speed = 0.04;
uniform float foam_pulse = 0.3;
uniform float foam_pulse_speed = 1.2;
uniform float foam_edge_softness = 0.06;
uniform float foam_holes : hint_range(0.0, 1.0) = 0.25;
uniform float ring_speed = 0.18;
uniform float ring_width = 0.07;
uniform float ring_reach = 2.0;

// ---------- Interactive ripples (filled by water_ripples.gd) ----------
// Each entry: xy = world XZ position, z = spawn time, w = strength (0 = unused)
uniform vec4 ripples[12];
uniform float ripple_time = 0.0;               // set by the script, not TIME
uniform float ripple_wave_speed = 1.8;         // how fast rings expand (m/s)
uniform float ripple_freq = 8.0;               // rings per meter-ish, higher = tighter rings
uniform float ripple_width = 0.55;             // thickness of the ring group
uniform float ripple_decay = 1.0;              // how fast ripples fade
uniform float ripple_life = 3.5;               // seconds before a ripple is dropped
uniform float ripple_normal_strength = 0.06;   // how much rings bend light and refraction
uniform float ripple_foam_strength = 0.7;      // white ring line on top

// ---------- Sun highlights ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);
uniform float shininess = 300.0;
uniform float spec_threshold = 0.5;
uniform float spec_strength = 0.8;
uniform float spec_fade_start = 40.0;
uniform float spec_fade_end = 160.0;

// ---------- Fresnel ----------
instance uniform vec3 sky_color : source_color = vec3(0.78, 0.94, 1.0);
uniform float fresnel_power = 3.0;
uniform float fresnel_strength = 0.35;

float waves(vec2 p, float t, out vec2 g) {
	float h = 0.0;
	g = vec2(0.0);

	vec2 d1 = normalize(vec2(1.0, 0.6));
	float f1 = wave_frequency;
	float ph1 = dot(p, d1) * f1 + t * wave_speed;
	h += sin(ph1);
	g += d1 * f1 * cos(ph1);

	vec2 d2 = normalize(vec2(-0.5, 1.0));
	float f2 = wave_frequency * 1.7;
	float ph2 = dot(p, d2) * f2 - t * wave_speed * 1.2;
	h += 0.5 * sin(ph2);
	g += 0.5 * d2 * f2 * cos(ph2);

	vec2 d3 = normalize(vec2(0.8, -0.7));
	float f3 = wave_frequency * 2.9;
	float ph3 = dot(p, d3) * f3 + t * wave_speed * 1.5;
	h += 0.25 * sin(ph3);
	g += 0.25 * d3 * f3 * cos(ph3);

	return h;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 g;
	float h = waves(wp.xz, TIME, g);
	VERTEX.y += h * wave_height;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// ----- Fake wave normal -----
	vec2 g;
	waves(world_pos.xz, TIME, g);
	vec3 n = normalize(vec3(-g.x * wave_height * normal_strength, 1.0, -g.y * wave_height * normal_strength));

	// ----- Interactive ripples: expanding rings from recent footsteps -----
	vec2 rg = vec2(0.0);       // ripple slope (bends normal and refraction)
	float ring_foam = 0.0;     // thin white line on the ring crest
	for (int i = 0; i < 12; i++) {
		vec4 r = ripples[i];
		float age = ripple_time - r.z;
		if (r.w > 0.0 && age >= 0.0 && age < ripple_life) {
			vec2 dv = world_pos.xz - r.xy;
			float dist = length(dv);
			float x = dist - age * ripple_wave_speed;            // distance from the ring front
			float env = exp(-(x * x) / (ripple_width * ripple_width));
			float fade = r.w * exp(-age * ripple_decay) * (1.0 - smoothstep(ripple_life * 0.6, ripple_life, age)) / (1.0 + dist * 0.4);
			vec2 dir = dv / max(dist, 0.001);
			rg += dir * (-sin(x * ripple_freq) * ripple_freq * env * fade);
			ring_foam = max(ring_foam, smoothstep(0.55, 0.95, env * (0.5 + 0.5 * cos(x * ripple_freq))) * fade);
		}
	}
	n = normalize(n + vec3(-rg.x, 0.0, -rg.y) * ripple_normal_strength);

	// ----- Water depth behind the surface -----
	float d = texture(depth_tex, SCREEN_UV).r;
#ifdef RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d * 2.0 - 1.0);
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float water_depth = max(-view.z + VERTEX.z, 0.0);

	// ----- Three-stop depth color with soft toon bands -----
	float depth_t = 1.0 - exp(-water_depth / max(depth_distance, 0.001));
	if (color_steps > 0.5) {
		float s = depth_t * color_steps;
		float banded = (floor(s) + smoothstep(0.5 - step_softness, 0.5 + step_softness, fract(s))) / color_steps;
		depth_t = banded;
	}
	float shore_t = smoothstep(0.0, max(shore_width, 0.001), water_depth);

	vec3 water_col = mix(shore_color, mix(shallow_color, deep_color, depth_t), shore_t);
	float opacity = mix(shore_opacity, mix(shallow_opacity, deep_opacity, depth_t), shore_t);
	opacity *= smoothstep(0.0, 0.05, water_depth);

	// ----- Refraction (waves and ripples both bend the view) -----
	vec2 offset = g * wave_height * refract_strength + rg * ripple_normal_strength * 0.04;
	vec3 scene = texture(screen_tex, clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999))).rgb;

	// ----- Surface lines -----
	vec2 uv_a = world_pos.xz * ripple_scale + TIME * flow_a;
	vec2 uv_b = world_pos.xz * ripple_scale * 0.7 - TIME * flow_b;
	float na = texture(noise_tex, uv_a).r;
	float nb = texture(noise_tex, uv_b).r;
	float lines = 1.0 - smoothstep(0.0, line_width, abs(na - nb));
	lines *= line_strength * (1.0 - depth_t * 0.7);
	water_col = mix(water_col, line_color, lines);

	// ----- Fresnel -----
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float fres = pow(1.0 - clamp(dot(n, view_dir), 0.0, 1.0), fresnel_power);
	water_col = mix(water_col, sky_color, fres * fresnel_strength);

	// ----- Toon sun highlight -----
	vec3 hv = normalize(normalize(sun_dir) + view_dir);
	float spec = pow(max(dot(n, hv), 0.0), shininess);
	spec = smoothstep(spec_threshold, spec_threshold + 0.05, spec) * spec_strength;
	spec *= 1.0 - smoothstep(spec_fade_start, spec_fade_end, length(VERTEX));
	water_col += vec3(spec);

	// ----- Combine water with refracted scene -----
	vec3 col = mix(scene, water_col, opacity);

	// ----- Shore foam -----
	float fn = texture(noise_tex, world_pos.xz * foam_scale + vec2(TIME * foam_speed, TIME * foam_speed * 0.6)).r;
	float wobbly_depth = water_depth + (fn - 0.5) * foam_wobble;

	float breathe = 1.0 + foam_pulse * sin(TIME * foam_pulse_speed);
	float band_edge = foam_distance * breathe;
	float band = 1.0 - smoothstep(band_edge - foam_edge_softness, band_edge, wobbly_depth);
	float holes = smoothstep(foam_holes, foam_holes + 0.15, fn + (1.0 - wobbly_depth / max(band_edge, 0.001)) * 0.5);
	band *= holes;

	float contact = 1.0 - smoothstep(0.03, 0.09, water_depth);

	float phase = fract(TIME * ring_speed);
	float ring_pos = foam_distance * (1.0 + (ring_reach - 1.0) * phase);
	float ring = 1.0 - smoothstep(0.0, ring_width, abs(wobbly_depth - ring_pos));
	ring *= (1.0 - phase) * smoothstep(0.0, 0.1, phase);

	float foam = clamp(max(max(band, contact), ring), 0.0, 1.0);
	col = mix(col, foam_color, foam);

	// ----- Footstep ripple crests on top -----
	col = mix(col, foam_color, clamp(ring_foam * ripple_foam_strength, 0.0, 1.0));

	ALBEDO = col;
}
