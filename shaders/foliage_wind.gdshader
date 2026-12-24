shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Vertex-colored foliage material with root-anchored wind sway, branch sway,
// leaf flutter, and soft colour variation across canopies and meadows.
// Mesh vertex colors store: R = leaf mask, G = sway weight, B = colour tint.
// Animation uniforms u_time and u_wind_dir are shared with the ocean shaders
// and pushed every frame by WeatherSystem.gd.
uniform vec4 trunk_color : source_color = vec4(0.24, 0.17, 0.11, 1.0);
uniform vec4 leaf_color : source_color = vec4(0.08, 0.19, 0.08, 1.0);
uniform vec4 leaf_tip_color : source_color = vec4(0.20, 0.33, 0.12, 1.0);
uniform float u_time = 0.0;
uniform vec2 u_wind_dir = vec2(0.82, 0.57);
uniform float u_gust = 1.0;
uniform float wind_strength = 0.35;
uniform float wind_speed = 1.0;
uniform float wetness = 0.0;
uniform float leaf_roughness = 0.86;

varying float v_leaf;
varying float v_tint;
varying vec3 v_world_pos;

void vertex() {
	float leaf = COLOR.r;
	float sway = COLOR.g;
	float tint = COLOR.b;
	v_leaf = leaf;
	v_tint = tint;

	vec3 origin = MODEL_MATRIX[3].xyz;
	float t = u_time * wind_speed;
	float phase = dot(origin.xz, vec2(0.071, 0.113)) + t;
	// Three wind frequencies: slow rolling gust, branch sway, and quick shiver.
	float gust = 0.62 + 0.38 * sin(u_time * 0.31 + origin.x * 0.011 + origin.z * 0.009);
	float slow_wave = sin(phase * 0.61 + origin.x * 0.017 + 1.1) * 0.40;
	float main_wave = sin(phase) * 0.42;
	float shiver = sin(phase * 2.17 + 1.3) * 0.18;
	float wave = (slow_wave + main_wave + shiver) * gust;

	// Roots stay locked to the ground: sway grows from the trunk base upward.
	float smooth_sway = smoothstep(0.0, 1.0, sway);
	float root_lock = smoothstep(0.0, 0.7, VERTEX.y);
	float bend = wave * wind_strength * smooth_sway * (0.35 + 0.65 * smooth_sway) * root_lock * u_gust;

	// Rotate the world wind direction into the instance's local space.
	vec3 wdir = vec3(u_wind_dir.x, 0.0, u_wind_dir.y);
	vec3 local_wind = vec3(
		dot(MODEL_MATRIX[0].xyz, wdir),
		0.0,
		dot(MODEL_MATRIX[2].xyz, wdir)
	);
	float wind_len = length(local_wind);
	if (wind_len > 0.0001) {
		local_wind /= wind_len;
		VERTEX.xz += local_wind.xz * bend;
	}

	// Small per-leaf flutter, strongest at branch tips and grass blades.
	float flutter_a = sin(t * 2.6 + origin.x * 0.9 + origin.z * 1.1 + VERTEX.y * 2.3);
	float flutter_b = sin(t * 4.1 + origin.x * 1.7 - origin.z * 0.6 + VERTEX.y * 3.7);
	float flutter = flutter_a * 0.62 + flutter_b * 0.38;
	VERTEX += NORMAL * flutter * 0.034 * leaf * smooth_sway * wind_strength * root_lock;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Soft canopy-scale colour drift plus fine leaf-to-leaf variation.
	float canopy_patch = sin(v_world_pos.x * 0.19 + sin(v_world_pos.z * 0.14) * 2.1) * 0.5 + 0.5;
	float fine_patch = sin(v_world_pos.x * 1.31 + v_world_pos.z * 1.73 + v_world_pos.y * 0.83) * 0.5 + 0.5;
	float tint_var = clamp(v_tint + (canopy_patch - 0.5) * 0.34 + (fine_patch - 0.5) * 0.12, 0.0, 1.0);

	vec3 leaf_col = mix(leaf_color.rgb, leaf_tip_color.rgb, tint_var);
	// Sun-warmed highlights and cooler shaded pockets across larger canopies.
	leaf_col = mix(leaf_col, leaf_col * vec3(1.14, 1.06, 0.84), smoothstep(0.56, 0.88, canopy_patch) * 0.30);
	leaf_col = mix(leaf_col, leaf_col * vec3(0.82, 0.94, 1.02), smoothstep(0.58, 0.90, fine_patch) * 0.20);
	leaf_col *= 0.90 + 0.20 * fine_patch;

	vec3 trunk = trunk_color.rgb * (0.76 + 0.44 * clamp(v_tint, 0.0, 1.0));
	float leaf_mask = smoothstep(0.35, 0.65, v_leaf);
	float wet = clamp(wetness, 0.0, 1.0);

	// Subtle stylized rim light from fresnel for a soft semi-realistic edge.
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 rim_col = mix(leaf_col, vec3(0.82, 0.88, 0.78), 0.35) * rim * leaf_mask * 0.16;

	ALBEDO = mix(trunk, leaf_col, leaf_mask) * mix(1.0, 0.78, wet);
	EMISSION = rim_col * (0.6 + 0.4 * wet);
	ROUGHNESS = clamp(mix(0.94, leaf_roughness, leaf_mask) - wet * 0.24, 0.18, 1.0);
	SPECULAR = 0.28 + wet * 0.26;
	METALLIC = 0.0;
	BACKLIGHT = leaf_col * leaf_mask * 0.17;
}
