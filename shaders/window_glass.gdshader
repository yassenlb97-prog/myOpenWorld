shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// ---------------------------------------------------------------------------
// Window glass for Pinewatch buildings: reflective dark glass with a soft
// Fresnel sky sheen, a procedural interior that reads as recessed rooms and
// warm candle-lit depth at dusk/night. CityGenerator.gd drives night_glow
// together with the lanterns and street lights.
// ---------------------------------------------------------------------------

uniform vec4 glass_color : source_color = vec4(0.07, 0.10, 0.15, 1.0);
uniform vec4 interior_warm : source_color = vec4(1.0, 0.62, 0.28, 1.0);
uniform vec4 interior_cool : source_color = vec4(0.45, 0.62, 0.90, 1.0);
uniform float night_glow = 0.03;
uniform float u_time = 0.0;

varying vec3 v_local_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	vec2 uv = UV;

	// Dark timber mullion cross over the pane.
	float fx = abs(uv.x - 0.5) * 2.0;
	float fy = abs(uv.y - 0.5) * 2.0;
	float frame = smoothstep(0.88, 0.97, max(fx, fy));

	// Interior: recessed room backdrop with a warm core and cool edge falloff.
	vec2 room_uv = uv * vec2(2.4, 1.8) + vec2(v_local_pos.x * 0.21, v_local_pos.z * 0.17);
	float room = hash21(floor(room_uv) + vec2(3.1, 7.7));
	float room_mix = smoothstep(0.25, 0.85, room + 0.12 * sin(u_time * 0.6 + room * 6.2831));
	vec3 interior = mix(interior_cool.rgb, interior_warm.rgb, room_mix);
	float depth_fade = smoothstep(0.0, 0.42, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
	vec3 glow = interior * night_glow * (0.30 + 0.70 * depth_fade) * (1.0 - frame * 0.90);

	// Glass sheen: Fresnel brightening toward grazing angles.
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndotv, 4.0);

	ALBEDO = mix(glass_color.rgb, glass_color.rgb * 2.6, fres) * mix(1.0, 0.25, frame);
	EMISSION = glow;
	ROUGHNESS = clamp(0.06 + fres * 0.05 + frame * 0.55, 0.04, 0.95);
	METALLIC = 0.42;
	SPECULAR = 0.95;
}
