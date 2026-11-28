shader_type spatial;
// Cloud sea / cloud blobs. Godot has no hardware tessellation stage, so the mesh
// is pre-subdivided (cloud_sea.obj) and displaced here in the vertex stage.
// Zero custom varyings, safe for the phone's varying limit.
render_mode unshaded, cull_back, depth_draw_opaque;

uniform bool heightfield_mode = true;     // true = cloud_sea.obj, false = cloud_cluster.obj blobs

// ---------- Textures ----------
uniform sampler2D noise_tex : repeat_enable, filter_linear;   // cloud_noise.png
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool use_depth_fade = true;

// ---------- Colors ----------
uniform vec3 lit_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_color : source_color = vec3(0.68, 0.82, 0.97);
uniform vec3 deep_shadow_color : source_color = vec3(0.42, 0.62, 0.88);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.94, 0.82);
uniform vec3 far_color : source_color = vec3(0.74, 0.88, 1.0);

// ---------- Lighting ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);   // direction TOWARD the sun
uniform float wrap = 0.6;
uniform float base_y = 0.0;
uniform float cloud_height = 24.0;
uniform float silver_strength = 0.6;
uniform float rim_power = 2.5;
uniform float fresnel_soften = 0.25;

// ---------- Cloud sea shape (heightfield_mode = true) ----------
uniform float sea_macro_scale = 0.004;    // size of big cloud walls and valleys
uniform float sea_macro_height = 18.0;    // height of the big walls
uniform float sea_puff_scale = 0.03;      // size of the largest billows
uniform float sea_puff_height = 7.0;      // billow height
uniform float sea_speed = 0.004;          // slow drift, 0 = still
uniform float normal_eps = 1.2;           // sample distance for smooth normals

// ---------- Blob shape (heightfield_mode = false) ----------
uniform float puff_amount = 1.0;
uniform float puff_scale = 0.12;
uniform float puff_speed = 0.01;

// ---------- Surface billow bump (both modes) ----------
uniform float bump_scale = 0.2;
uniform float bump_strength = 2.0;
uniform float detail_mix = 0.35;

// ---------- Fades ----------
uniform float near_fade_start = 2.0;
uniform float near_fade_end = 10.0;
uniform float depth_fade = 3.0;
uniform float far_start = 200.0;
uniform float far_end = 900.0;

float tri(vec3 p) {
	return (texture(noise_tex, p.yz).r + texture(noise_tex, p.xz).r + texture(noise_tex, p.xy).r) / 3.0;
}

// Rounded puffs with sharp creases between them
float billow(vec2 p) {
	return abs(texture(noise_tex, p).r * 2.0 - 1.0);
}

float sea_height(vec2 p, float t) {
	vec2 drift = vec2(t * sea_speed, t * sea_speed * 0.6);
	float macro = texture(noise_tex, p * sea_macro_scale + drift * 0.3).r;
	macro = smoothstep(0.25, 0.75, macro);

	vec2 q = p * sea_puff_scale + drift;
	float h = billow(q);
	h += billow(q * 2.3 + 0.31) * 0.5;
	h += billow(q * 5.3 + 0.71) * 0.25;
	h /= 1.75;

	return macro * sea_macro_height + h * sea_puff_height * (0.35 + 0.65 * macro);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (heightfield_mode) {
		float h0 = sea_height(wp.xz, TIME);
		float hx = sea_height(wp.xz + vec2(normal_eps, 0.0), TIME);
		float hz = sea_height(wp.xz + vec2(0.0, normal_eps), TIME);
		VERTEX.y += h0;
		NORMAL = normalize(vec3(h0 - hx, normal_eps, h0 - hz));
	} else {
		float n = tri(wp * puff_scale + vec3(TIME * puff_speed, 0.0, TIME * puff_speed * 0.6));
		VERTEX += NORMAL * (n - 0.5) * 2.0 * puff_amount;
	}
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 N = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 sd = normalize(sun_dir);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);

	// ----- Billow bump via screen-space derivatives -----
	vec3 bp = world_pos * bump_scale + vec3(TIME * 0.02, 0.0, 0.0);
	float h = mix(tri(bp), tri(bp * 2.7), detail_mix);
	vec3 dpdx = dFdx(world_pos);
	vec3 dpdy = dFdy(world_pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, N);
	vec3 r2 = cross(N, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	vec3 Nb = normalize(abs(det) * N - bump_strength * grad);

	// ----- Soft wrapped lighting -----
	float ndl = dot(Nb, sd);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	lit = smoothstep(0.15, 0.85, lit);

	// Valleys and cloud bottoms go deep blue, tops stay bright
	float hg = clamp((world_pos.y - base_y) / max(cloud_height, 0.001), 0.0, 1.0);
	vec3 shade = mix(deep_shadow_color, shadow_color, smoothstep(0.0, 0.7, hg));
	vec3 col = mix(shade, lit_color * mix(vec3(1.0), sun_tint, 0.35), lit);

	// ----- Soft edges and silver lining -----
	float ndv = clamp(dot(N, view_dir), 0.0, 1.0);
	float fres = pow(1.0 - ndv, rim_power);
	col = mix(col, lit_color, fres * fresnel_soften);
	float sun_ahead = pow(max(dot(-view_dir, sd), 0.0), 2.0);
	col += sun_tint * fres * sun_ahead * silver_strength;

	// ----- Atmospheric perspective -----
	float dist = length(VERTEX);
	col = mix(col, far_color, smoothstep(far_start, far_end, dist) * 0.7);

	// ----- Alpha -----
	float alpha = smoothstep(near_fade_start, near_fade_end, dist);
	if (use_depth_fade) {
		float d = texture(depth_tex, SCREEN_UV).r;
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
		vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		v.xyz /= v.w;
		float diff = max(-v.z + VERTEX.z, 0.0);
		alpha *= smoothstep(0.0, depth_fade, diff);
	}

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
