shader_type spatial;
// Monsters and critters: baked vertex colours shaded by view angle (the scene has no lights).
render_mode unshaded, cull_disabled;

uniform float turning = 0.0;  // 0 to 1 while seen from two sides: shivers and glows pink
uniform vec3 glow : source_color = vec3(1.0, 0.6, 0.8);

void vertex() {
	VERTEX += NORMAL * turning * 0.07 * sin(TIME * 45.0 + VERTEX.y * 14.0);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec3 base = COLOR.rgb * (0.5 + 0.5 * facing);
	float rim = pow(1.0 - facing, 2.0);
	ALBEDO = mix(base, glow, turning * (0.65 + 0.35 * rim)) + COLOR.rgb * rim * 0.35;
}
