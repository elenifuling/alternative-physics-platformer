shader_type spatial;
// Hazy membrane drawn on the room's boundary faces. Only visible where walls leave a gap,
// so every walk-through seam becomes a mostly-opaque "portal".
// style: 0 flat, 1 shimmer, 2 shimmer that clears up close, 3 opaque shimmer (no peeking)
render_mode unshaded, cull_disabled, depth_draw_always, shadows_disabled;

uniform int style = 1;
uniform vec3 haze_color : source_color = vec3(0.45, 0.5, 0.8);
uniform float opacity = 0.85;
uniform float near_clear = 1.5;  // style 2: most see-through at this distance...
uniform float far_opaque = 4.0;  // ...and back to full haze at this one
uniform float near_alpha = 0.3;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p *= 2.0;
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec3 c = haze_color;
	float a = opacity;
	if (style >= 1) {
		float n = fbm(UV * 2.0 + vec2(TIME * 0.15, -TIME * 0.1) + fbm(UV * 1.5 - TIME * 0.05));
		c = mix(haze_color * 0.55, haze_color * 1.5, n);
		a = clamp(opacity + (n - 0.5) * 0.15, 0.0, 1.0);
	}
	if (style == 2) {
		a *= mix(near_alpha, 1.0, smoothstep(near_clear, far_opaque, length(VERTEX)));
	}
	if (style == 3) {
		a = 1.0;
	}
	ALBEDO = c;
	ALPHA = a;
}
