shader_type sky;

uniform vec4 sky_top_color : source_color = vec4(0.2, 0.5, 1.0, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform vec4 sky_bottom_color : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float sun_size : hint_range(0.0, 1.0) = 0.08;
uniform float sun_blur : hint_range(0.0, 1.0) = 0.05;

// Clouds
uniform vec4 cloud_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.5, 0.6, 0.8, 1.0);
uniform float cloud_speed : hint_range(0.0, 1.0) = 0.05;
uniform float cloud_scale : hint_range(1.0, 100.0) = 15.0;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.5;

float rand(vec2 co) {
    return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = rand(i);
    float b = rand(i + vec2(1.0, 0.0));
    float c = rand(i + vec2(0.0, 1.0));
    float d = rand(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
    vec3 view = EYEDIR;
    float v_y = view.y;
    
    // Sky gradient
    float t = clamp(v_y * 0.5 + 0.5, 0.0, 1.0);
    vec3 col = mix(sky_horizon_color.rgb, sky_top_color.rgb, t);
    
    // Bottom horizon
    float h = smoothstep(0.1, -0.3, v_y);
    col = mix(col, sky_bottom_color.rgb, h * 0.5);
    
    // Sun
    float sun_dot = dot(view, LIGHT0_DIRECTION);
    float sun = smoothstep(1.0 - sun_size - sun_blur, 1.0 - sun_size, sun_dot);
    float glow = pow(max(0.0, sun_dot), 8.0) * 0.3;
    col += (sun + glow) * sun_color.rgb * LIGHT0_ENERGY;
    
    // Clouds
    if (v_y < 0.3) {
        vec2 uv = view.xz / (v_y + 0.1);
        float time = TIME * cloud_speed;
        vec2 move_uv = uv / cloud_scale + vec2(time, time * 0.3);
        
        float n = noise(move_uv);
        n += noise(move_uv * 2.0) * 0.5;
        n = n / 1.5;
        
        float cloud = smoothstep(0.4, 0.7, n * cloud_amount);
        cloud *= smoothstep(0.3, 0.0, v_y);
        
        vec3 c_col = mix(cloud_shadow_color.rgb, cloud_color.rgb, 0.7);
        col = mix(col, c_col, cloud);
    }
    
    COLOR = col;
}