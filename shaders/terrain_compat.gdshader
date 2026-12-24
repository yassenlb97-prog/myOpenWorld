shader_type spatial;
render_mode world_vertex_coords, cull_back, diffuse_burley, specular_schlick_ggx;

// Lighter terrain shader for the Web (Compatibility / WebGL 2) renderer.
// The desktop terrain_blend.gdshader evaluates many triplanar noise octaves
// per pixel, which is too slow for WebGL. This version keeps the same colours,
// grass / dirt / rock / snow blending and wetness, with cheap 2D noise.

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

float fbm_light(vec2 p) {
	return value_noise(p) * 0.62 + value_noise(p * 2.07 + vec2(13.7, 7.3)) * 0.38;
}

void vertex() {
	v_world_pos = VERTEX;
	v_world_normal = normalize(NORMAL);
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float slope = 1.0 - n.y;
	float height = v_world_pos.y;
	vec2 xz = v_world_pos.xz;

	float macro = fbm_light(xz * 0.028 + vec2(height * 0.013, 5.1));
	float fine = value_noise(xz * 0.21 + vec2(19.2, 8.4));

	// Grass: sunlit, shaded and dry patches.
	float grass_variation = smoothstep(0.30, 0.72, macro);
	vec3 grass = mix(grass_color.rgb, grass_dry_color.rgb, grass_variation * 0.62);
	grass *= 0.74 + 0.34 * fine + 0.20 * macro;
	grass = mix(grass, grass * vec3(0.80, 0.97, 0.75), smoothstep(0.42, 0.82, fine) * 0.35);

	// Dirt patches and muddy shoreline.
	vec3 dirt = mix(dirt_color.rgb, mud_color.rgb, smoothstep(0.35, 0.75, macro));
	dirt *= 0.78 + 0.40 * fine + 0.14 * macro;
	float dirt_patch = smoothstep(0.60, 0.74, macro);
	dirt_patch *= 1.0 - smoothstep(snow_height - 14.0, snow_height, height);
	float shore_band = 1.0 - smoothstep(water_level + 0.8, water_level + 5.0, height + (macro - 0.5) * 2.6);
	float mud_band = 1.0 - smoothstep(water_level + 0.15, water_level + 1.3, height + (fine - 0.5) * 0.7);
	float dirt_mask = clamp(dirt_patch * 0.80 + shore_band * 0.85, 0.0, 1.0);
	vec3 color = mix(grass, dirt, dirt_mask);
	color = mix(color, mud_color.rgb * (0.72 + 0.32 * fine), mud_band * 0.9);

	// Rock: slopes and cliffs.
	float rock_mask = smoothstep(rock_slope_start, rock_slope_end, slope + (fine - 0.5) * 0.055);
	vec3 rock = mix(rock_dark_color.rgb, rock_color.rgb, smoothstep(0.25, 0.72, macro * 0.55 + fine * 0.45));
	rock *= 0.74 + 0.40 * fine + 0.12 * macro;
	color = mix(color, rock, rock_mask);

	// Snow on high ground.
	float snow_mask = smoothstep(snow_height - snow_fade, snow_height + snow_fade * 0.4, height + (macro - 0.5) * 16.0);
	snow_mask *= 1.0 - smoothstep(0.38, 0.66, slope + (fine - 0.5) * 0.12) * 0.90;
	vec3 snow = mix(snow_shadow_color.rgb, snow_color.rgb, smoothstep(0.30, 0.75, fine * 0.6 + macro * 0.4));
	snow *= 0.95 + 0.10 * fine;
	color = mix(color, snow, clamp(snow_mask, 0.0, 1.0));

	// Wetness.
	float wet = clamp(wetness, 0.0, 1.0);
	// Wet shoreline band near the waterline.
	float shore_wet = (1.0 - smoothstep(water_level + 0.1, water_level + 2.0, height)) * (0.55 + 0.45 * wet);
	color *= mix(1.0, 0.58, shore_wet);
	color *= mix(1.0, 0.56, wet);

	float rough = 0.93;
	rough = mix(rough, 0.80, dirt_mask);
	rough = mix(rough, 0.55, mud_band);
	rough = mix(rough, 0.86, rock_mask);
	rough = mix(rough, 0.58, clamp(snow_mask, 0.0, 1.0));
	rough = mix(rough, max(rough * 0.42, 0.14), wet * (1.0 - 0.45 * snow_mask) * 0.85);
	rough = mix(rough, 0.22, shore_wet * 0.85);

	ALBEDO = color;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = clamp(0.34 + 0.22 * wet, 0.0, 1.0);
	METALLIC = 0.0;
}
