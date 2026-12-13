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

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 inside the cone from the eye to `target`, leaving out a ball of `keep_radius` around it.
float sight_cone(vec3 p, vec3 cam, vec3 target, float end_radius, float keep_radius) {
	vec3 ab = target - cam;
	float t_raw = dot(p - cam, ab) / dot(ab, ab);
	float t = clamp(t_raw, 0.0, 1.0);
	float r = mix(eye_radius, end_radius, t);      // widens towards the target
	float keep = 1.0 - smoothstep(keep_radius - 0.05, keep_radius, distance(p, target));
	return (1.0 - smoothstep(r, r + 0.3, distance(p, cam + ab * t))) * (1.0 - keep) * step(t_raw, 1.0);
}

void fragment() {
	vec3 base = COLOR.rgb;
	if (xray <= 0.001) {
		ALBEDO = base;
	} else {
		vec2 d = min(UV, UV2 - UV) / max(fwidth(UV), vec2(1e-5));
		float edge = 1.0 - smoothstep(edge_px, edge_px + 1.0, min(d.x, d.y));

		float near_goal = 1.0 - smoothstep(goal_radius - 0.05, goal_radius, distance(world_pos, goal_pos));
		vec3 cam = CAMERA_POSITION_WORLD;
		float in_sight = sight_cone(world_pos, cam, goal_pos, goal_radius, goal_radius);
		bool in_wall = all(greaterThan(world_pos, lens_min - 0.02)) && all(lessThan(world_pos, lens_max + 0.02));
		if (lens > 0.0 && in_wall) {
			in_sight = max(in_sight, lens * sight_cone(world_pos, cam, lens_pos, lens_radius, 0.3));
		}

		vec3 from_feet = world_pos - feet;
		float depth = dot(from_feet, ground_down);
		if (depth > -0.05 && depth < ground_depth && length(from_feet - ground_down * depth) < ground_radius) {
			in_sight = max(in_sight, ground);
		}

		if (in_sight * xray > 0.5 && edge < 0.5) {
			discard;  // in the way: see-through, outline only
		}
		float lum = dot(base, vec3(0.3, 0.59, 0.11));
		vec3 col = mix(base, tint * (0.35 + 0.7 * lum), xray);
		col = mix(col, mix(col, goal_area_color, 0.45), near_goal * xray);
		vec3 ec = mix(edge_color, goal_area_color, near_goal) * 1.3;
		ALBEDO = mix(col, ec, edge * xray);
	}
}
