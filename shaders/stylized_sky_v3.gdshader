shader_type sky;
// Day -> night sky with a burning dissolve. progress: 0 = day, 1 = night.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear;   // cloud_noise.png, shared by both skies

// ---------- Dissolve ----------
uniform float dissolve_scale = 1.6;
uniform float edge_width = 0.07;
uniform float horizon_bias : hint_range(0.0, 1.0) = 0.4;   // 0 = random burn, 1 = sweeps up from the horizon
uniform vec3 edge_color_a : source_color = vec3(1.0, 0.3, 0.7);
uniform vec3 edge_color_b : source_color = vec3(0.3, 0.6, 1.0);
uniform float edge_glow = 2.5;

// =====================================================================
// DAY
// =====================================================================
uniform vec3 day_zenith_color : source_color = vec3(0.20, 0.52, 0.92);
uniform vec3 day_mid_color : source_color = vec3(0.45, 0.75, 0.98);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 day_ground_color : source_color = vec3(0.55, 0.70, 0.78);
uniform float gradient_power = 0.55;
uniform float horizon_band = 0.18;

uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.85);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.85, 0.55);
uniform float sun_size = 0.035;
uniform float sun_glow_power = 24.0;
uniform float sun_glow_strength = 0.55;

uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow_color : source_color = vec3(0.68, 0.78, 0.92);
uniform float day_cloud_scale = 0.9;
uniform vec2 day_cloud_speed = vec2(0.004, 0.0015);
uniform float cloud_height_bias = 0.25;
uniform float rim_offset = 0.03;
uniform float cloud_fade_start = 0.02;
uniform float cloud_fade_end = 0.30;

uniform float cover_alive = 0.46;
uniform float cover_dead = 0.74;
uniform float day_cloud_softness = 0.04;
uniform float dying_softness = 0.18;
uniform float life_speed = 0.05;
uniform float life_region_scale = 0.18;
uniform float erosion_amount = 0.35;

// =====================================================================
// NIGHT
// =====================================================================
uniform vec3 night_zenith_color : source_color = vec3(0.04, 0.05, 0.30);
uniform vec3 upper_color : source_color = vec3(0.16, 0.12, 0.58);
uniform vec3 night_mid_color : source_color = vec3(0.30, 0.30, 0.82);
uniform vec3 horizon_cool_color : source_color = vec3(0.42, 0.55, 0.95);
uniform vec3 glow_pink_color : source_color = vec3(0.95, 0.38, 0.70);
uniform vec3 glow_warm_color : source_color = vec3(1.0, 0.78, 0.45);
uniform vec3 night_ground_color : source_color = vec3(0.03, 0.06, 0.07);

uniform vec3 glow_dir = vec3(-1.0, 0.0, 0.3);
uniform float glow_spread = 2.0;
uniform float glow_height = 0.55;
uniform float glow_warm_height = 0.18;
uniform float glow_strength = 1.0;

uniform vec3 band_normal = vec3(0.55, 0.30, 0.75);
uniform float band_width = 0.30;
uniform float neb_scale = 1.6;
uniform float neb_strength = 1.0;
uniform vec3 neb_blue : source_color = vec3(0.30, 0.25, 0.90);
uniform vec3 neb_pink : source_color = vec3(1.00, 0.40, 0.72);
uniform vec3 neb_core : source_color = vec3(1.00, 0.75, 0.90);

uniform float small_star_scale = 70.0;
uniform float small_star_density = 0.10;
uniform float small_star_size = 0.0022;
uniform float small_star_brightness = 1.0;
uniform float sparkle_star_scale = 10.0;
uniform float sparkle_star_density = 0.14;
uniform float sparkle_star_size = 0.0035;
uniform float sparkle_arm_length = 0.012;
uniform float sparkle_arm_thickness = 0.0006;
uniform float sparkle_brightness = 1.4;
uniform float twinkle_speed = 2.0;

uniform vec3 cloud_light_color : source_color = vec3(0.95, 0.80, 0.98);
uniform vec3 cloud_dark_color : source_color = vec3(0.22, 0.20, 0.55);
uniform float night_cloud_scale = 1.3;
uniform vec2 night_cloud_speed = vec2(0.004, 0.0015);
uniform float cloud_cover = 0.58;
uniform float night_cloud_softness = 0.22;
uniform float cloud_opacity = 0.55;

uniform float shoot_strength = 1.4;
uniform float shoot_duration = 1.1;
uniform float shoot_length = 0.6;
uniform float shoot_tail = 0.35;
uniform float shoot_width = 0.0035;
uniform vec3 shoot_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float shoot_period_a = 6.3;
uniform float shoot_period_b = 9.1;
uniform float shoot_period_c = 13.7;

// =====================================================================
// Shared helpers
// =====================================================================
vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float tri(vec3 p) {
	return (textureLod(noise_tex, p.yz, 0.0).r + textureLod(noise_tex, p.xz, 0.0).r + textureLod(noise_tex, p.xy, 0.0).r) / 3.0;
}

float noise_sample(vec2 uv) {
	return texture(noise_tex, uv).r * 0.7 + texture(noise_tex, uv * 2.3 + 0.37).r * 0.3;
}

// =====================================================================
// Day sky
// =====================================================================
vec3 day_sky(vec3 dir, float time) {
	float h = dir.y;
	vec3 sd = normalize(sun_dir);

	vec3 col;
	if (h >= 0.0) {
		float gt = pow(clamp(h, 0.0, 1.0), gradient_power);
		col = mix(day_mid_color, day_zenith_color, smoothstep(0.2, 1.0, gt));
		col = mix(horizon_color, col, smoothstep(0.0, horizon_band, h));
	} else {
		col = mix(horizon_color, day_ground_color, smoothstep(0.0, -0.25, h));
	}

	float sdot = dot(dir, sd);
	float glow = pow(max(sdot, 0.0), sun_glow_power) * sun_glow_strength;
	col = mix(col, sun_glow_color, clamp(glow, 0.0, 1.0));
	float disc_cos = cos(sun_size);
	col = mix(col, sun_color, smoothstep(disc_cos, disc_cos + 0.0006, sdot));

	if (h > cloud_fade_start) {
		vec2 uv = dir.xz / (h + cloud_height_bias) * day_cloud_scale + time * day_cloud_speed;

		float phase = texture(noise_tex, uv * life_region_scale + 0.61).r;
		float life = 0.5 + 0.5 * sin(time * life_speed * 6.2831 + phase * 12.566);
		life = smoothstep(0.0, 1.0, life);

		float c = noise_sample(uv);
		float c2 = noise_sample(uv + normalize(sd.xz + vec2(0.0001)) * rim_offset);

		float detail = texture(noise_tex, uv * 5.0 + 0.2).r;
		float erosion = (1.0 - life) * erosion_amount * detail;

		float cover = mix(cover_dead, cover_alive, life);
		float soft = mix(dying_softness, day_cloud_softness, life);

		float dens = c - erosion;
		float dens2 = c2 - erosion;
		float mask = smoothstep(cover, cover + soft, dens);
		mask *= smoothstep(0.0, 0.25, life);

		float rim = clamp((dens - dens2) * 12.0 + 0.5, 0.0, 1.0);
		vec3 ccol = mix(cloud_shadow_color, cloud_color, smoothstep(0.35, 0.65, rim));
		ccol = mix(ccol, sun_glow_color, clamp(glow * 0.4, 0.0, 0.5));

		float fade = smoothstep(cloud_fade_start, cloud_fade_end, h);
		col = mix(col, ccol, mask * fade);
	}
	return col;
}

// =====================================================================
// Night sky
// =====================================================================
vec3 star_layer(vec3 dir, float scale, float density, float size, bool sparkle, float t) {
	vec3 p = dir * scale;
	vec3 id = floor(p);
	vec3 r = hash33(id);
	if (r.x > density) {
		return vec3(0.0);
	}
	vec3 pos = id + 0.2 + 0.6 * hash33(id + 7.7);
	vec3 sp = normalize(pos);
	vec3 delta = dir - sp;
	float d2 = dot(delta, delta);

	float tw = 0.65 + 0.35 * sin(t * twinkle_speed * (0.5 + r.y * 1.5) + r.z * TAU);
	vec3 tint = mix(vec3(0.70, 0.80, 1.0), vec3(1.0, 0.90, 0.75), r.z);

	float core = exp(-d2 / (size * size));
	float shape = core;
	if (sparkle) {
		vec3 tn = normalize(cross(sp, vec3(0.0, 1.0, 0.0013)));
		vec3 bn = cross(sp, tn);
		float x = dot(delta, tn);
		float y = dot(delta, bn);
		float cr = exp(-abs(x) / sparkle_arm_thickness - abs(y) / sparkle_arm_length)
				 + exp(-abs(y) / sparkle_arm_thickness - abs(x) / sparkle_arm_length);
		shape += cr * 0.9;
		shape += exp(-d2 / (size * size * 9.0)) * 0.25;
	}
	float bright = 0.6 + 0.8 * r.y;
	return tint * shape * tw * bright;
}

float shooting(vec3 dir, float period, float offset, float seed, float tnow) {
	float u = tnow / period + offset;
	float id = floor(u);
	float t = fract(u) * period;
	if (t > shoot_duration) {
		return 0.0;
	}
	float k = t / shoot_duration;

	vec3 r0 = hash33(vec3(id, seed, 1.7));
	vec3 r1 = hash33(vec3(id, seed, 9.3));
	vec3 start = normalize(vec3(r0.x * 2.0 - 1.0, 0.35 + 0.55 * r0.y, r0.z * 2.0 - 1.0));
	vec3 trav = vec3(r1.x * 2.0 - 1.0, -0.45 - 0.4 * r1.y, r1.z * 2.0 - 1.0);
	trav -= start * dot(trav, start);
	trav = normalize(trav);

	vec3 head = normalize(start + trav * k * shoot_length);
	vec3 tail = normalize(start + trav * max(k - shoot_tail, 0.0) * shoot_length);
	vec3 seg = head - tail;
	float s = clamp(dot(dir - tail, seg) / max(dot(seg, seg), 1e-8), 0.0, 1.0);
	vec3 q = normalize(tail + seg * s);
	vec3 dq = dir - q;

	float w = shoot_width * (0.35 + 0.65 * s);
	float line = exp(-dot(dq, dq) / (w * w)) * pow(s, 1.5);
	vec3 dh = dir - head;
	float head_glow = exp(-dot(dh, dh) / (shoot_width * shoot_width * 6.0)) * 1.2;

	float env = smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.7, 1.0, k));
	return (line + head_glow) * env;
}

vec3 night_sky(vec3 dir, float t) {
	float h = dir.y;

	vec3 col = mix(horizon_cool_color, night_mid_color, smoothstep(0.0, 0.25, h));
	col = mix(col, upper_color, smoothstep(0.15, 0.55, h));
	col = mix(col, night_zenith_color, smoothstep(0.45, 1.0, h));

	vec2 hd = normalize(dir.xz + vec2(0.0001));
	float around = pow(max(dot(hd, normalize(glow_dir.xz)), 0.0), glow_spread);
	float pink = around * (1.0 - smoothstep(0.0, glow_height, h));
	float warm = around * (1.0 - smoothstep(0.0, glow_warm_height, h));
	col = mix(col, glow_pink_color, clamp(pink * glow_strength, 0.0, 1.0));
	col = mix(col, glow_warm_color, clamp(warm * glow_strength * 1.2, 0.0, 1.0));

	col = mix(col, night_ground_color, smoothstep(0.0, -0.12, h));

	float sky_vis = smoothstep(-0.02, 0.12, h);
	float glow_mask = 1.0 - clamp(pink + warm, 0.0, 1.0) * 0.8;

	vec3 bn = normalize(band_normal);
	float bd = dot(dir, bn);
	float band = exp(-(bd * bd) / (band_width * band_width));
	float nb = tri(dir * neb_scale + vec3(t * 0.002, 0.0, 0.0));
	float nb2 = tri(dir * neb_scale * 2.6 + 3.1);
	float nb3 = tri(dir * neb_scale * 0.6 + 8.0);
	float density = band * smoothstep(0.25, 0.85, nb * 0.6 + nb2 * 0.4);
	vec3 neb_col = mix(neb_blue, neb_pink, smoothstep(0.25, 0.75, nb3));
	neb_col = mix(neb_col, neb_core, pow(density, 2.5));
	vec3 neb = neb_col * density * neb_strength;
	float dust = smoothstep(0.5, 0.78, tri(dir * neb_scale * 1.7 + 5.0));
	neb *= 1.0 - dust * band * 0.85;
	col += neb * sky_vis;

	float cloud_mask = 0.0;
	if (h > 0.0) {
		vec2 uv = dir.xz / (h + 0.3) * night_cloud_scale + t * night_cloud_speed;
		uv.x *= 0.55;
		float c = textureLod(noise_tex, uv, 0.0).r * 0.65 + textureLod(noise_tex, uv * 2.3 + 0.37, 0.0).r * 0.35;
		cloud_mask = smoothstep(cloud_cover, cloud_cover + night_cloud_softness, c);
		cloud_mask *= smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.55, 0.9, h));
		vec3 ccol = mix(cloud_dark_color, cloud_light_color, clamp(around * 0.9 + c * 0.35, 0.0, 1.0));
		col = mix(col, ccol, cloud_mask * cloud_opacity);
	}

	float star_vis = sky_vis * glow_mask * (1.0 - cloud_mask * cloud_opacity);
	float band_boost = 1.0 + band * 1.5;
	vec3 stars = star_layer(dir, small_star_scale, small_star_density, small_star_size, false, t) * small_star_brightness * band_boost;
	stars += star_layer(dir, sparkle_star_scale, sparkle_star_density, sparkle_star_size, true, t) * sparkle_brightness;
	col += stars * star_vis;

	float sh = shooting(dir, shoot_period_a, 0.0, 1.0, t)
			 + shooting(dir, shoot_period_b, 0.37, 2.0, t)
			 + shooting(dir, shoot_period_c, 0.71, 3.0, t);
	col += shoot_color * sh * shoot_strength * sky_vis;

	return col;
}

// =====================================================================
// Dissolve
// =====================================================================
void sky() {
	vec3 dir = normalize(EYEDIR);
	float time = TIME;

	// Fully day or fully night: render only one sky (saves GPU on phones)
	if (progress <= 0.0) {
		COLOR = day_sky(dir, time);
	} else if (progress >= 1.0) {
		COLOR = night_sky(dir, time);
	} else {
		vec3 day = day_sky(dir, time);
		vec3 night = night_sky(dir, time);

		float n = smoothstep(0.25, 0.75, tri(dir * dissolve_scale + 11.0));
		float order = mix(n, clamp(dir.y * 0.5 + 0.5, 0.0, 1.0), horizon_bias);   // burn order per direction

		float p = progress * (1.0 + edge_width * 2.0) - edge_width;
		float d = order - p;

		vec3 col;
		if (d < 0.0) {
			col = night;
		} else if (d < edge_width) {
			float e = d / edge_width;   // 0 at the burn front, 1 at intact day
			vec3 glow = mix(edge_color_a, edge_color_b, n) * edge_glow;
			vec3 core = mix(vec3(edge_glow), glow, smoothstep(0.0, 0.5, e));
			col = mix(core, day, e * e);
		} else {
			col = day;
		}
		COLOR = col;
	}
}