shader_type sky;
// Anime night sky: violet gradient, warm horizon glow, pink milky way, twinkling and
// cross-shaped stars, wispy clouds and shooting stars.
// Needs a seamless noise texture (cloud_noise.png) in noise_tex.

uniform sampler2D noise_tex : repeat_enable, filter_linear;

uniform float night_life_speed = 0.05;
uniform float night_life_region_scale = 0.18;
uniform float night_erosion_amount = 0.35;
uniform float night_cover_dead = 0.86;
uniform float night_dying_softness = 0.30;

// ---------- Gradient ----------
uniform vec3 zenith_color : source_color = vec3(0.04, 0.05, 0.30);
uniform vec3 upper_color : source_color = vec3(0.16, 0.12, 0.58);
uniform vec3 mid_color : source_color = vec3(0.30, 0.30, 0.82);
uniform vec3 horizon_cool_color : source_color = vec3(0.42, 0.55, 0.95);
uniform vec3 glow_pink_color : source_color = vec3(0.95, 0.38, 0.70);
uniform vec3 glow_warm_color : source_color = vec3(1.0, 0.78, 0.45);
uniform vec3 ground_color : source_color = vec3(0.03, 0.06, 0.07);

// ---------- Horizon glow (the sunset side) ----------
uniform vec3 glow_dir = vec3(-1.0, 0.0, 0.3);   // horizontal direction of the glow
uniform float glow_spread = 2.0;                // higher = narrower glow
uniform float glow_height = 0.55;               // how high the pink reaches
uniform float glow_warm_height = 0.18;          // how high the orange core reaches
uniform float glow_strength = 1.0;

// ---------- Milky way ----------
uniform vec3 band_normal = vec3(0.55, 0.30, 0.75);  // the band is the great circle perpendicular to this
uniform float band_width = 0.30;
uniform float neb_scale = 1.6;
uniform float neb_strength = 1.0;
uniform vec3 neb_blue : source_color = vec3(0.30, 0.25, 0.90);
uniform vec3 neb_pink : source_color = vec3(1.00, 0.40, 0.72);
uniform vec3 neb_core : source_color = vec3(1.00, 0.75, 0.90);

// ---------- Stars ----------
uniform float small_star_scale = 70.0;        // higher = more, smaller cells
uniform float small_star_density = 0.10;
uniform float small_star_size = 0.0022;
uniform float small_star_brightness = 1.0;
uniform float sparkle_star_scale = 10.0;      // large cross-shaped stars
uniform float sparkle_star_density = 0.14;
uniform float sparkle_star_size = 0.0035;
uniform float sparkle_arm_length = 0.012;
uniform float sparkle_arm_thickness = 0.0006;
uniform float sparkle_brightness = 1.4;
uniform float twinkle_speed = 2.0;

// ---------- Clouds ----------
uniform vec3 cloud_light_color : source_color = vec3(0.95, 0.80, 0.98);
uniform vec3 cloud_dark_color : source_color = vec3(0.22, 0.20, 0.55);
uniform float cloud_scale = 1.3;
uniform vec2 cloud_speed = vec2(0.004, 0.0015);
uniform float cloud_cover = 0.58;
uniform float cloud_softness = 0.22;
uniform float cloud_opacity = 0.55;

// ---------- Shooting stars ----------
uniform float shoot_strength = 1.4;
uniform float shoot_duration = 1.1;           // seconds a streak stays visible
uniform float shoot_length = 0.6;             // how far it travels (radians)
uniform float shoot_tail = 0.35;              // tail length as a fraction of the path
uniform float shoot_width = 0.0035;
uniform vec3 shoot_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float shoot_period_a = 6.3;           // seconds between streaks, 3 independent slots
uniform float shoot_period_b = 9.1;
uniform float shoot_period_c = 13.7;

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float tri(vec3 p) {
	return (textureLod(noise_tex, p.yz, 0.0).r + textureLod(noise_tex, p.xz, 0.0).r + textureLod(noise_tex, p.xy, 0.0).r) / 3.0;
}

// One layer of stars. sparkle = true adds the four-point cross.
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
		// Bigger glow halo for the sparkling stars
		shape += exp(-d2 / (size * size * 9.0)) * 0.25;
	}
	float bright = 0.6 + 0.8 * r.y;
	return tint * shape * tw * bright;
}

// One shooting-star slot. Returns brightness along a streak.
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

	float w = shoot_width * (0.35 + 0.65 * s);        // thinner toward the tail
	float line = exp(-dot(dq, dq) / (w * w)) * pow(s, 1.5);
	vec3 dh = dir - head;
	float head_glow = exp(-dot(dh, dh) / (shoot_width * shoot_width * 6.0)) * 1.2;

	float env = smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.7, 1.0, k));
	return (line + head_glow) * env;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	float t = TIME;

	// ----- Gradient -----
	vec3 col = mix(horizon_cool_color, mid_color, smoothstep(0.0, 0.25, h));
	col = mix(col, upper_color, smoothstep(0.15, 0.55, h));
	col = mix(col, zenith_color, smoothstep(0.45, 1.0, h));

	// ----- Horizon glow: pink halo with a warm orange core -----
	vec2 hd = normalize(dir.xz + vec2(0.0001));
	float around = pow(max(dot(hd, normalize(glow_dir.xz)), 0.0), glow_spread);
	float pink = around * (1.0 - smoothstep(0.0, glow_height, h));
	float warm = around * (1.0 - smoothstep(0.0, glow_warm_height, h));
	col = mix(col, glow_pink_color, clamp(pink * glow_strength, 0.0, 1.0));
	col = mix(col, glow_warm_color, clamp(warm * glow_strength * 1.2, 0.0, 1.0));

	// Below the horizon
	col = mix(col, ground_color, smoothstep(0.0, -0.12, h));

	float sky_vis = smoothstep(-0.02, 0.12, h);       // things hidden at and below the horizon
	float glow_mask = 1.0 - clamp(pink + warm, 0.0, 1.0) * 0.8;   // stars wash out in the glow

	// ----- Milky way -----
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

	// ----- Clouds (stretched wisps near the horizon, lit by the glow) -----
	float cloud_mask = 0.0;
	if (h > 0.0) {
		vec2 uv = dir.xz / (h + 0.3) * cloud_scale + t * cloud_speed;
		uv.x *= 0.55;

		// same life cycle as the day clouds: patches fade in, erode and dissolve away
		float phase = textureLod(noise_tex, uv * night_life_region_scale + 0.61, 0.0).r;
		float life = smoothstep(0.0, 1.0, 0.5 + 0.5 * sin(t * night_life_speed * TAU + phase * 12.566));

		float c = textureLod(noise_tex, uv, 0.0).r * 0.65 + textureLod(noise_tex, uv * 2.3 + 0.37, 0.0).r * 0.35;
		float detail = textureLod(noise_tex, uv * 5.0 + 0.2, 0.0).r;
		float dens = c - (1.0 - life) * night_erosion_amount * detail;

		float cover = mix(night_cover_dead, cloud_cover, life);
		float soft = mix(night_dying_softness, cloud_softness, life);
		cloud_mask = smoothstep(cover, cover + soft, dens);
		cloud_mask *= smoothstep(0.0, 0.25, life);
		cloud_mask *= smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.55, 0.9, h));

		vec3 ccol = mix(cloud_dark_color, cloud_light_color, clamp(around * 0.9 + c * 0.35, 0.0, 1.0));
		col = mix(col, ccol, cloud_mask * cloud_opacity);
	}

	// ----- Stars (hidden behind clouds, washed out by the glow, denser in the milky way) -----
	float star_vis = sky_vis * glow_mask * (1.0 - cloud_mask * cloud_opacity);
	float band_boost = 1.0 + band * 1.5;
	vec3 stars = star_layer(dir, small_star_scale, small_star_density, small_star_size, false, t) * small_star_brightness * band_boost;
	stars += star_layer(dir, sparkle_star_scale, sparkle_star_density, sparkle_star_size, true, t) * sparkle_brightness;
	col += stars * star_vis;

	// ----- Shooting stars -----
	float sh = shooting(dir, shoot_period_a, 0.0, 1.0, t)
			 + shooting(dir, shoot_period_b, 0.37, 2.0, t)
			 + shooting(dir, shoot_period_c, 0.71, 3.0, t);
	col += shoot_color * sh * shoot_strength * sky_vis;

	COLOR = col;
}
