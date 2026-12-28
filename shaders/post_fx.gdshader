shader_type canvas_item;

// Final restrained display-referred grade; scene HDR is ACES-tonemapped by
// Environment before this overlay, so this layer only shapes color and detail.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float u_time = 0.0;
uniform float u_golden = 0.0;
uniform float u_night = 0.0;
uniform float u_vignette = 0.20;
uniform float u_grain = 0.03;
uniform float u_lens_dirt = 0.0;
uniform float u_dawn = 0.0;
uniform float u_daylight = 1.0;
uniform float u_overcast = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_texture, uv).rgb;
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float shadows = 1.0 - smoothstep(0.12, 0.58, luma);
	float highlights = smoothstep(0.40, 0.92, luma);

	float dawn = clamp(u_dawn, 0.0, 1.0);
	float golden = clamp(u_golden, 0.0, 1.0);
	float night = clamp(u_night, 0.0, 1.0);
	float overcast = clamp(u_overcast, 0.0, 1.0);

	// Cool slate lift, neutral midtones and a restrained warm highlight bias.
	vec3 shadow_tint = mix(vec3(0.015, 0.022, 0.045), vec3(0.018, 0.026, 0.065), night);
	shadow_tint = mix(shadow_tint, vec3(0.018, 0.026, 0.040), overcast * 0.55);
	vec3 highlight_tint = vec3(0.028, 0.014, 0.002) * golden;
	highlight_tint += vec3(0.022, 0.006, -0.003) * dawn;
	col += shadow_tint * shadows + highlight_tint * highlights;

	// Gentle S-curve and perceptual shoulder for already tone-mapped highlights.
	col = max((col - vec3(0.18)) * 1.035 + vec3(0.18), vec3(0.0));
	float peak = max(max(col.r, col.g), col.b);
	col *= 1.0 - 0.075 * smoothstep(0.72, 1.0, peak);

	float saturation = mix(0.94, 1.035, clamp(u_daylight, 0.0, 1.0));
	saturation += 0.018 * golden + 0.008 * dawn;
	saturation -= 0.055 * overcast + 0.035 * night;
	col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, clamp(saturation, 0.90, 1.06));

	// Soft, physically subtle radial vignette.
	vec2 d = uv - 0.5;
	d.x *= 1.25;
	float vignette = smoothstep(0.18, 0.78, length(d));
	col *= 1.0 - clamp(u_vignette, 0.0, 0.24) * vignette;

	// Sub-code-value monochrome dither suppresses banding without visible grain.
	vec2 pixel = floor(uv / SCREEN_PIXEL_SIZE);
	float n = fract(sin(dot(pixel + floor(u_time * 24.0), vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * clamp(u_grain, 0.0, 0.04) * 0.10;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
