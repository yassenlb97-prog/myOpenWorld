shader_type canvas_item;

// ---------------------------------------------------------------------------
// Lightweight final-grade overlay for Forward+ (desktop). Adds a subtle
// cinematic warm golden-hour grade, soft vignette and light film grain on top
// of the 3D view. ACES tone mapping and bloom are handled by Environment.
// The Web build skips this layer (scripts/PostFX.gd) to save a full-screen
// copy; it relies on Environment tone mapping and the HUD hurt vignette.
// ---------------------------------------------------------------------------

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float u_time = 0.0;
uniform float u_golden = 0.0;
uniform float u_night = 0.0;
uniform float u_vignette = 0.30;
uniform float u_grain = 0.016;
uniform float u_lens_dirt = 0.18;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_texture, uv).rgb;

	// Golden-hour warmth and cool night split tone.
	vec3 warm = col * vec3(1.06, 1.01, 0.94) + vec3(0.018, 0.009, 0.0);
	vec3 cool = col * vec3(0.94, 0.99, 1.08);
	col = mix(col, warm, clamp(u_golden, 0.0, 1.0) * 0.70);
	col = mix(col, cool, clamp(u_night, 0.0, 1.0) * 0.30);

	// Gentle S-curve contrast.
	col = mix(col, col * col * (3.0 - 2.0 * col), 0.16);

	// Soft radial vignette.
	vec2 d = uv - 0.5;
	d.x *= 1.25;
	float v = smoothstep(0.82, 0.25, length(d));
	col *= mix(1.0 - u_vignette, 1.0, v);

	// Light film grain.
	float n = fract(sin(dot(uv * vec2(1920.0, 1080.0) + u_time * 60.0, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * u_grain;

	// Subtle procedural lens dirt: a few soft specks and a warm corner sheen.
	vec2 ld = uv - vec2(0.52, 0.48);
	ld.x *= 1.25;
	float speck = smoothstep(0.55, 0.0, length(ld - vec2(0.16, -0.10)) * 3.0) * 0.55;
	speck += smoothstep(0.35, 0.0, length(ld - vec2(-0.22, 0.14)) * 4.0) * 0.35;
	speck += smoothstep(0.22, 0.0, length(ld - vec2(0.05, 0.22)) * 6.0) * 0.25;
	col += vec3(1.0, 0.86, 0.68) * speck * u_lens_dirt * clamp(u_golden + 0.35, 0.0, 1.0) * 0.22;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
