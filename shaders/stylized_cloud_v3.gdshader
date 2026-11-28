shader_type spatial;
// Big rounded cumulus lobes with a cottony surface, for cloud_bank.obj.
// UV.x of the mesh holds baked crevice darkness (1 = open, 0 = deep crease),
// UV.y holds a random value per lobe.
// Zero custom varyings, safe for the phone's varying limit.
// depth_draw_always makes overlapping lobes in one mesh sort correctly.
render_mode unshaded, cull_back, depth_draw_always;

// ---------- Textures ----------
uniform sampler2D noise_tex : repeat_enable, filter_linear;   // cloud_noise.png
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool use_depth_fade = false;      // soft contact with terrain, costs a depth read

// ---------- Colors ----------
uniform vec3 lit_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_color : source_color = vec3(0.74, 0.84, 0.96);
uniform vec3 deep_shadow_color : source_color = vec3(0.46, 0.64, 0.88);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 far_color : source_color = vec3(0.70, 0.86, 1.0);

// ---------- Lighting ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);   // direction TOWARD the sun
uniform float wrap = 0.65;
uniform float base_y = 0.0;
uniform float cloud_height = 14.0;
uniform float crease_darkness = 1.0;          // strength of the baked crevice shading
uniform float silver_strength = 0.5;
uniform float rim_power = 2.5;
uniform float fresnel_soften = 0.3;

// ---------- Lobe shape ----------
uniform float puff_amount = 1.2;              // big bulge, in model units
uniform float puff_scale = 0.08;
uniform float puff_detail = 0.35;             // small lumps on top of the big bulge
uniform float puff_speed = 0.006;             // slow morph, 0 = still

// ---------- Surface bump and cotton fuzz ----------
uniform float bump_scale = 0.18;
uniform float bump_strength = 1.6;
uniform float detail_mix = 0.35;
uniform float fuzz_scale = 1.6;               // size of the fine cotton grain
uniform float fuzz_amount = 0.5;
uniform float grain_strength = 0.12;
uniform float fuzz_fade_start = 40.0;         // fuzz fades with distance to avoid shimmer
uniform float fuzz_fade_end = 160.0;

// ---------- Fades ----------
uniform float near_fade_start = 2.0;
uniform float near_fade_end = 10.0;
uniform float depth_fade = 3.0;
uniform float far_start = 200.0;
uniform float far_end = 900.0;

float tri(vec3 p) {
	return (texture(noise_tex, p.yz).r + texture(noise_tex, p.xz).r + texture(noise_tex, p.xy).r) / 3.0;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 drift = vec3(TIME * puff_speed, 0.0, TIME * puff_speed * 0.6);
	float n1 = tri(wp * puff_scale + drift);
	float n2 = tri(wp * puff_scale * 4.0 + 3.7 + drift);
	float d = (n1 - 0.5) * 2.0 * puff_amount + (n2 - 0.5) * 2.0 * puff_detail;
	VERTEX += NORMAL * d;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 N = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 sd = normalize(sun_dir);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float dist = length(VERTEX);

	// ----- Bump: big billows plus cotton fuzz (screen-space derivatives) -----
	vec3 bp = world_pos * bump_scale + vec3(TIME * 0.01, 0.0, 0.0);
	float h_macro = mix(tri(bp), tri(bp * 2.7), detail_mix);
	float fuzz_fade = 1.0 - smoothstep(fuzz_fade_start, fuzz_fade_end, dist);
	float h_fuzz = tri(world_pos * fuzz_scale);
	float h = h_macro + h_fuzz * fuzz_amount * fuzz_fade;

	vec3 dpdx = dFdx(world_pos);
	vec3 dpdy = dFdy(world_pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, N);
	vec3 r2 = cross(N, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	vec3 Nb = normalize(abs(det) * N - bump_strength * grad);

	// ----- Occlusion: baked creases, plus darker toward the cloud bottom -----
	float hg = clamp((world_pos.y - base_y) / max(cloud_height, 0.001), 0.0, 1.0);
	float ao = mix(1.0, UV.x, crease_darkness);
	float occ = clamp(ao * mix(0.55, 1.0, smoothstep(0.0, 0.6, hg)), 0.0, 1.0);

	// ----- Soft wrapped lighting -----
	float ndl = dot(Nb, sd);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	lit = smoothstep(0.15, 0.85, lit);
	lit *= mix(0.25, 1.0, occ);                 // creases get little direct light

	// Sky light: upward-facing surfaces are brighter than downward ones
	vec3 sky_light = mix(deep_shadow_color, shadow_color, clamp(Nb.y * 0.5 + 0.5, 0.0, 1.0));
	vec3 shade = mix(deep_shadow_color, sky_light, occ);
	vec3 col = mix(shade, lit_color * mix(vec3(1.0), sun_tint, 0.35), lit);

	// ----- Cotton grain -----
	col *= 1.0 + (h_fuzz - 0.5) * grain_strength * fuzz_fade;

	// ----- Soft edges and silver lining -----
	float ndv = clamp(dot(N, view_dir), 0.0, 1.0);
	float fres = pow(1.0 - ndv, rim_power);
	col = mix(col, lit_color, fres * fresnel_soften * occ);
	float sun_ahead = pow(max(dot(-view_dir, sd), 0.0), 2.0);
	col += sun_tint * fres * sun_ahead * silver_strength;

	// ----- Atmospheric perspective -----
	col = mix(col, far_color, smoothstep(far_start, far_end, dist) * 0.7);

	// ----- Alpha -----
	// To make the cloud fully opaque (cheaper on phones), delete this block and the ALPHA line.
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
