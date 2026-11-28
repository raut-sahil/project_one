shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;

// Base gradient
uniform vec3 bottom_color : source_color;
uniform vec3 top_color : source_color;

// Color variations and noise
uniform vec3 color_variation_1 : source_color;
uniform sampler2D noise_variation_1;
uniform float Noise1Scale = 20.0;

uniform vec3 color_variation_2 : source_color;
uniform sampler2D noise_variation_2;
uniform float Noise2Scale = 20.0;

// Wind & displacement
uniform float windSpeed = 0.005;
uniform float windDis = 0.2;
uniform float noiseStrength = 0.5;
uniform float displaceStrength = 3.0;

// Wind noise texture
uniform sampler2D wind_noise;
uniform float windNoiseScale = 20.0;
uniform vec2 windNoisePanSpeed = vec2(0.03, 0.03);
uniform float noiseFloor = 0.3;
uniform float wind_noise_scale_strength = 0.2;

// Wind Shadow
uniform vec3 wind_shadow_color : source_color = vec3(0.0, 0.2, 0.0);
uniform float wind_shadow_strength = 0.4;
uniform float flatten_shadow_strength = 0.7;
uniform float wind_shadow_displacement_threshold = 0.15;
uniform float wind_shadow_smoothing = 0.3;

// Flattening
uniform float flatten_radius = 0.75;
uniform float flatten_strength = 3.0;
uniform float flatten_floor = 0.3;
uniform float grass_hole_radius = 2.5;
uniform float grass_hole_softness = 0.25;

// Noise-based vertical scale
uniform float combined_noise_min_scale = 0.5;
uniform float combined_noise_max_scale = 1.5;
uniform bool invert_combined_noise = false;

// Rest pose (keeps blades from ever being straight)
uniform float base_lean = 0.15;                       // how far tips lean at rest
uniform float base_lean_random : hint_range(0.0, 1.0) = 0.5;  // per-blade variation
uniform float wind_min_fraction : hint_range(0.0, 1.0) = 0.35; // wind never fully calms

// Debug toggles
uniform bool debug_show_wind_noise = false;
uniform bool debug_show_combined_noise = false;

uniform float ambient_floor = 0.15;
uniform vec3 shadow_ambient : source_color = vec3(0.38, 0.45, 0.58);  // color of grass in shadow
uniform float light_strength = 0.7; 

global uniform vec3 player_pos;
uniform float push_strength = 0.6;

varying vec2 v_pack;

void vertex() {
    vec3 worldPos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
    vec3 instance_world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

    // Combined noise from two textures
    vec2 uv1 = worldPos.xz / Noise1Scale;
    vec2 uv2 = worldPos.xz / Noise2Scale;
    float noise1 = texture(noise_variation_1, uv1).r;
    float noise2 = texture(noise_variation_2, uv2).r;
    float combinedNoise = clamp((0.5 + noise1) * noise2, 0.0, 1.0);
    if (invert_combined_noise) {
        combinedNoise = 1.0 - combinedNoise;
    }

    // Panning wind noise for vertical scale influence
    vec2 windNoiseUV = instance_world_origin.xz / windNoiseScale + windNoisePanSpeed * TIME;
    float windNoiseVal = texture(wind_noise, windNoiseUV).r;
    float windVerticalOffset = mix(-wind_noise_scale_strength, wind_noise_scale_strength, windNoiseVal);

    // Final noise-based vertical scale
    float verticalScaleNoise = mix(combined_noise_min_scale, combined_noise_max_scale, 1.0 - combinedNoise);
    float finalVerticalScale = verticalScaleNoise + windVerticalOffset;

    // Flattening (distance measured on the ground plane from the blade root)
	vec3 diff = instance_world_origin - player_pos;
	float distToImpact = length(diff.xz);
	float flattenFactor = clamp(1.0 - (distToImpact / flatten_radius), 0.0, 1.0);
	flattenFactor = smoothstep(0.0, 1.0, flattenFactor);          // soft edge
	float flattenAmount = clamp(flattenFactor * flatten_strength, 0.0, 1.0);
	v_pack.x = flattenAmount;

	// Squash height
	float flattenScale = mix(1.0, flatten_floor, flattenAmount);
	finalVerticalScale *= flattenScale;
	VERTEX.y *= finalVerticalScale;

	// Bend away from the player, more at the tip than the base
	float tipWeight = 1.0 - clamp(UV.y, 0.0, 1.0);
	vec3 pushDirWorld = normalize(vec3(diff.x, 0.0, diff.z) + vec3(0.0001));
	vec3 pushDirLocal = normalize((inverse(MODEL_MATRIX) * vec4(pushDirWorld, 0.0)).xyz);
	VERTEX += pushDirLocal * flattenAmount * push_strength * tipWeight;

    // ---------- Rest lean: every blade is permanently curved ----------
    float tipW = 1.0 - clamp(UV.y, 0.0, 1.0);
    float curve = tipW * tipW;                         // curves instead of shearing flat

    float r1 = fract(sin(dot(instance_world_origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
    float r2 = fract(r1 * 7.31 + 0.17);
    float leanAngle = r1 * 6.28318;
    vec3 leanDir = vec3(cos(leanAngle), 0.0, sin(leanAngle));   // local space, random per blade
    float leanAmt = base_lean * mix(1.0 - base_lean_random, 1.0 + base_lean_random, r2);
    VERTEX += leanDir * leanAmt * curve;

    // ---------- Wind sway ----------
    float shapedNoise = 0.0;
    float bias = windNoiseVal - 0.5;
    if (bias < 0.0) {
        shapedNoise = mix(0.0, noiseFloor - 0.5, -bias * 2.0);
    } else {
        shapedNoise = bias * bias * 2.0;
    }

    float windResponse = 1.0 - flattenAmount;
    float instanceWindDis = windDis * (1.0 + shapedNoise * displaceStrength) * windResponse;
    v_pack.y = instanceWindDis;

    // Stable phase: noise offsets the phase instead of scaling TIME, so it never jumps
    float phase = TIME * windSpeed + windNoiseVal * 6.28318;
    float gust = 0.5 + 0.5 * sin(phase);               // 0..1, never negative
    gust = mix(wind_min_fraction, 1.0, gust);          // never fully calm

    vec2 windDir = length(windNoisePanSpeed) < 0.001 ? vec2(1.0, 0.0) : normalize(windNoisePanSpeed);
    vec3 windWorld = vec3(windDir.x, 0.0, windDir.y);
    vec3 windLocal = normalize((inverse(MODEL_MATRIX) * vec4(windWorld, 0.0)).xyz);

    VERTEX += windLocal * gust * instanceWindDis * curve;
}

void fragment() {
	vec3 worldPos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
float wind_displacement_strength = v_pack.y;
float flatten_amount_for_overlay = v_pack.x;

    float heightFactor = clamp(UV.y, 0.0, 1.0);

    if (debug_show_combined_noise) {
	    float n1 = texture(noise_variation_1, worldPos.xz / Noise1Scale).r;
	    float n2 = texture(noise_variation_2, worldPos.xz / Noise2Scale).r;
	    float cn = clamp((0.5 + n1) * n2, 0.0, 1.0);
	    if (invert_combined_noise) {
	        cn = 1.0 - cn;
	    }
	    ALBEDO = vec3(cn);
    } else if (debug_show_wind_noise) {
        vec2 noiseUV = worldPos.xz / windNoiseScale + windNoisePanSpeed * TIME;
        float noiseVal = texture(wind_noise, noiseUV).r;
        ALBEDO = vec3(noiseVal);
    } else {
        vec3 baseGradient = mix(top_color, bottom_color, heightFactor);

        vec3 altGradient1 = mix(color_variation_1, bottom_color, heightFactor);
        float blendVal1 = texture(noise_variation_1, worldPos.xz / Noise1Scale).r;
        vec3 firstBlend = mix(baseGradient, altGradient1, blendVal1);

        vec3 altGradient2 = mix(color_variation_2, bottom_color, heightFactor);
        float blendVal2 = texture(noise_variation_2, worldPos.xz / Noise2Scale).r;
        vec3 finalBlend = mix(firstBlend, altGradient2, blendVal2);

        float noiseFactor = texture(wind_noise, worldPos.xz / windNoiseScale).r;
        finalBlend *= mix(0.9, 1.1, noiseFactor);

        float displace_fade = smoothstep(
            wind_shadow_displacement_threshold,
            wind_shadow_displacement_threshold + wind_shadow_smoothing,
            wind_displacement_strength
        );

        float flatten_fade = smoothstep(0.0, 1.0, flatten_amount_for_overlay);
        float total_overlay_strength = clamp(
            displace_fade * wind_shadow_strength +
            flatten_fade * flatten_shadow_strength,
            0.0, 1.0
        );

        vec3 tint = mix(vec3(1.0), wind_shadow_color, total_overlay_strength);
        finalBlend = mix(finalBlend, finalBlend * tint, total_overlay_strength);

        ALBEDO = finalBlend;
		AO_LIGHT_AFFECT = 0.0;
		EMISSION = finalBlend * shadow_ambient * ambient_floor * 0.0;
    }

    if (!FRONT_FACING) {
        NORMAL = -NORMAL;
    }
}

void light() {
    float sun = clamp(dot(LIGHT_COLOR, vec3(0.333)), 0.0, 1.0);
    vec3 lit = LIGHT_COLOR * ATTENUATION * light_strength / PI;
    vec3 shade = shadow_ambient * sun * ambient_floor / PI;
    DIFFUSE_LIGHT += lit + shade * (1.0 - ATTENUATION);
}
