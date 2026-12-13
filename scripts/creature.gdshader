shader_type spatial;
// Monsters and critters: baked vertex colours shaded by view angle (the scene has no lights).
render_mode unshaded, cull_disabled;

uniform float turning = 0.0;  // 0 to 1 while seen from two sides: shivers and glows pink
uniform vec3 glow : source_color = vec3(1.0, 0.6, 0.8);
uniform float xray = 0.0;  // x-ray: far copies go blue-grey like the level, the current-room copy goes red
uniform vec3 tint : source_color = vec3(0.35, 0.5, 0.75);
uniform vec3 hi_color : source_color = vec3(1.0, 0.25, 0.2);

varying flat float near;  // INSTANCE_CUSTOM.r = 1 for the copy in the player's room

void vertex() {
	near = INSTANCE_CUSTOM.r;
	VERTEX += NORMAL * turning * 0.07 * sin(TIME * 45.0 + VERTEX.y * 14.0);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec3 base = COLOR.rgb * (0.5 + 0.5 * facing);
	float rim = pow(1.0 - facing, 2.0);
	vec3 col = mix(base, glow, turning * (0.65 + 0.35 * rim)) + COLOR.rgb * rim * 0.35;
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 xcol = near > 0.5 ? mix(col, hi_color * 1.3, 0.6) : tint * (0.35 + 0.7 * lum);
	ALBEDO = mix(col, xcol, xray);
}
