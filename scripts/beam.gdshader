shader_type spatial;
// Reverse-gun beam. UV.x = metres from the impact point; only drawn up to `head`.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float head = 0.0;
uniform float fade = 1.0;
uniform vec3 core : source_color = vec3(0.85, 1.0, 1.0);
uniform vec3 edge : source_color = vec3(0.1, 0.65, 1.0);

void fragment() {
	if (UV.x > head) {
		discard;
	}
	float ring = pow(0.5 + 0.5 * sin(UV.x * 7.0 - TIME * 30.0), 8.0);  // magnetic rings, running to the gun
	float tip = exp(-abs(head - UV.x) * 2.5);
	float hot = clamp(ring * 0.7 + tip, 0.0, 1.0);
	ALBEDO = mix(edge, core, 0.25 + 0.75 * hot);
	ALPHA = fade * (0.6 + 0.4 * hot);
}
