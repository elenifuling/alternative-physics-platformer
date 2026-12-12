shader_type spatial;
// Drawn over monsters and critters: shows them through walls while the x-ray is on.
render_mode unshaded, depth_test_disabled, blend_add, fog_disabled, cull_disabled;

uniform float amount = 0.0;
uniform vec3 color : source_color = vec3(1.0, 0.25, 0.2);

void fragment() {
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = color;
	ALPHA = amount * (0.2 + 0.8 * rim * rim);
}
