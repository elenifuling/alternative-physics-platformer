shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 core_color : source_color = vec3(0.1, 0.35, 0.9);
uniform vec3 rim_color : source_color = vec3(0.45, 0.95, 1.0);

uniform float now = 0.0;       // world seconds, from WorldClock
uniform float lifetime = 0.5;  // world seconds

varying flat float strength;

void vertex() {
	// INSTANCE_CUSTOM.r is when this image was left behind.
	strength = clamp(1.0 - (now - INSTANCE_CUSTOM.r) / lifetime, 0.0, 1.0);
}

void fragment() {
	float dist = length(VERTEX);
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	ALBEDO = mix(core_color, rim_color, rim);
	// Hide images the camera is inside, and fade far ones like the fog does.
	float near_fade = smoothstep(1.2, 3.0, dist);
	float far_fade = 1.0 - smoothstep(12.0, 34.0, dist);
	ALPHA = (0.15 + 0.6 * rim) * strength * near_fade * far_fade;
}
