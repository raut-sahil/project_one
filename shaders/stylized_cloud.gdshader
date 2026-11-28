shader_type spatial;
// Soft, billowy cloud for a mesh cluster (see cloud_cluster.obj).
// Zero custom varyings, safe for the phone's varying limit.
render_mode unshaded, cull_back, depth_draw_opaque;

// ---------- Textures ----------
uniform sampler2D noise_tex : repeat_enable, filter_linear;   // use cloud_noise.png
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool use_depth_fade = true;       // soft blend where cloud meets terrain

// ---------- Colors ----------
uniform vec3 lit_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_color : source_color = vec3(0.66, 0.80, 0.96);
uniform vec3 deep_shadow_color : source_color = vec3(0.45, 0.63, 0.86);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.93, 0.80);
uniform vec3 far_color : source_color = vec3(0.78, 0.90, 1.0);

// ---------- Lighting ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);   // direction TOWARD the sun
uniform float wrap = 0.55;                    // higher = softer, flatter lighting
uniform float base_y = 0.0;                   // world height of the cloud bottom
uniform float cloud_height = 12.0;            // gradient from deep blue bottom to bright top
uniform float silver_strength = 0.6;
uniform float rim_power = 2.5;
uniform float fresnel_soften = 0.25;

// ---------- Billowy shape ----------
uniform float puff_amount = 0.9;              // vertex bulge, in model units
uniform float puff_scale = 0.12;
uniform float puff_speed = 0.01;              // slow morph, 0 = still
uniform float bump_scale = 0.25;              // size of the surface billows
uniform float bump_strength = 2.0;
uniform float detail_mix = 0.35;

// ---------- Fades ----------
uniform float near_fade_start = 2.0;          // fade out when the camera flies into it
uniform float near_fade_end = 10.0;
uniform float depth_fade = 3.0;
uniform float far_start = 150.0;
uniform float far_end = 700.0;

float tri(vec3 p) {
	return (texture(noise_tex, p.yz).r + texture(noise_tex, p.xz).r + texture(noise_tex, p.xy).r) / 3.0;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = tri(wp * puff_scale + vec3(TIME * puff_speed, 0.0, TIME * puff_speed * 0.6));
	VERTEX += NORMAL * (n - 0.5) * 2.0 * puff_amount;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 N = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 sd = normalize(sun_dir);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);

	// ----- Billow bump via screen-space derivatives (no varyings, no tangents) -----
	vec3 bp = world_pos * bump_scale + vec3(TIME * puff_speed * 2.0, 0.0, 0.0);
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

	// Darker, bluer bottom like a cloud sea
	float hg = clamp((world_pos.y - base_y) / max(cloud_height, 0.001), 0.0, 1.0);
	vec3 shade = mix(deep_shadow_color, shadow_color, hg);
	vec3 col = mix(shade, lit_color * mix(vec3(1.0), sun_tint, 0.35), lit);

	// ----- Soft edges and silver lining when the sun is behind the cloud -----
	float ndv = clamp(dot(N, view_dir), 0.0, 1.0);
	float fres = pow(1.0 - ndv, rim_power);
	col = mix(col, lit_color, fres * fresnel_soften);
	float sun_ahead = pow(max(dot(-view_dir, sd), 0.0), 2.0);
	col += sun_tint * fres * sun_ahead * silver_strength;

	// ----- Atmospheric perspective: far clouds melt into the sky color -----
	float dist = length(VERTEX);
	col = mix(col, far_color, smoothstep(far_start, far_end, dist) * 0.7);

	// ----- Alpha: fly-through fade and soft contact with terrain -----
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
