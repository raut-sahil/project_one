shader_type sky;

// ---------- Gradient ----------
uniform vec3 zenith_color : source_color = vec3(0.20, 0.52, 0.92);
uniform vec3 mid_color : source_color = vec3(0.45, 0.75, 0.98);
uniform vec3 horizon_color : source_color = vec3(0.86, 0.95, 1.0);
uniform vec3 ground_color : source_color = vec3(0.55, 0.70, 0.78);
uniform float gradient_power = 0.55;
uniform float horizon_band = 0.18;        // how wide the pale horizon haze is

// ---------- Sun ----------
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);   // direction TOWARD the sun (match water shader)
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.85);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.85, 0.55);
uniform float sun_size = 0.035;           // radians-ish, disc radius
uniform float sun_glow_power = 24.0;
uniform float sun_glow_strength = 0.55;

// ---------- Clouds ----------
uniform sampler2D cloud_noise : repeat_enable, filter_linear;   // seamless NoiseTexture2D
uniform vec3 cloud_color : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow_color : source_color = vec3(0.68, 0.78, 0.92);
uniform float cloud_scale = 0.9;
uniform vec2 cloud_speed = vec2(0.004, 0.0015);
uniform float cloud_cover = 0.52;         // higher = fewer clouds
uniform float cloud_softness = 0.04;      // small = crisp toon edge
uniform float cloud_height_bias = 0.25;   // flattens clouds toward the horizon
uniform float rim_offset = 0.03;          // thickness of the sunlit edge
uniform float cloud_fade_start = 0.02;
uniform float cloud_fade_end = 0.30;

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

	// ----- Sun glow and disc -----
	float sdot = dot(dir, sd);
	float glow = pow(max(sdot, 0.0), sun_glow_power) * sun_glow_strength;
	col = mix(col, sun_glow_color, clamp(glow, 0.0, 1.0));

	float disc_cos = cos(sun_size);
	float disc = smoothstep(disc_cos, disc_cos + 0.0006, sdot);
	col = mix(col, sun_color, disc);

	// ----- Toon clouds -----
	if (h > cloud_fade_start) {
		vec2 uv = dir.xz / (h + cloud_height_bias) * cloud_scale + TIME * cloud_speed;
		float c = texture(cloud_noise, uv).r * 0.7 + texture(cloud_noise, uv * 2.3 + 0.37).r * 0.3;
		float mask = smoothstep(cloud_cover, cloud_cover + cloud_softness, c);

		// Sample slightly toward the sun: the thinner side facing the sun gets lit
		vec2 sun_off = normalize(sd.xz + vec2(0.0001)) * rim_offset;
		float c2 = texture(cloud_noise, uv + sun_off).r * 0.7 + texture(cloud_noise, (uv + sun_off) * 2.3 + 0.37).r * 0.3;
		float lit = smoothstep(cloud_cover, cloud_cover + cloud_softness, c2);
		float shade = clamp(mask - lit * 0.0, 0.0, 1.0);

		// Where the offset sample is lower than the cloud, it is a sunlit rim
		float rim = clamp((c - c2) * 12.0 + 0.5, 0.0, 1.0);
		vec3 ccol = mix(cloud_shadow_color, cloud_color, smoothstep(0.35, 0.65, rim));

		// Brighter clouds around the sun
		ccol = mix(ccol, sun_glow_color, clamp(glow * 0.4, 0.0, 0.5));

		float fade = smoothstep(cloud_fade_start, cloud_fade_end, h);
		col = mix(col, ccol, shade * fade);
	}

	COLOR = col;
}
