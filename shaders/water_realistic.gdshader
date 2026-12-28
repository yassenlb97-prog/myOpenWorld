shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_always, diffuse_burley, specular_schlick_ggx;

// ---------------------------------------------------------------------------
// Stylized semi-realistic ocean.
// Multi-layered Gerstner waves, smooth analytic normals, Fresnel sky
// reflection/translucency, sun specular glints on crests and light foam.
// Shared animation uniforms (pushed every frame by WeatherSystem.gd):
//   u_time, u_wind_dir, foam_width, rain_amount, wetness
// Sun hook uniforms (pushed by WeatherSystem.gd from TimeOfDayManager.gd):
//   u_sun_dir, u_sun_color, u_sun_intensity, u_sky_tint
// ---------------------------------------------------------------------------

uniform vec4 shallow_color : source_color = vec4(0.10, 0.46, 0.45, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.16, 0.29, 1.0);
uniform vec4 foam_color : source_color = vec4(0.90, 0.95, 0.97, 1.0);
uniform vec4 u_sky_tint : source_color = vec4(0.62, 0.78, 0.94, 1.0);

// Shared with foliage_wind.gdshader.
uniform float u_time = 0.0;
uniform vec2 u_wind_dir = vec2(0.82, 0.57);

// Sun light hook for the golden glint path.
uniform vec3 u_sun_dir = vec3(0.35, 0.62, 0.40);
uniform vec3 u_sun_color = vec3(1.0, 0.86, 0.68);
uniform float u_sun_intensity = 1.0;

uniform float wave_scale = 1.0;
uniform float wave_speed = 1.0;
uniform float wave_strength = 1.0;
uniform float wave_steepness = 0.55;
uniform float u_gust = 1.0;
uniform float foam_width = 2.0;
uniform float depth_tint_distance = 3.8;
uniform float roughness_min = 0.07;
uniform float roughness_max = 0.26;
uniform float wetness = 0.0;
uniform float rain_amount = 0.0;

uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_crest;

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

vec2 rotate2(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

// One Gerstner wave. Displaces the vertex and accumulates the tangent and
// binormal so the normal follows the displaced surface.
void gerstner_wave(vec2 p, vec2 dir, float wavelength, float amplitude, float steepness, float speed, float t,
		inout vec3 disp, inout vec3 tangent, inout vec3 binormal) {
	float k = 6.2831853 / max(wavelength, 0.001);
	float w = sqrt(9.81 * k) * speed;
	float a = k * dot(dir, p) - w * t;
	float s = sin(a);
	float c = cos(a);
	float qa = steepness * amplitude;

	disp.x += qa * dir.x * c;
	disp.z += qa * dir.y * c;
	disp.y += amplitude * s;

	float wa = k * amplitude * c;
	float qak = steepness * k * amplitude * s;
	tangent.x -= qak * dir.x * dir.x;
	tangent.y += wa * dir.x;
	tangent.z -= qak * dir.x * dir.y;
	binormal.x -= qak * dir.x * dir.y;
	binormal.y += wa * dir.y;
	binormal.z -= qak * dir.y * dir.y;
}

// Small wind-aligned ripples for moving surface detail.
vec2 ripple_slope(vec2 p, float t, vec2 wd) {
	vec2 side = vec2(-wd.y, wd.x);
	vec2 g = vec2(0.0);
	g += wd * cos(dot(p, wd) * 0.62 + t * 1.75) * 0.070;
	g += side * cos(dot(p, side) * 0.78 - t * 1.45) * 0.050;
	g += wd * cos(dot(p, wd) * 1.55 + t * 2.65) * 0.030;
	g += side * cos(dot(p, side) * 2.10 - t * 2.35) * 0.022;
	g += normalize(wd + side * 0.6) * cos(dot(p, wd + side * 0.6) * 3.20 + t * 3.40) * 0.014;
	g += wd * cos(dot(p, wd) * 5.10 + t * 4.30) * 0.009;
	return g;
}

void vertex() {
	vec2 wd = normalize(u_wind_dir + vec2(0.0001, 0.0));
	vec2 p = VERTEX.xz * wave_scale;
	float t = u_time * wave_speed;
	float s = wave_strength * u_gust;

	vec3 disp = vec3(0.0);
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);

	// Main swell follows the wind, three crossing wave trains break it up.
	gerstner_wave(p, wd, 48.0, 0.62 * s, wave_steepness, 0.85, t, disp, tangent, binormal);
	gerstner_wave(p, rotate2(wd, 0.66), 27.0, 0.30 * s, wave_steepness * 0.90, 1.00, t, disp, tangent, binormal);
	gerstner_wave(p, rotate2(wd, -0.92), 15.0, 0.16 * s, wave_steepness * 0.80, 1.20, t, disp, tangent, binormal);
	gerstner_wave(p, rotate2(wd, 1.66), 8.0, 0.075 * s, wave_steepness * 0.70, 1.45, t, disp, tangent, binormal);

	VERTEX.xz += disp.xz / max(wave_scale, 0.001);
	VERTEX.y += disp.y;

	vec3 n = normalize(cross(binormal, tangent));
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = world.xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	v_crest = clamp(disp.y / max(0.9 * s, 0.001), -1.0, 1.0);
}

void fragment() {
	vec2 wd = normalize(u_wind_dir + vec2(0.0001, 0.0));
	float t = u_time * wave_speed;
	vec2 p = v_world_pos.xz * wave_scale;
	float cam_dist = length(VERTEX);

	// --- Normal: Gerstner surface + moving wind ripples --------------------
	vec2 g = ripple_slope(p, t, wd);
	g *= wave_strength * mix(1.0, 0.42, smoothstep(120.0, 900.0, cam_dist));
	vec3 n = normalize(v_world_normal + vec3(-g.x, 0.0, -g.y));

	// --- Scene depth behind the water -------------------------------------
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
	vec3 transmittance = exp(-vec3(0.20, 0.075, 0.035) * depth_diff);
	vec3 body = deep_color.rgb + (shallow_color.rgb - deep_color.rgb) * transmittance;
	body *= mix(1.0, 0.84, clamp(wetness, 0.0, 1.0));

	// --- Fresnel reflection of the sky ------------------------------------
	vec3 camera_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 view_dir = normalize(camera_pos - v_world_pos);
	float ndotv = clamp(dot(n, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 5.0);
	vec3 sky_reflection = u_sky_tint.rgb * (0.72 + 0.28 * u_sun_intensity);
	body = mix(body, sky_reflection, clamp(fresnel * 0.96 + 0.025, 0.0, 0.98));

	// Shallow underwater refraction and soft caustic shimmer stay depth-limited.
	vec2 refract_uv = clamp(SCREEN_UV + n.xz * (0.006 * (1.0 - depth_factor)), vec2(0.001), vec2(0.999));
	vec3 refracted_scene = texture(scene_color, refract_uv).rgb;
	body = mix(body, refracted_scene, (1.0 - fresnel) * (1.0 - depth_factor) * 0.16);
	float caustic_a = sin((v_world_pos.x + v_world_pos.z * 0.72) * 2.8 + t * 0.65);
	float caustic_b = sin((v_world_pos.x * 0.61 - v_world_pos.z) * 3.4 - t * 0.48);
	float caustics = pow(max(caustic_a * caustic_b, 0.0), 5.0) * (1.0 - depth_factor);
	body += shallow_color.rgb * caustics * (1.0 - fresnel) * (0.025 + 0.025 * u_sun_intensity);

	// --- Foam: shoreline, light crest foam and rain pitting ---------------
	float shore_noise = noise2(p * 0.85 + vec2(t * 0.25, -t * 0.18));
	float foam_reach = foam_width * (0.90 + 0.42 * shore_noise) * (1.0 + 0.30 * rain_amount);
	float shoreline = 1.0 - smoothstep(0.0, foam_reach, depth_diff);
	float shore_breakup = noise2(p * 2.6 + vec2(t * 0.31, -t * 0.24));
	float foam = shoreline * smoothstep(0.32, 0.72, shore_breakup + shore_noise * 0.20);

	// Light foam on the higher part of the swell.
	float crest = smoothstep(0.30, 0.85, v_crest * 0.5 + 0.5);
	float crest_noise = smoothstep(0.42, 0.78, noise2(p * 0.72 + vec2(t * 0.22, -t * 0.17)));
	foam = clamp(foam + crest * crest_noise * 0.42, 0.0, 1.0);

	float rain_pit = smoothstep(0.62, 0.82, noise2(p * 7.0 + vec2(t * 3.1, -t * 2.4)) * noise2(p * 11.0 - vec2(t * 2.2, t * 2.9)));
	foam = clamp(foam + rain_amount * rain_pit * 0.30 * (0.25 + 0.75 * depth_factor), 0.0, 1.0);
	foam *= 1.0 - smoothstep(140.0, 420.0, cam_dist);

	// Wind-blown foam streaks on gusty crests (long thin lines downwind).
	float streak_coord = dot(p, vec2(-wd.y, wd.x)) * 0.55;
	float streak_along = dot(p, wd) * 0.09;
	float streak_noise = noise2(vec2(streak_coord * 2.2, streak_along * 3.0 + t * 0.22));
	float streak_mask = smoothstep(0.66, 0.86, streak_noise) * smoothstep(0.50, 0.90, v_crest * 0.5 + 0.5);
	foam = clamp(foam + streak_mask * (0.18 + 0.30 * clamp(u_gust - 0.85, 0.0, 1.0) + 0.22 * rain_amount), 0.0, 1.0);
	foam *= 1.0 - smoothstep(140.0, 420.0, cam_dist);

	// Subsurface light scattering through the thin crests (turquoise glow).
	vec3 scatter_color = mix(deep_color.rgb, shallow_color.rgb, 0.55) + vec3(0.02, 0.07, 0.06);
	vec3 sun_world = normalize(u_sun_dir + vec3(0.0, 0.0001, 0.0));
	float scatter = pow(clamp(dot(view_dir, -sun_world), -1.0, 1.0) * 0.5 + 0.5, 2.0) * smoothstep(0.25, 0.95, v_crest * 0.5 + 0.5);
	vec3 crest_scatter = scatter_color * scatter * u_sun_intensity * 0.55 * (1.0 - foam);

	// --- Sun specular glints on the wave crests ---------------------------
	vec3 sun_dir = normalize(u_sun_dir + vec3(0.0, 0.0001, 0.0));
	vec3 reflect_dir = reflect(-view_dir, n);
	float sun_align = max(dot(reflect_dir, sun_dir), 0.0);
	float glint = pow(sun_align, 160.0) * 1.5 + pow(sun_align, 24.0) * 0.16;
	vec3 half_dir = normalize(view_dir + sun_dir);
	float ndoth = max(dot(n, half_dir), 0.0);
	float alpha_ggx = max(roughness_min + rain_amount * 0.055 + foam * 0.20, 0.035);
	float alpha_sq = alpha_ggx * alpha_ggx;
	float ggx_denom = ndoth * ndoth * (alpha_sq - 1.0) + 1.0;
	float ggx_distribution = alpha_sq / max(PI * ggx_denom * ggx_denom, 0.001);
	glint += ggx_distribution * max(dot(n, view_dir), 0.0) * 0.025;
	float sparkle = pow(sun_align, 60.0) * smoothstep(0.45, 0.90, v_crest * 0.5 + 0.5) * 0.7;
	vec3 sun_glint = u_sun_color * (glint + sparkle) * u_sun_intensity;

	// --- Roughness / specular response ------------------------------------
	float base_rough = mix(roughness_min, roughness_max, depth_factor);
	float reflect_rough = mix(base_rough, max(roughness_min * 0.45, 0.02), clamp(fresnel * 1.15 + 0.18, 0.0, 1.0));
	reflect_rough += clamp(wetness, 0.0, 1.0) * 0.012 + foam * 0.38;

	// Fresnel translucency: clear turquoise shallows, solid teal deep water.
	float alpha = mix(0.80, 0.97, smoothstep(0.05, 0.85, depth_factor));
	alpha = clamp(mix(alpha, 1.0, foam), 0.0, 1.0);

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(body, foam_color.rgb, foam);
	EMISSION = sun_glint * (1.0 - foam * 0.65) + crest_scatter;
	ROUGHNESS = clamp(reflect_rough, 0.02, 1.0);
	SPECULAR = 0.92;
	METALLIC = 0.0;
	ALPHA = alpha;
}
