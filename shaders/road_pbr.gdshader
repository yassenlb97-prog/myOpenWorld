shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// ---------------------------------------------------------------------------
// Stylized semi-realistic road surface (used by the DirtRoads mesh).
// Procedural worn asphalt/cobble: aggregate noise, darker wheel tracks,
// patched repairs and puddles that fill with rain. wetness and rain_amount
// are pushed every frame by WeatherSystem.gd -> CityGenerator.gd.
// ---------------------------------------------------------------------------

uniform vec4 dry_color : source_color = vec4(0.24, 0.19, 0.14, 1.0);
uniform vec4 wet_color : source_color = vec4(0.10, 0.085, 0.075, 1.0);
uniform vec4 puddle_color : source_color = vec4(0.035, 0.04, 0.05, 1.0);
uniform vec4 wear_color : source_color = vec4(0.36, 0.31, 0.24, 1.0);
uniform float wetness = 0.0;
uniform float rain_amount = 0.0;
uniform float texture_scale = 0.35;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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

float fbm(vec2 p) {
	return noise2(p) * 0.55 + noise2(p * 2.13 + vec2(5.2, 1.7)) * 0.28 + noise2(p * 4.31 + vec2(11.4, 8.9)) * 0.17;
}

void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = world.xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = v_world_pos.xz * texture_scale;
	float w = clamp(wetness, 0.0, 1.0);

	// Aggregate grain and broad tonal patches.
	float grain = noise2(p * 9.0);
	float patch = fbm(p * 0.8);
	float cracks = smoothstep(0.72, 0.9, noise2(p * 3.1 + vec2(2.7, 9.1)) * noise2(p * 5.3));

	vec3 base = mix(dry_color.rgb, wet_color.rgb, w);
	base *= 0.80 + 0.32 * patch + 0.16 * grain;
	// Worn lighter aggregate on wheel tracks (soft bands across the road).
	float track = smoothstep(0.35, 0.62, noise2(vec2(p.x * 1.7, p.y * 0.16) + vec2(3.3, 0.0)));
	base = mix(base, wear_color.rgb * (0.78 + 0.30 * grain), track * 0.16 * (1.0 - 0.5 * w));
	base *= mix(1.0, 0.72, cracks * 0.5);

	// --- Puddles: low spots fill with rain and reflect sky / lights --------
	float puddle_mask = smoothstep(0.56, 0.72, fbm(p * 1.35 + vec2(7.2, 4.4)));
	puddle_mask *= smoothstep(0.12, 0.55, w);
	float puddle_ripple = noise2(p * 22.0 + vec2(0.0, 1.0)) - 0.5;
	vec2 pn = vec2(puddle_ripple, -puddle_ripple) * 0.018 * (0.4 + rain_amount);

	vec3 albedo = mix(base, puddle_color.rgb, puddle_mask * 0.92);
	// Road edge contact darkening toward the seams (grounded AO look).
	float edge_ao = smoothstep(0.0, 0.55, abs(dot(v_world_normal, vec3(0.0, 1.0, 0.0))));
	albedo *= mix(0.86, 1.0, edge_ao);

	float roughness_dry = 0.86 + 0.10 * grain;
	float roughness_wet = mix(0.16, 0.05, puddle_mask);
	float rough = mix(roughness_dry, roughness_wet, w * (0.45 + 0.55 * puddle_mask));
	rough += (1.0 - puddle_mask) * w * 0.10;

	vec3 n = normalize(v_world_normal + vec3(pn.x, 0.0, pn.y));

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.35, 0.86, w);
	METALLIC = 0.0;
}
