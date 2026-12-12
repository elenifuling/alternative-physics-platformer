shader_type spatial;
// Black hole at the bottom of a pit: used on both the flat disc and the dome in its middle.
// Swirls on the WorldClock, so it crawls during FTL.
render_mode unshaded, cull_disabled, fog_disabled;

uniform float now = 0.0;      // world seconds, set by glued_space.gd
uniform float horizon = 1.3;  // dome radius in metres
uniform vec3 hot : source_color = vec3(1.0, 0.85, 0.6);
uniform vec3 cool : source_color = vec3(0.55, 0.12, 0.6);

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float r = length(local_pos.xz) / horizon;
	if (abs(local_pos.y) > 0.001) {
		// Dome: black, with a thin bright rim.
		float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 5.0);
		ALBEDO = hot * rim;
	} else {
		// Disc: spiral arms winding inwards, hotter near the horizon.
		float angle = atan(local_pos.z, local_pos.x);
		float arms = 0.5 + 0.5 * sin(angle * 3.0 + log(max(r, 0.01)) * 7.0 + now * 9.0);
		float fine = 0.5 + 0.5 * sin(angle * 7.0 + log(max(r, 0.01)) * 19.0 + now * 14.0);
		float glow = exp(-(r - 1.0) * 0.4) * (0.2 + 0.8 * arms) * (0.6 + 0.4 * fine);
		glow *= 1.0 - smoothstep(4.5, 8.0, length(local_pos.xz));  // dark before the next copy
		ALBEDO = mix(cool, hot, clamp(glow * 1.3, 0.0, 1.0)) * glow * 2.2;
	}
}
