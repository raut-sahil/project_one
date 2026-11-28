shader_type sky;

// ---------- Gradient ----------
uniform vec3 zenith_color : source_color = vec3(0.20, 0.52, 0.92);
uniform vec3 mid_color : source_color = vec3(0.45, 0.75, 0.98);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 ground_color : source_color = vec3(0.55, 0.70, 0.78);
uniform float gradient_power = 0.55;
uniform float horizon_band = 0.18;

// ---------- Sun ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);   // direction TOWARD the sun
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.85);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.85, 0.55);
uniform float sun_size = 0.035;
uniform float sun_glow_power = 24.0;
uniform float sun_glow_strength = 0.55;

// ---------- Clouds ----------
uniform sampler2D cloud_noise : repeat_enable, filter_linear;   // use cloud_noise.png
uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow_color : source_color = vec3(0.68, 0.78, 0.92);
uniform float cloud_scale = 0.9;
uniform vec2 cloud_speed = vec2(0.004, 0.0015);
uniform float cloud_height_bias = 0.25;
uniform float rim_offset = 0.03;
uniform float cloud_fade_start = 0.02;
uniform float cloud_fade_end = 0.30;

// ---------- Cloud life cycle (disintegrate, fade, reform) ----------
uniform float cover_alive = 0.46;          // threshold when a cloud is fully formed (lower = fuller)
uniform float cover_dead = 0.74;           // threshold when it has dissolved away
uniform float cloud_softness = 0.04;       // edge softness of a healthy cloud
uniform float dying_softness = 0.18;       // edges get wispy and faded while dissolving
uniform float life_speed = 0.05;           // cycle speed, lower = slower
uniform float life_region_scale = 0.18;    // size of regions that live and die together
uniform float erosion_amount = 0.35;       // fine detail eats the cloud apart as it dies

float noise_sample(vec2 uv) {
	return texture(cloud_noise, uv).r * 0.7 + texture(cloud_noise, uv * 2.3 + 0.37).r * 0.3;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	vec3 sd = normalize(sun_dir);

	// ----- Base gradient -----
	vec3 col;
	if (h >= 0.0) {
		float t = pow(clamp(h, 0.0, 1.0), gradient_power);
		col = mix(mid_color, zenith_color, smoothstep(0.2, 1.0, t));
		col = mix(horizon_color, col, smoothstep(0.0, horizon_band, h));
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, -0.25, h));
	}

	// ----- Sun -----
	float sdot = dot(dir, sd);
	float glow = pow(max(sdot, 0.0), sun_glow_power) * sun_glow_strength;
	col = mix(col, sun_glow_color, clamp(glow, 0.0, 1.0));
	float disc_cos = cos(sun_size);
	col = mix(col, sun_color, smoothstep(disc_cos, disc_cos + 0.0006, sdot));

	// ----- Clouds -----
	if (h > cloud_fade_start) {
		vec2 uv = dir.xz / (h + cloud_height_bias) * cloud_scale + TIME * cloud_speed;

		// Each region of sky has its own phase, so clouds do not all vanish at once.
		// The phase map drifts with the clouds, so a cloud keeps its own life cycle.
		float phase = texture(cloud_noise, uv * life_region_scale + 0.61).r;
		float life = 0.5 + 0.5 * sin(TIME * life_speed * 6.2831 + phase * 12.566);   // 1 = alive, 0 = gone
		life = smoothstep(0.0, 1.0, life);

		float c = noise_sample(uv);
		float c2 = noise_sample(uv + normalize(sd.xz + vec2(0.0001)) * rim_offset);

		// Fine detail pulls the density down as the cloud dies, so it breaks into pieces
		float detail = texture(cloud_noise, uv * 5.0 + 0.2).r;
		float erosion = (1.0 - life) * erosion_amount * detail;

		float cover = mix(cover_dead, cover_alive, life);
		float soft = mix(dying_softness, cloud_softness, life);

		float dens = c - erosion;
		float dens2 = c2 - erosion;
		float mask = smoothstep(cover, cover + soft, dens);

		// Fade out near the end of its life
		mask *= smoothstep(0.0, 0.25, life);

		// Sunlit rim: the cloud is thinner on its sun-facing edge
		float rim = clamp((dens - dens2) * 12.0 + 0.5, 0.0, 1.0);
		vec3 ccol = mix(cloud_shadow_color, cloud_color, smoothstep(0.35, 0.65, rim));
		ccol = mix(ccol, sun_glow_color, clamp(glow * 0.4, 0.0, 0.5));

		float fade = smoothstep(cloud_fade_start, cloud_fade_end, h);
		col = mix(col, ccol, mask * fade);
	}

	COLOR = col;
}
