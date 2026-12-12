shader_type canvas_item;

uniform vec3 tint : source_color = vec3(0.25, 0.7, 1.0);
uniform float strength = 0.0;

void fragment() {
	float edge = smoothstep(0.35, 0.85, distance(UV, vec2(0.5)));
	COLOR = vec4(tint, edge * strength * 0.45);
}
