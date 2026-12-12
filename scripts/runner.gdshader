shader_type spatial;
// The player as seen through the glued walls. No lights in the scene, so shade by view angle.
render_mode unshaded, cull_disabled;

uniform vec3 color : source_color = vec3(0.95, 0.55, 0.25);

void fragment() {
	ALBEDO = color * (0.45 + 0.55 * abs(dot(normalize(NORMAL), normalize(VIEW))));
}
