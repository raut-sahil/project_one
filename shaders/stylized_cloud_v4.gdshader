shader_type spatial;
// Puffy cloud lobes that undulate, fray into specks and re-form (for cloud_bank_v2.obj).
// Fully opaque with discard (no alpha blending), so overlapping lobes sort correctly and it is cheaper on phones.
// Zero custom varyings. UV.x = baked crevice darkness, UV.y = random per lobe.
render_mode unshaded, cull_back;

uniform sampler2D noise_tex : repeat_enable, filter_linear;   // cloud_noise.png

// ---------- Colors ----------
uniform vec3 lit_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 shadow_color : source_color = vec3(0.76, 0.86, 0.97);
uniform vec3 deep_shadow_color : source_color = vec3(0.48, 0.66, 0.90);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 far_color : source_color = vec3(0.70, 0.86, 1.0);

// ---------- Lighting ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);   // direction TOWARD the sun
uniform float wrap = 0.7;
uniform float base_y = 0.0;
uniform float cloud_height = 14.0;
uniform float crease_darkness = 1.0;
uniform float silver_strength = 0.5;
uniform float rim_power = 2.5;
uniform float fresnel_soften = 0.3;

// ---------- Lobe shape and motion ----------
uniform float puff_amount = 1.6;
uniform float puff_scale = 0.07;
uniform float puff_detail = 0.5;
uniform float puff_speed = 0.01;
uniform float wave_amp = 0.5;              // slow undulation of each lobe
uniform float wave_speed = 0.5;
uniform float normal_eps = 0.6;            // sample distance for smooth normals

// ---------- Surface softness (smooth, no derivative artifacts) ----------
uniform float bump_scale = 0.12;
uniform float bump_strength = 0.45;
uniform float fuzz_scale = 0.9;
uniform float fuzz_amount = 0.18;
uniform float fuzz_fade_start = 40.0;
uniform float fuzz_fade_end = 160.0;

// ---------- Disintegration ----------
uniform float dissolve_scale = 0.28;       // size of the specks it breaks into
uniform vec3 dissolve_flow = vec3(0.025, 0.04, 0.015);   // drift direction, makes it wavy
uniform float dissolve_base = 0.12;        // constant fraying
uniform float dissolve_edge = 0.55;        // extra fraying at silhouette edges
uniform float dissolve_life = 0.5;         // how much of a lobe vanishes at the end of its life
uniform float life_speed = 0.035;          // cycle speed, lower = slower
uniform float edge_glow_width = 0.08;      // bright wispy rim on the dissolving edge

// ---------- Fades ----------
uniform float near_fade_start = 2.0;       // dithered fade when the camera flies in
uniform float near_fade_end = 10.0;
uniform float far_start = 200.0;
uniform float far_end = 900.0;

float tri(vec3 p) {
	return (texture(noise_tex, p.yz).r + texture(noise_tex, p.xz).r + texture(noise_tex, p.xy).r) / 3.0;
}

// Displacement along the surface normal at a world position
float disp(vec3 wp, float seed, float t) {
	vec3 drift = vec3(t * puff_speed, 0.0, t * puff_speed * 0.6);
	float n1 = tri(wp * puff_scale + drift);
	float n2 = tri(wp * puff_scale * 4.0 + 3.7 + drift);
	float d = (n1 - 0.5) * 2.0 * puff_amount + (n2 - 0.5) * 2.0 * puff_detail;
	d += sin(t * wave_speed + seed * 6.2831 + wp.x * 0.15 + wp.z * 0.1) * wave_amp;
	return d;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float seed = UV.y;

	// Tangent frame in model space
	vec3 tn = normalize(cross(NORMAL, vec3(0.0, 1.0, 0.0013)));
	vec3 bn = cross(NORMAL, tn);
	vec3 wt = (MODEL_MATRIX * vec4(tn * normal_eps, 0.0)).xyz;
	vec3 wb = (MODEL_MATRIX * vec4(bn * normal_eps, 0.0)).xyz;

	float d0 = disp(wp, seed, TIME);
	float dt = disp(wp + wt, seed, TIME) - d0;
	float db = disp(wp + wb, seed, TIME) - d0;

	VERTEX += NORMAL * d0;
	// Normal of the displaced surface, so shading follows the lumps smoothly
	NORMAL = normalize(NORMAL - (dt * tn + db * bn) / max(normal_eps, 0.001));
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 N = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 sd = normalize(sun_dir);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - world_pos);
	float dist = length(VERTEX);
	float ndv = clamp(dot(N, view_dir), 0.0, 1.0);

	// ----- Near fade: dithered, no alpha blending -----
	float near_t = smoothstep(near_fade_start, near_fade_end, dist);
	if (hash21(FRAGCOORD.xy) > near_t) {
		discard;
	}

	// ----- Disintegration: noise eats the surface, edges fray first -----
	float life = 0.5 + 0.5 * sin(TIME * life_speed * 6.2831 + UV.y * 6.2831);
	life = smoothstep(0.0, 1.0, life);
	float dn = tri(world_pos * dissolve_scale + dissolve_flow * TIME);
	float thr = dissolve_base + dissolve_edge * pow(1.0 - ndv, 2.0) * 0.5 + (1.0 - life) * dissolve_life;
	if (dn < thr) {
		discard;
	}
	float edge_band = 1.0 - smoothstep(thr, thr + edge_glow_width, dn);

	// ----- Soft normal perturbation (random vector from offset samples, no derivatives) -----
	vec3 bp = world_pos * bump_scale + vec3(TIME * 0.01, 0.0, 0.0);
	vec3 pn_macro = vec3(texture(noise_tex, bp.xz).r, texture(noise_tex, bp.yz + 0.37).r, texture(noise_tex, bp.xy + 0.71).r) - 0.5;
	float fuzz_fade = 1.0 - smoothstep(fuzz_fade_start, fuzz_fade_end, dist);
	vec3 fp = world_pos * fuzz_scale;
	vec3 pn_fuzz = vec3(texture(noise_tex, fp.xz).r, texture(noise_tex, fp.yz + 0.37).r, texture(noise_tex, fp.xy + 0.71).r) - 0.5;
	vec3 Nb = normalize(N + pn_macro * bump_strength + pn_fuzz * fuzz_amount * fuzz_fade);

	// ----- Occlusion: baked creases plus darker toward the bottom -----
	float hg = clamp((world_pos.y - base_y) / max(cloud_height, 0.001), 0.0, 1.0);
	float ao = mix(1.0, UV.x, crease_darkness);
	float occ = clamp(ao * mix(0.55, 1.0, smoothstep(0.0, 0.6, hg)), 0.0, 1.0);

	// ----- Soft wrapped lighting -----
	float ndl = dot(Nb, sd);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	lit = smoothstep(0.1, 0.9, lit);
	lit *= mix(0.25, 1.0, occ);

	vec3 sky_light = mix(deep_shadow_color, shadow_color, clamp(Nb.y * 0.5 + 0.5, 0.0, 1.0));
	vec3 shade = mix(deep_shadow_color, sky_light, occ);
	vec3 col = mix(shade, lit_color * mix(vec3(1.0), sun_tint, 0.35), lit);

	// ----- Rim, silver lining, bright wispy edge -----
	float fres = pow(1.0 - ndv, rim_power);
	col = mix(col, lit_color, fres * fresnel_soften * occ);
	float sun_ahead = pow(max(dot(-view_dir, sd), 0.0), 2.0);
	col += sun_tint * fres * sun_ahead * silver_strength;
	col = mix(col, lit_color, edge_band * 0.75);

	// ----- Atmospheric perspective -----
	col = mix(col, far_color, smoothstep(far_start, far_end, dist) * 0.7);

	ALBEDO = col;
}
