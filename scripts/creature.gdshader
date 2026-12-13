shader_type spatial;
// Monsters and critters: baked vertex colours shaded by view angle (the scene has no lights).
render_mode unshaded, cull_disabled;

uniform float turning = 0.0;  // 0 to 1 while seen from two sides: shivers and glows pink
uniform vec3 glow : source_color = vec3(1.0, 0.6, 0.8);
uniform sampler2D hide_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float tex_amount = 0.0;  // 1 = monster (textured hide), 0 = critter (flat and cute)
uniform float hide_scale = 1.4;
uniform vec3 hide_tint = vec3(0.5, 0.32, 0.6);  // pulls the clay texture towards the monster's purple
uniform float xray = 0.0;  // x-ray: far copies go blue-grey like the level, the current-room copy goes red
uniform vec3 tint : source_color = vec3(0.35, 0.5, 0.75);
uniform vec3 hi_color : source_color = vec3(1.0, 0.25, 0.2);

varying flat float near;
varying vec3 lpos;
varying vec3 lnrm;  // INSTANCE_CUSTOM.r = 1 for the copy in the player's room

void vertex() {
	near = INSTANCE_CUSTOM.r;
	lpos = VERTEX;
	lnrm = NORMAL;
	VERTEX += NORMAL * turning * 0.07 * sin(TIME * 45.0 + VERTEX.y * 14.0);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec3 albedo = COLOR.rgb;
	if (tex_amount > 0.0) {  // triplanar hide, multiplied into the vertex colour
		vec3 w = pow(abs(lnrm), vec3(4.0));
		w /= w.x + w.y + w.z + 1e-4;
		vec3 t = texture(hide_tex, lpos.zy * hide_scale).rgb * w.x
				+ texture(hide_tex, lpos.xz * hide_scale).rgb * w.y
				+ texture(hide_tex, lpos.xy * hide_scale).rgb * w.z;
		// Vertex colours are very dark (linear), so the hide replaces them; bright bits (eyes, teeth) stay.
		float dark = 1.0 - smoothstep(0.2, 0.35, max(albedo.r, max(albedo.g, albedo.b)));
		albedo = mix(albedo, t * hide_tint, tex_amount * dark);
	}
	vec3 base = albedo * (0.5 + 0.5 * facing);
	float rim = pow(1.0 - facing, 2.0);
	vec3 col = mix(base, glow, turning * (0.65 + 0.35 * rim)) + albedo * rim * 0.35;
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 xcol = near > 0.5 ? mix(col, hi_color * 1.3, 0.6) : tint * (0.35 + 0.7 * lum);
	ALBEDO = mix(col, xcol, xray);
}
