shader_type spatial;
// All level geometry (rooms, crates, doors, plates). Normally just the baked vertex colour.
// With xray > 0: everything goes blue-grey with glowing box outlines; a cone from the eye to the
// goal turns see-through (outlines only); a sphere around the goal stays solid and turns gold.
// UV = position on the box face in metres, UV2 = that face's size (both set in _add_box).
render_mode unshaded, cull_disabled;

uniform float xray = 0.0;
uniform vec3 goal_pos;                 // world space, set by glued_space.gd
uniform float goal_radius = 2.0;       // area around the goal kept solid + highlighted
uniform float eye_radius = 0.4;        // cone radius at the eye...
uniform vec3 tint : source_color = vec3(0.35, 0.5, 0.75);
uniform vec3 edge_color : source_color = vec3(0.55, 0.9, 1.0);
uniform vec3 goal_area_color : source_color = vec3(1.0, 0.78, 0.3);
uniform float edge_px = 1.5;           // outline width in pixels

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
		vec3 ab = goal_pos - cam;
		float t_raw = dot(world_pos - cam, ab) / dot(ab, ab);
		float t = clamp(t_raw, 0.0, 1.0);
		float r = mix(eye_radius, goal_radius, t);      // ...widening to the goal area
		float in_sight = (1.0 - smoothstep(r, r + 0.3, distance(world_pos, cam + ab * t))) * (1.0 - near_goal) * step(t_raw, 1.0);  // only between eye and goal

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
