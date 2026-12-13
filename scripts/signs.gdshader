shader_type spatial;
// Title letters and button caps: flat colour, shaded by direction, with a band of light passing over.
render_mode unshaded, cull_disabled;

uniform vec3 color : source_color = vec3(1.0);

varying vec3 room_normal;
varying vec3 at;

void vertex() {
	room_normal = NORMAL;
	at = VERTEX;
}

void fragment() {
	vec3 n = normalize(room_normal);
	float shade = 0.5 + 0.35 * abs(n.z) + 0.15 * n.y;  // dark sides make the depth readable
	float sweep = fract((at.x + at.y * 0.6) * 0.035 - TIME * 0.16);
	float sheen = smoothstep(0.9, 0.95, sweep) * (1.0 - smoothstep(0.95, 1.0, sweep));
	ALBEDO = color * shade + vec3(0.5) * sheen * abs(n.z);
}
