shader_type spatial;
// All level geometry (rooms, crates, doors, plates). Normally just the baked vertex colour.
// With xray > 0: everything goes blue-grey with glowing box outlines; a cone from the eye to the
// goal turns see-through (outlines only); a sphere around the goal stays solid and turns gold.
// UV = position on the box face in metres, UV2 = that face's size (both set in _add_box).
render_mode unshaded, cull_disabled;

uniform float xray = 0.0;
uniform vec3 goal_pos;                 // world space, set by glued_space.gd
uniform float goal_radius = 2.0;       // area around the goal kept solid + highlighted
uniform float lens = 0.0;              // 0 to 1: hole in one wall, towards what the reverse gun aims at
uniform vec3 lens_pos;                 // world space
uniform vec3 lens_min;                 // that wall, world space
uniform vec3 lens_max;
uniform float lens_radius = 4.5;
uniform float ground = 0.0;            // 0 to 1: hole in the ground round the player, to see the room below
uniform vec3 feet;                     // world space
uniform vec3 ground_down;
uniform float ground_radius = 5.0;
uniform float ground_depth = 3.0;      // through a ledge, the floor and the ceiling under it
uniform float eye_radius = 0.4;        // cone radius at the eye...
uniform vec3 tint : source_color = vec3(0.35, 0.5, 0.75);
uniform vec3 edge_color : source_color = vec3(0.55, 0.9, 1.0);
uniform vec3 goal_area_color : source_color = vec3(1.0, 0.78, 0.3);
uniform float edge_px = 1.5;           // outline width in pixels

uniform sampler2D floor_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D wall_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ceil_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D device_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_tex : source_color, repeat_enable, filter_linear_mipmap;  // vertex alpha 0.998 (-> 0.996): every face
uniform sampler2D crate_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float crate_brightness = 2.2;  // crates: vertex alpha 0.99
uniform vec3 device_glow : source_color = vec3(0.2, 0.9, 1.0);  // plates + doors: one shared look (vertex alpha < 0.985)
uniform float tex_mix = 0.0;           // 0 = flat colours, 1 = fully textured (room geometry only, not crates)
uniform float tex_scale = 0.25;        // texture repeats per metre, in room-local space (same in every copy)
uniform float wall_scale = 0.12;        // walls repeat per metre (lower = bigger grain)
uniform float ceil_scale = 0.1;        // ceiling repeats per metre: bigger pattern than the walls
uniform float ceil_brightness = 1.9;    // extra lift for ceilings (their baked shade is dark)
uniform float tex_brightness = 2.5;    // texture is multiplied into the baked face shading, so lift it

varying vec3 world_pos;
varying vec3 local_pos;
varying vec3 local_n;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_pos = VERTEX;
	local_n = NORMAL;
}

// 1 inside the cone from the eye to `target`, leaving out a ball of `keep_radius` around it.
float sight_cone(vec3 p, vec3 cam, vec3 target, float end_radius, float keep_radius) {
	vec3 ab = target - cam;
	float t_raw = dot(p - cam, ab) / dot(ab, ab);
	float t = clamp(t_raw, 0.0, 1.0);
	float r = mix(eye_radius, end_radius, t);      // widens towards the target
	float keep = 1.0 - smoothstep(keep_radius - 0.05, keep_radius, distance(p, target));
	return (1.0 - smoothstep(r - 0.6, r + 0.9, distance(p, cam + ab * t))) * (1.0 - keep) * step(t_raw, 1.0);
}

void fragment() {
	vec3 base = COLOR.rgb;
	// Vertex alpha has 8 bits: 1.0 stays 1.0, 0.998 (rock) arrives as 0.996 and 0.99 (crates) as 0.988.
	if (tex_mix > 0.0 && COLOR.a > 0.998) {  // room geometry: crates have alpha 0.99 (see _build_crate_mesh): not textured
		vec3 t;
		if (abs(local_n.y) > 0.5) {
			vec2 uv = local_pos.xz * tex_scale;
			t = local_n.y > 0.0 ? texture(floor_tex, uv).rgb : texture(ceil_tex, local_pos.xz * ceil_scale).rgb * ceil_brightness;
		} else {
			vec2 uv = (abs(local_n.x) > 0.5 ? local_pos.zy : local_pos.xy) * wall_scale;
			t = texture(wall_tex, uv).rgb;
		}
		base = mix(base, base * t * tex_brightness, tex_mix);
	}
	if (tex_mix > 0.0 && COLOR.a > 0.995 && COLOR.a <= 0.998) {  // rock: triplanar, same on every face
		vec3 w = pow(abs(local_n), vec3(4.0));
		w /= w.x + w.y + w.z + 1e-4;
		vec3 t = texture(rock_tex, local_pos.zy * 0.2).rgb * w.x + texture(rock_tex, local_pos.xz * 0.2).rgb * w.y
				+ texture(rock_tex, local_pos.xy * 0.2).rgb * w.z;
		base = mix(base, base * t * tex_brightness, tex_mix);
	}
	if (tex_mix > 0.0 && COLOR.a > 0.985 && COLOR.a < 0.995) {  // crates (and their bands, which just darken it)
		base = mix(base, base * texture(crate_tex, UV).rgb * crate_brightness, tex_mix);
	}
	if (COLOR.a < 0.985) {  // plates + doors: rusty metal panel with a glowing rim; alpha < 0.975 = pressed / open
		vec2 uvd = (abs(local_n.y) > 0.5 ? local_pos.xz : (abs(local_n.x) > 0.5 ? local_pos.zy : local_pos.xy)) * 0.5;
		vec2 dd = min(UV, UV2 - UV);
		float rim = 1.0 - smoothstep(0.03, 0.09, min(dd.x, dd.y));
		float lit = COLOR.a < 0.975 ? 1.0 : 0.45;
		base = (texture(device_tex, uvd).rgb * 1.5) * (0.5 + 0.5 * COLOR.r);
		base = mix(base, device_glow * 1.4, rim * lit);
	}
	if (xray <= 0.001) {
		ALBEDO = base;
	} else {
		vec2 d = min(UV, UV2 - UV) / max(fwidth(UV), vec2(1e-5));
		float edge = 1.0 - smoothstep(edge_px, edge_px + 1.0, min(d.x, d.y));

		float near_goal = 1.0 - smoothstep(goal_radius - 0.05, goal_radius, distance(world_pos, goal_pos));
		vec3 cam = CAMERA_POSITION_WORLD;
		float in_sight = 0.0;  // the orb itself is drawn through walls now: no cone to the goal
		bool in_wall = all(greaterThan(world_pos, lens_min - 0.02)) && all(lessThan(world_pos, lens_max + 0.02));
		if (lens > 0.0 && in_wall) {
			in_sight = max(in_sight, lens * sight_cone(world_pos, cam, lens_pos, lens_radius, 0.3));
		}

		vec3 from_feet = world_pos - feet;
		float depth = dot(from_feet, ground_down);
		if (depth > -0.05 && depth < ground_depth && length(from_feet - ground_down * depth) < ground_radius) {
			in_sight = max(in_sight, ground);
		}

		// soft edge: the cut-out fades out through screen-space dither instead of a hard cut
		float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (in_sight * xray > dither && edge < 0.5) {
			discard;  // in the way: see-through, outline only
		}
		float lum = dot(base, vec3(0.3, 0.59, 0.11));
		vec3 col = mix(base, tint * (0.35 + 0.7 * lum), xray);
		vec3 ec = edge_color * 1.3;
		ALBEDO = mix(col, ec, edge * xray);
	}
}
