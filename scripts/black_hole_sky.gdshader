shader_type spatial;
// The sky of the ending: a black hole straight below, with a glowing disc and stars around it.
// Each pixel follows its light ray backwards as the hole bends it (Schwarzschild; lengths are in hole radii).
// Seen by someone hovering at `distance`: close to the horizon the whole sky shrinks to a spot overhead.
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;

uniform float distance_to_hole = 30.0;
uniform float brightness = 1.0;
uniform float disc_inner = 2.6;
uniform float disc_outer = 9.0;
uniform vec3 disc_normal = vec3(0.0, 0.29, 0.957);
const int STEPS = 72;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec3 stars(vec3 d) {
	vec3 p = d * 70.0;
	vec3 cell = floor(p);
	float h = hash(cell);
	float spot = 1.0 - smoothstep(0.0, 0.32, length(fract(p) - 0.5));
	vec3 tint = mix(vec3(1.0, 0.8, 0.65), vec3(0.7, 0.85, 1.0), fract(h * 57.0));
	float band = exp(-pow(dot(d, normalize(vec3(0.5, 0.4, -0.75))) * 3.0, 2.0));  // a milky way
	return tint * spot * step(0.955 - 0.03 * band, h) * 1.2 + vec3(0.1, 0.07, 0.17) * band * 0.7 + vec3(0.008, 0.01, 0.02);
}

// Colour and opacity of the disc at p, for light travelling along v.
vec4 disc(vec3 p, vec3 v) {
	float r = length(p);
	if (r < disc_inner || r > disc_outer) {
		return vec4(0.0);
	}
	vec3 side = normalize(cross(disc_normal, vec3(1.0, 0.0, 0.0)));
	float angle = atan(dot(p, side), p.x);
	float turned = angle - TIME * 5.0 / pow(r, 1.5) * 1.5;  // the inside goes round faster
	float streaks = 0.6 + 0.22 * sin(r * 9.0 + sin(turned * 2.0) * 1.5) + 0.18 * sin(r * 23.0 + turned * 3.0);
	float t = (r - disc_inner) / (disc_outer - disc_inner);
	float fade = smoothstep(0.0, 0.06, t) * pow(1.0 - t, 1.6);
	vec3 around = normalize(cross(disc_normal, p));
	float doppler = pow(1.0 + 0.45 * dot(around, -v), 3.0);  // brighter where it comes towards us
	vec3 col = mix(vec3(1.0, 0.85, 0.65), vec3(1.0, 0.28, 0.06), smoothstep(0.0, 0.7, t));
	return vec4(col * streaks * doppler * 1.9, clamp(fade * 1.5, 0.0, 1.0));
}

void fragment() {
	vec3 look = normalize(world_pos - CAMERA_POSITION_WORLD);
	float r0 = max(distance_to_hole, 1.0005);
	vec3 p = vec3(0.0, r0, 0.0);
	vec3 v = normalize(vec3(look.x, look.y * sqrt(1.0 - 1.0 / r0), look.z));
	float h2 = dot(cross(p, v), cross(p, v));
	vec3 col = vec3(0.0);
	float clear = 1.0;
	bool fell_in = false;
	for (int i = 0; i < STEPS; i++) {
		float r = length(p);
		if (r < 1.0) {
			fell_in = true;
			break;
		}
		if (r > 12.0 && dot(p, v) > 0.0) {
			break;
		}
		float dt = r * mix(0.07, 0.16, smoothstep(1.5, 8.0, r));
		v += -1.5 * h2 * p / pow(r, 5.0) * dt;
		vec3 q = p + v * dt;
		float a = dot(p, disc_normal);
		float b = dot(q, disc_normal);
		if (a * b < 0.0) {
			vec4 d = disc(mix(p, q, a / (a - b)), normalize(v));
			col += clear * d.rgb * d.a;
			clear *= 1.0 - d.a;
		}
		p = q;
	}
	if (!fell_in && length(p) > 1.6) {
		col += clear * stars(normalize(v));
	}
	ALBEDO = col * brightness;
}
