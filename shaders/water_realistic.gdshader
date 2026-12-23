shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Opaque water surface with layered waves, depth tint, deep shoreline foam,
// strong grazing reflections for sunset/moonlight, and SSR support.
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

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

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

// Broad swell gradient.
vec2 wave_slope(vec2 p, float t) {
	vec2 g = vec2(0.0);
	g += vec2(0.86, 0.51) * cos(dot(p, vec2(0.86, 0.51)) * 0.38 + t * 1.15) * 0.070;
	g += vec2(-0.42, 0.91) * cos(dot(p, vec2(-0.42, 0.91)) * 0.71 + t * 1.55) * 0.060;
	g += vec2(0.95, -0.31) * cos(dot(p, vec2(0.95, -0.31)) * 1.43 - t * 2.20) * 0.044;
	g += vec2(-0.70, -0.71) * cos(dot(p, vec2(-0.70, -0.71)) * 2.65 + t * 2.90) * 0.036;
	return g;
}

// Second, faster layer of crossing wavelets with a different heading.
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

	// Layered moving normals: swell + crossing wavelets + two noise fields.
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

	// Flatness fades far-away slopes to stop normal aliasing at the horizon.
	float far_flat = 1.0 / (1.0 + cam_dist * 0.0045);
	g *= wave_strength * mix(1.0, 0.45, smoothstep(120.0, 900.0, cam_dist));

	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Reconstruct the distance of the opaque scene behind this water pixel.
	float raw_depth = texture(depth_texture, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	scene_view.xyz /= scene_view.w;
	float scene_dist = -scene_view.z;
	float frag_dist = -VERTEX.z;
	float depth_diff = max(scene_dist - frag_dist, 0.0);
	if (scene_dist <= 0.01) {
		depth_diff = 80.0;
	}

	float depth_factor = 1.0 - exp(-depth_diff / max(depth_tint_distance, 0.01));
	vec3 body = mix(shallow_color.rgb, deep_color.rgb, depth_factor);

	// Rain slightly darkens the surface.
	body *= mix(1.0, 0.84, clamp(wetness, 0.0, 1.0));

	// Fresnel pushes grazing angles toward brighter sky reflections.
	vec3 camera_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 view_dir = normalize(camera_pos - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(n, view_dir), 0.0, 1.0), 5.0);
	body = mix(body, body * 0.76 + vec3(0.050, 0.095, 0.130), fresnel * 0.40);

	// Deep shoreline foam: foam bands reach further out into the shallows.
	float shore_noise = noise2(p * 0.85 + vec2(t * 0.25, -t * 0.18));
	float foam_reach = foam_width * (1.15 + 0.55 * shore_noise);
	float shoreline = 1.0 - smoothstep(0.0, foam_reach, depth_diff);
	float foam_pattern = 0.56 + 0.44 * sin(depth_diff * 4.2 - t * 2.1 + shore_noise * 6.2831);
	float foam = shoreline * smoothstep(0.08, 0.68, foam_pattern);
	// Bright leading edge right at the shore.
	foam = max(foam, (1.0 - smoothstep(0.0, foam_width * 0.42, depth_diff)) * 0.92);
	// A second broken line of foam a little further into the lake.
	float band_pos = foam_width * (0.78 + 0.30 * shore_noise);
	float second_band = exp(-pow((depth_diff - band_pos) / max(foam_width * 0.20, 0.05), 2.0));
	second_band *= smoothstep(0.35, 0.72, noise2(p * 1.25 - vec2(t * 0.20, t * 0.16)));
	foam = max(foam, second_band * 0.52);

	// A little crest foam and rain pitting.
	float crest = smoothstep(0.78, 0.98, noise2(p * 0.55 + vec2(t * 0.22, t * 0.17)));
	foam = clamp(foam + crest * depth_factor * 0.11, 0.0, 1.0);
	float rain_pit = smoothstep(0.62, 0.82, noise2(p * 7.0 + vec2(t * 3.1, -t * 2.4)) * noise2(p * 11.0 - vec2(t * 2.2, t * 2.9)));
	foam = clamp(foam + rain_amount * rain_pit * 0.22 * (0.25 + 0.75 * depth_factor), 0.0, 1.0);

	// Fade shoreline foam far away so the horizon stays clean.
	foam *= 1.0 - smoothstep(120.0, 360.0, cam_dist);

	// Low roughness + high specular at grazing angles gives crisp sun and moon
	// glitter paths on the water, which SSR and the procedural sky pick up.
	float base_rough = mix(roughness_min, roughness_max, depth_factor);
	float reflect_rough = mix(base_rough, max(roughness_min * 0.50, 0.022), clamp(fresnel * 1.15 + 0.18, 0.0, 1.0));
	reflect_rough += clamp(wetness, 0.0, 1.0) * 0.015 + (1.0 - far_flat) * 0.055 + foam * 0.40;

	ALBEDO = mix(body, foam_color.rgb, foam);
	ROUGHNESS = clamp(reflect_rough, 0.02, 1.0);
	SPECULAR = 0.92;
	METALLIC = 0.0;
}
