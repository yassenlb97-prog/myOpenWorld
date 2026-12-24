shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Web (Compatibility renderer) water surface. Same look and wave motion as
// water_realistic.gdshader, but it does not sample the scene depth texture,
// which is not reliable on every WebGL 2 device. Depth tint is approximated
// from the camera distance instead.

uniform vec4 shallow_color : source_color = vec4(0.12, 0.50, 0.48, 1.0);
uniform vec4 deep_color : source_color = vec4(0.025, 0.19, 0.33, 1.0);
uniform vec4 foam_color : source_color = vec4(0.90, 0.95, 0.97, 1.0);

uniform float wave_scale = 1.0;
uniform float wave_speed = 1.0;
uniform float wave_strength = 1.0;
uniform float foam_width = 2.0;
uniform float depth_tint_distance = 3.8;
uniform float roughness_min = 0.07;
uniform float roughness_max = 0.26;
uniform float wetness = 0.0;
uniform float rain_amount = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

float wave_height(vec2 p, float t) {
	float h = 0.0;
	h += sin(dot(p, vec2(0.86, 0.51)) * 0.085 + t * 0.72) * 0.55;
	h += sin(dot(p, vec2(-0.42, 0.91)) * 0.17 + t * 1.05) * 0.28;
	h += sin(dot(p, vec2(0.95, -0.31)) * 0.33 - t * 1.40) * 0.12;
	h += sin(dot(p, vec2(-0.70, -0.71)) * 0.61 + t * 1.90) * 0.05;
	return h * wave_strength;
}

vec2 wave_slope(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(0.86, 0.51) * cos(dot(p, vec2(0.86, 0.51)) * 0.38 + t * 1.15) * 0.070;
	g += vec2(-0.42, 0.91) * cos(dot(p, vec2(-0.42, 0.91)) * 0.71 + t * 1.55) * 0.060;
	g += vec2(0.95, -0.31) * cos(dot(p, vec2(0.95, -0.31)) * 1.43 - t * 2.20) * 0.044;
	g += vec2(-0.70, -0.71) * cos(dot(p, vec2(-0.70, -0.71)) * 2.65 + t * 2.90) * 0.036;
	return g;
}

vec2 wave_slope_detail(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(0.62, -0.78) * cos(dot(p, vec2(0.62, -0.78)) * 1.95 + t * 2.45) * 0.030;
	g += vec2(-0.91, -0.41) * cos(dot(p, vec2(-0.91, -0.41)) * 3.20 - t * 3.10) * 0.022;
	g += vec2(0.25, 0.97) * cos(dot(p, vec2(0.25, 0.97)) * 4.80 + t * 3.85) * 0.016;
	return g;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float swell = wave_height(world.xz * wave_scale, t) * 0.42;
	VERTEX.y += swell;
	v_world_pos = world + vec3(0.0, swell, 0.0);
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p = v_world_pos.xz * wave_scale;
	float cam_dist = length(VERTEX);

	vec2 g = wave_slope(p, t);
	float detail_fade = 1.0 / (1.0 + cam_dist * 0.012);
	g += wave_slope_detail(p, t) * (0.55 + 0.35 * detail_fade);

	vec2 drift_a = vec2(t * 0.35, -t * 0.28);
	float n0 = noise2(p * 1.7 + drift_a);
	float nx = noise2((p + vec2(0.15, 0.0)) * 1.7 + drift_a);
	float nz = noise2((p + vec2(0.0, 0.15)) * 1.7 + drift_a);
	g += vec2(n0 - nx, n0 - nz) * 0.52 * detail_fade;

	vec2 drift_b = vec2(-t * 0.46, t * 0.39);
	float m0 = noise2(p * 3.4 + drift_b);
	float mx = noise2((p + vec2(0.09, 0.0)) * 3.4 + drift_b);
	float mz = noise2((p + vec2(0.0, 0.09)) * 3.4 + drift_b);
	g += vec2(m0 - mx, m0 - mz) * 0.34 * detail_fade * detail_fade;

	g *= wave_strength * mix(1.0, 0.45, smoothstep(120.0, 900.0, cam_dist));

	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Fake depth: shallow near the camera and along the shoreline wind, deeper
	// as the lake opens up into the distance. Keeps the water teal, not white.
	float shore_bias = noise2(p * 0.09 + vec2(11.0, 7.0)) * 18.0;
	float depth_factor = 1.0 - exp(-max(cam_dist - 6.0 + shore_bias, 0.0) / 90.0);
	vec3 body = mix(shallow_color.rgb, deep_color.rgb, depth_factor);
	body *= mix(1.0, 0.84, clamp(wetness, 0.0, 1.0));

	vec3 camera_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 view_dir = normalize(camera_pos - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(n, view_dir), 0.0, 1.0), 5.0);
	body = mix(body, body * 0.76 + vec3(0.050, 0.095, 0.130), fresnel * 0.40);

	// Light crest foam and rain pitting.
	float crest = smoothstep(0.78, 0.98, noise2(p * 0.55 + vec2(t * 0.22, t * 0.17)));
	float foam = clamp(crest * 0.10, 0.0, 1.0);
	float rain_pit = smoothstep(0.62, 0.82, noise2(p * 7.0 + vec2(t * 3.1, -t * 2.4)) * noise2(p * 11.0 - vec2(t * 2.2, t * 2.9)));
	foam = clamp(foam + rain_amount * rain_pit * 0.22 * (0.25 + 0.75 * depth_factor), 0.0, 1.0);
	foam *= 1.0 - smoothstep(120.0, 360.0, cam_dist);

	float base_rough = mix(roughness_min, roughness_max, depth_factor);
	float reflect_rough = mix(base_rough, max(roughness_min * 0.50, 0.022), clamp(fresnel * 1.15 + 0.18, 0.0, 1.0));
	reflect_rough += clamp(wetness, 0.0, 1.0) * 0.015 + foam * 0.40;

	ALBEDO = mix(body, foam_color.rgb, foam);
	ROUGHNESS = clamp(reflect_rough, 0.02, 1.0);
	SPECULAR = 0.92;
	METALLIC = 0.0;
}
