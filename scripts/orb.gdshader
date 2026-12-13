shader_type spatial;
// The goal: a soft glowing orb. Camera-facing quad, additive. UV 0..1 across the quad.
// Breathes, bobs, has a slow swirl inside and a few motes circling it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.95, 0.75);
uniform vec3 glow_color : source_color = vec3(1.0, 0.6, 0.15);
uniform float quad_size = 3.0;      // world units across the quad
uniform float breathe_speed = 1.6;
uniform float bob_height = 0.12;
uniform float intensity = 1.3;
uniform float strength = 1.0;       // x-ray copy fades this in

uniform float ring = 0.0;           // x-ray copy: thin ring so it reads as seen through a wall

varying vec2 quv;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	centre.y += sin(TIME * 1.3) * bob_height;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 p = centre + (right * VERTEX.x + up * VERTEX.y) * quad_size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	quv = UV * 2.0 - 1.0;
}

void fragment() {
	float breathe = 0.5 + 0.5 * sin(TIME * breathe_speed);
	float r = length(quv) * (1.0 - 0.12 * breathe);
	float ang = atan(quv.y, quv.x);
	float core = exp(-r * r * 38.0);
	float body = exp(-r * r * 9.0);
	float halo = 1.0 - smoothstep(0.0, 1.0, r);  // (edge0 > edge1 is undefined: it lit the whole quad)
	halo *= halo * 0.35;
	float swirl = 0.5 + 0.5 * sin(ang * 3.0 + TIME * 2.0 + r * 14.0);
	body *= 0.8 + 0.35 * swirl;
	float motes = 0.0;
	for (int i = 0; i < 5; i++) {
		float a = TIME * (0.7 + 0.13 * float(i)) + float(i) * 1.2566;
		float rad = 0.34 + 0.12 * sin(TIME * 0.9 + float(i) * 2.0);
		vec2 m = vec2(cos(a), sin(a * 1.0)) * rad;
		motes += exp(-dot(quv - m, quv - m) * 900.0);
	}
	vec3 col = core_color * core * 1.6 + glow_color * (body + halo) + core_color * motes;
	col += core_color * ring * exp(-pow((length(quv) - 0.55) * 14.0, 2.0)) * 0.8;
	float edge = 1.0 - smoothstep(0.85, 1.0, length(quv));  // never show the quad edge
	ALBEDO = col * intensity * strength * edge * (0.9 + 0.2 * breathe);
}
