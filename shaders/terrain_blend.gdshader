shader_type spatial;
render_mode world_vertex_coords, cull_back, diffuse_burley, specular_schlick_ggx;

// Procedural triplanar terrain material. No textures are required.
uniform vec4 grass_color : source_color = vec4(0.20, 0.30, 0.10, 1.0);
uniform vec4 grass_dry_color : source_color = vec4(0.42, 0.39, 0.19, 1.0);
uniform vec4 dirt_color : source_color = vec4(0.32, 0.22, 0.14, 1.0);
uniform vec4 mud_color : source_color = vec4(0.13, 0.095, 0.065, 1.0);
uniform vec4 rock_color : source_color = vec4(0.36, 0.345, 0.33, 1.0);
uniform vec4 rock_dark_color : source_color = vec4(0.17, 0.17, 0.18, 1.0);
uniform vec4 snow_color : source_color = vec4(0.86, 0.90, 0.96, 1.0);
uniform vec4 snow_shadow_color : source_color = vec4(0.55, 0.66, 0.82, 1.0);

uniform float water_level = 0.0;
uniform float mud_height = 2.2;
uniform float snow_height = 68.0;
uniform float snow_fade = 16.0;
uniform float wetness = 0.0;
uniform float detail_normal_strength = 0.6;
uniform float rock_slope_start = 0.27;
uniform float rock_slope_end = 0.39;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.5 * value_noise(p);
	p = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 2.07 + vec2(13.7, 7.3);
	v += 0.3 * value_noise(p);
	p = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p * 2.03 + vec2(5.1, 19.4);
	v += 0.2 * value_noise(p);
	return v;
}

// Triplanar sampling keeps detail sharp on cliffs without UV stretching.
float tri_fbm(vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 0.0001);
	float nx = fbm2(p.zy * scale + vec2(11.3, 4.7));
	float ny = fbm2(p.xz * scale + vec2(3.1, 27.9));
	float nz = fbm2(p.xy * scale + vec2(19.2, 8.4));
	return nx * w.x + ny * w.y + nz * w.z;
}

float tri_noise(vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 0.0001);
	return value_noise(p.zy * scale + 11.3) * w.x
		+ value_noise(p.xz * scale + 27.9) * w.y
		+ value_noise(p.xy * scale + 8.4) * w.z;
}

float tri_micro(vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 0.0001);
	return value_noise(p.zy * scale + 3.7) * w.x
		+ value_noise(p.xz * scale + 17.2) * w.y
		+ value_noise(p.xy * scale + 31.5) * w.z;
}

void vertex() {
	v_world_pos = VERTEX;
	v_world_normal = normalize(NORMAL);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float slope = 1.0 - n.y;
	float height = v_world_pos.y;

	float macro = tri_fbm(v_world_pos, n, 0.028);
	float mid = tri_fbm(v_world_pos, n, 0.19);
	float fine = tri_fbm(v_world_pos, n, 1.35);
	// Subtle high-frequency grain: breaks up flat color on grass, rock and snow.
	float micro = tri_noise(v_world_pos, n, 7.5);
	float grain = tri_micro(v_world_pos, n, 21.0);

	// --- Grass: richer sunlit, shaded, dry and mossy patches ----------------
	float grass_variation = smoothstep(0.30, 0.72, macro);
	float grass_bloom = smoothstep(0.42, 0.82, fine * 0.55 + mid * 0.45);
	vec3 grass = mix(grass_color.rgb, grass_dry_color.rgb, grass_variation * 0.62);
	grass *= 0.70 + 0.34 * mid + 0.22 * fine;
	grass *= 0.88 + 0.22 * micro;
	grass = mix(grass, grass * vec3(0.78, 0.96, 0.74), grass_bloom * 0.42);
	grass = mix(grass, grass * vec3(1.16, 1.02, 0.72), (1.0 - grass_variation) * 0.24);
	grass *= 0.94 + 0.12 * grain;

	// --- Dirt patches and muddy shoreline -----------------------------------
	float dirt_patch = smoothstep(0.60, 0.74, macro * 0.65 + mid * 0.35);
	dirt_patch *= 1.0 - smoothstep(snow_height - 14.0, snow_height, height);
	float shore_band = 1.0 - smoothstep(water_level + mud_height * 0.35, water_level + mud_height + 2.0, height + (macro - 0.5) * 2.6);
	float mud_band = 1.0 - smoothstep(water_level + 0.15, water_level + 1.3, height + (mid - 0.5) * 0.7);
	vec3 dirt = mix(dirt_color.rgb, mud_color.rgb, smoothstep(0.35, 0.75, mid));
	dirt *= 0.78 + 0.40 * fine + 0.16 * mid + 0.08 * grain;
	float dirt_mask = clamp(dirt_patch * 0.80 + shore_band * 0.85, 0.0, 1.0);
	vec3 color = mix(grass, dirt, dirt_mask);
	color = mix(color, mud_color.rgb * (0.72 + 0.32 * mid), mud_band * 0.9);

	// --- Rock: sharper slope transition, strata and mineral grain -----------
	float rock_mask = smoothstep(rock_slope_start, rock_slope_end, slope + (mid - 0.5) * 0.055);
	float rock_bands = tri_fbm(vec3(v_world_pos.x, height * 2.6, v_world_pos.z), n, 0.085);
	vec3 rock = mix(rock_dark_color.rgb, rock_color.rgb, smoothstep(0.25, 0.72, rock_bands * 0.65 + fine * 0.35));
	rock *= 0.72 + 0.42 * fine + 0.15 * mid;
	rock *= 0.90 + 0.18 * micro;
	rock = mix(rock, rock * vec3(1.12, 1.04, 0.92), smoothstep(0.55, 0.85, rock_bands) * 0.30);
	color = mix(color, rock, rock_mask);

	// --- Snow: warmer sun crust, cooler blue hollows ------------------------
	float snow_mask = smoothstep(snow_height - snow_fade, snow_height + snow_fade * 0.4, height + (macro - 0.5) * 16.0);
	snow_mask *= 1.0 - smoothstep(0.38, 0.66, slope + (fine - 0.5) * 0.12) * 0.90;
	float snow_noise = tri_fbm(vec3(v_world_pos.x, height * 1.2, v_world_pos.z), n, 0.23);
	float snow_ridge = smoothstep(0.25, 0.80, snow_noise * 0.55 + fine * 0.35 + clamp((height - snow_height) / 24.0, 0.0, 1.0) * 0.25);
	vec3 snow = mix(snow_shadow_color.rgb, snow_color.rgb * vec3(1.03, 1.0, 0.95), snow_ridge);
	snow = mix(snow, snow_shadow_color.rgb * vec3(0.90, 0.96, 1.08), smoothstep(0.55, 0.82, 1.0 - snow_ridge) * 0.36);
	snow *= 0.95 + 0.10 * grain;
	color = mix(color, snow, clamp(snow_mask, 0.0, 1.0));

	// --- Wetness, puddles, and wet specular sheen ---------------------------
	float wet = clamp(wetness, 0.0, 1.0);
	// Wet shoreline band: rocks and sand near the waterline darken and gloss up.
	float shore_wet = (1.0 - smoothstep(water_level + 0.1, water_level + 2.0, height)) * (0.55 + 0.45 * wet);
	color *= mix(1.0, 0.58, shore_wet);
	color *= mix(1.0, 0.56, wet);

	float rough = 0.93;
	rough = mix(rough, 0.80, dirt_mask);
	rough = mix(rough, 0.55, mud_band);
	rough = mix(rough, 0.86, rock_mask);
	rough = mix(rough, 0.58, clamp(snow_mask, 0.0, 1.0));
	// Rain darkens the ground and pulls roughness down for a clear wet sheen.
	float wet_sheen = wet * (1.0 - 0.45 * snow_mask);
	rough = mix(rough, max(rough * 0.36, 0.12), wet_sheen);
	rough = mix(rough, 0.22, shore_wet * 0.85);
	rough = mix(rough, 0.30, wet * mud_band * 0.65);

	float puddle = wet * (1.0 - rock_mask) * (1.0 - smoothstep(0.30, 0.60, slope));
	puddle *= smoothstep(0.42, 0.66, macro) * smoothstep(water_level - 0.1, water_level + 2.0, height);
	rough = mix(rough, 0.045, puddle * 0.92);
	color *= mix(1.0, 0.70, puddle * wet);

	// --- Procedural micro normal --------------------------------------------
	float eps = 0.22;
	float b0 = tri_noise(v_world_pos, n, 2.2);
	float bx = tri_noise(v_world_pos + vec3(eps, 0.0, 0.0), n, 2.2);
	float by = tri_noise(v_world_pos + vec3(0.0, eps, 0.0), n, 2.2);
	float bz = tri_noise(v_world_pos + vec3(0.0, 0.0, eps), n, 2.2);
	vec3 grad = vec3(bx - b0, by - b0, bz - b0) / eps;
	grad -= n * dot(grad, n);
	float bump = detail_normal_strength * (1.0 - 0.80 * puddle) * mix(1.0, 1.18, rock_mask) * (1.0 - 0.35 * snow_mask);
	n = normalize(n - grad * bump * 0.55);

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.035, 1.0);
	SPECULAR = clamp(0.38 + 0.26 * wet + 0.26 * puddle, 0.0, 1.0);
	METALLIC = 0.0;
}
