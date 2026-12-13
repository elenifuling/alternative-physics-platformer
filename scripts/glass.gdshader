shader_type spatial;
// Glass panes: tinted, brighter at grazing angles, a lit frame round each pane and a slow diagonal sheen.
// Vertex colour = tint (rgb) and clarity (a).
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float rim_width = 0.06;       // metres
uniform float rim_strength = 0.6;
uniform float fresnel_strength = 0.5;
uniform float sheen_strength = 0.35;
uniform vec3 shine_color : source_color = vec3(0.7, 0.95, 1.0);

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 dd = min(UV, UV2 - UV);
	float rim = 1.0 - smoothstep(0.0, rim_width, min(dd.x, dd.y));
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float sheen = smoothstep(0.82, 1.0, sin((local_pos.x + local_pos.y + local_pos.z) * 1.1 + TIME * 0.35));
	ALBEDO = COLOR.rgb * 1.3 + shine_color * (fres * fresnel_strength + rim * rim_strength + sheen * sheen_strength);
	ALPHA = clamp(COLOR.a + fres * 0.3 + rim * 0.5 + sheen * 0.18, 0.0, 1.0);
}
