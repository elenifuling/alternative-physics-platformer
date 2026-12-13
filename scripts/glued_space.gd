extends Node3D
## The glued room.
## Level geometry lives in the room's local frame (a box centred on the origin).
## W maps that local frame into the scene. The player never teleports: when they leave the box,
## W changes instead. So a mirror gluing mirrors the world, never the player.
## Copies of the room are drawn at every nearby gluing transform, so walls look see-through.

signal wrapped(mirrored: bool)

@export var copy_radius := 1.6        ## draw copies whose centre is within this many room diagonals
@export var max_copies := 160
@export var show_edges := false      ## wireframe of the room box (gives the trick away)
@export var haze_style := 2           ## 0 flat, 1 shimmer, 2 clears up close, 3 opaque
@export var haze_opacity := 0.97
@export var haze_inset := 0.02        ## pull sheets into the room so they don't z-fight the next copy's faces
@export var plate_size := 1.4
@export var plate_color := Color(0.85, 0.2, 0.25)
@export var plate_on_color := Color(0.3, 0.9, 0.4)
@export var door_color := Color(0.6, 0.15, 0.2)
@export var edge_thickness := 0.06
@export var edge_color := Color(0.9, 0.9, 1.0)
@export var goal_color := Color(1.0, 0.85, 0.1)
@export var goal_size := 0.8
@export var goal_reach := 1.2
@export var xray_time := 2.5          ## seconds the goal shows through walls at level start (X shows it for as long as it is held)
@export var xray_fade_speed := 4.0   ## x-ray on/off blend per second
@export var xray_start_delay := 0.6  ## level start: normal view this long before the x-ray kicks in
@export var mover_solid_below := 0.15  ## movers are solid only at or below this world speed (see WorldClock)
@export var rod_thickness := 0.15
@export var rod_color := Color(0.75, 0.75, 0.85)
@export var crate_size := 1.0
@export var crate_color := Color(0.8, 0.88, 0.95)
@export var crate_push_speed := 3.0
@export var crate_gravity := 20.0
@export var crate_max_fall := 30.0

var level: Dictionary
var room_size := Vector3.ONE
var half := Vector3.ONE
var gens: Array[Transform3D] = []     # T_x, T_x^-1, T_y, T_y^-1, T_z, T_z^-1
var copies: Array[Transform3D] = []   # copy frame -> home local frame
var W := Transform3D.IDENTITY         # home local frame -> scene

var _visual_root: Node3D
var _collision_root: Node3D
var _bodies: Array[StaticBody3D] = []
var _body_copy: Array[int] = []
var _solid_centres: Array[Vector3] = []

## Crates: state lives in room-local coords (_crate_pos/_crate_vel); the physics body sits at the
## copy of that point nearest `focus` (the player), so it can be pushed through any wall.
var focus: Node3D
var _crates: Array[CharacterBody3D] = []
var _crate_pos: Array[Vector3] = []
var _crate_vel: Array[Vector3] = []
var _crate_push: Array[Vector3] = []
var _crate_frame: Array[Transform3D] = []   # crate's copy frame -> scene, as last placed
var _crate_mm: MultiMesh

## Movers: [centre, size, travel, period, colour]. They shuttle to centre + travel and back on the
## WorldClock. Like crates, one physics body sits at the copy nearest the player.
## Pendulums: [pivot, platform size, rod length, period, colour, swing degrees]. They swing along x,
## platform always level, and are otherwise movers: they follow the plain movers in _movers.
var _movers: Array = []
var _first_pendulum := 0
var _rod_vis: Array[MultiMesh] = []
var _hole_mat: ShaderMaterial
var _mover_bodies: Array[StaticBody3D] = []
var _mover_vis: Array[MultiMesh] = []
var _mover_phase: Array[float] = []

## Room-local body centres of critters, kept up to date by monsters.gd. They hold plates like crates.
var critters: Array[Vector3] = []

## Plates: [floor-top centre, id]. Doors: [centre, size, id], solid while no plate with its id is held.
const HAZE_NAMES := ["flat", "shimmer", "clears up close", "opaque"]
var _haze_mat: ShaderMaterial
var _plates: Array = []
var _plate_vis: Array = []   # [up MultiMeshInstance3D, pressed MultiMeshInstance3D]
var _doors: Array = []
var _door_vis: Array[MultiMeshInstance3D] = []
var _door_closed: Array[bool] = []
var _far_vis: Array[Node3D] = []   # room + haze meshes of every copy except home (index 0)
var _home_only := false
var _door_shape_start := 0   # door shapes come after the box shapes in every body


func load_level(lv: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	_bodies.clear()
	_body_copy.clear()
	_solid_centres.clear()
	_crates.clear()
	_mover_bodies.clear()
	_mover_vis.clear()
	_mover_phase.clear()
	_rod_vis.clear()
	_crate_pos.clear()
	_crate_vel.clear()
	_crate_push.clear()
	_crate_frame.clear()
	_plate_vis.clear()
	_door_vis.clear()
	_door_closed.clear()
	_far_vis.clear()
	_home_only = false
	level = lv
	_plates = lv.get("plates", [])
	_doors = lv.get("doors", [])
	_movers = lv.get("movers", []) + lv.get("pendulums", [])
	_first_pendulum = lv.get("movers", []).size()
	room_size = lv["room"]
	half = room_size / 2.0
	gens.clear()
	for t: Transform3D in lv["glue"]:
		gens.append(t)
		gens.append(t.affine_inverse())
	copies = _enumerate_copies()

	_solid_mat = ShaderMaterial.new()
	_solid_mat.shader = preload("res://scripts/solid.gdshader")
	_solid_mat.set_shader_parameter("device_tex", load(TEX_DIR + "plastered_wall_04.jpg"))
	_solid_mat.set_shader_parameter("rock_tex", load(TEX_DIR + "rock_wall_08.jpg"))
	_solid_mat.set_shader_parameter("crate_tex", load(TEX_DIR + "painted_metal_shutter.jpg"))
	cycle_textures(0)
	var mesh := _build_room_mesh()
	_visual_root = Node3D.new()
	add_child(_visual_root)
	_build_xray()
	_build_orbs()
	for g in copies:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = g
		_visual_root.add_child(mi)
		if g != copies[0]:
			_far_vis.append(mi)
	# One haze sheet mesh per copy (separate instances so transparency sorts per room).
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = preload("res://scripts/haze.gdshader")
	_haze_mat.set_shader_parameter("opacity", haze_opacity)
	_haze_mat.render_priority = -1  # before orbs and glass; with depth writes (haze.gdshader) so a far orb is hidden by haze in front, not by haze behind it
	set_haze(haze_style)
	var haze := _build_haze_mesh()
	for g in (copies if lv.get("haze", true) else []):  # level key "haze": false = clear openings
		var hi := MeshInstance3D.new()
		hi.mesh = haze
		hi.material_override = _haze_mat
		hi.transform = g
		_visual_root.add_child(hi)
		if g != copies[0]:
			_far_vis.append(hi)

	# Collision only for the home room and its direct neighbours (faces, edges, corners).
	_collision_root = Node3D.new()
	add_child(_collision_root)
	for b: Array in lv["boxes"]:
		_solid_centres.append(b[0])
	_door_shape_start = _solid_centres.size()
	for d: Array in _doors:
		_solid_centres.append(d[0])
	var near := room_size.length() * 1.01
	for i in copies.size():
		if copies[i].origin.length() > near:
			continue
		var body := StaticBody3D.new()
		for b: Array in lv["boxes"]:
			var shape := BoxShape3D.new()
			shape.size = b[1]
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
		for d: Array in _doors:
			var dshape := BoxShape3D.new()
			dshape.size = d[1]
			var dcs := CollisionShape3D.new()
			dcs.shape = dshape
			body.add_child(dcs)
		_collision_root.add_child(body)
		_bodies.append(body)
		_body_copy.append(i)

	for d: Array in _doors:
		_door_vis.append(_copies_mmi(_box_mesh(d[0], d[1], Color(1, 1, 1, DEVICE_A))))
		_door_closed.append(true)
	for pl: Array in _plates:
		var top: Vector3 = pl[0]
		var sz := Vector3(plate_size, 0.12, plate_size)
		var up := _copies_mmi(_box_mesh(top + Vector3(0, 0.06, 0), sz, Color(1, 1, 1, DEVICE_A)))
		var down := _copies_mmi(_box_mesh(top + Vector3(0, 0.01, 0), sz, Color(1, 1, 1, DEVICE_ON_A)))
		down.visible = false
		_plate_vis.append([up, down])

	for m: Array in _movers:
		var mbody := StaticBody3D.new()
		var mshape := BoxShape3D.new()
		mshape.size = m[1]
		var mcs := CollisionShape3D.new()
		mcs.shape = mshape
		mbody.add_child(mcs)
		_collision_root.add_child(mbody)
		_mover_bodies.append(mbody)
		_mover_vis.append(_copies_mmi(_box_mesh(Vector3.ZERO, m[1], m[4])).multimesh)
		_mover_phase.append(0.0)
	for m: Array in lv.get("pendulums", []):
		# One rod down each side, so the rider can see ahead.
		var rod := Vector3(rod_thickness, m[2], rod_thickness)
		var side: float = (m[1].z - rod_thickness) / 2.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for z in [-side, side]:
			_add_box(st, Vector3(0, -m[2] / 2.0, z), rod, rod_color)
		st.set_material(_solid_mat)
		_rod_vis.append(_copies_mmi(st.commit()).multimesh)
	_hole_mat = ShaderMaterial.new()
	_hole_mat.shader = preload("res://scripts/black_hole.gdshader")
	for h: Array in lv.get("black_holes", []):
		_build_black_hole(h[0], h[1], h[2])

	var crate_list: Array = lv.get("crates", [])
	_crate_mm = MultiMesh.new()
	_crate_mm.transform_format = MultiMesh.TRANSFORM_3D
	_crate_mm.mesh = _build_crate_mesh()
	_crate_mm.instance_count = copies.size() * crate_list.size()
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _crate_mm
	_visual_root.add_child(mmi)
	for p: Vector3 in crate_list:
		var cb := CharacterBody3D.new()
		var cshape := BoxShape3D.new()
		cshape.size = Vector3.ONE * crate_size
		var ccs := CollisionShape3D.new()
		ccs.shape = cshape
		cb.add_child(ccs)
		_collision_root.add_child(cb)
		_crates.append(cb)
		_crate_pos.append(p)
		_crate_vel.append(Vector3.ZERO)
		_crate_push.append(Vector3.ZERO)
		_crate_frame.append(Transform3D.IDENTITY)

	W = Transform3D.IDENTITY
	_apply_w()


## Call after the body moves. If it left the box, re-glue the world around it.
func check_wrap(body: Node3D) -> void:
	var changed := false
	for _i in 6:
		var q := W.affine_inverse() * body.global_position
		var axis := -1
		for a in 3:
			if absf(q[a]) > half[a]:
				axis = a
				break
		if axis < 0:
			break
		W = W * (gens[2 * axis + 1] if q[axis] > 0.0 else gens[2 * axis])
		changed = true
	if not changed:
		return
	W.basis = Basis(W.basis.x.round(), W.basis.y.round(), W.basis.z.round())
	# Recentre so coordinates never drift far from the origin.
	var shift := -body.global_position
	body.global_position += shift
	W.origin += shift
	_apply_w()
	wrapped.emit(is_mirrored())


## Player calls this for each slide collision. Pushes snap to the crate's local x or z axis.
func push_crate(collider: Object, dir: Vector3) -> void:
	if not collider is CharacterBody3D:
		return
	var i := _crates.find(collider)
	if i < 0:
		return
	var d := _crate_frame[i].basis.inverse() * dir
	d.y = 0.0
	if d.length() < 0.5:
		return  # mostly vertical contact (standing on it / bumping from below)
	if absf(d.x) > absf(d.z):
		d = Vector3(signf(d.x), 0, 0)
	else:
		d = Vector3(0, 0, signf(d.z))
	_crate_push[i] = d * crate_push_speed


## Black hole on the floor of a pit: a swirling disc filling `area` (x, z) and a black dome.
## A dome, not a ball: anything below the room would show up at its top.
## Only the looks: the level's "kill_y" is what kills.
func _build_black_hole(centre: Vector3, radius: float, area: Vector2) -> void:
	var disc := PlaneMesh.new()
	disc.size = area
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius
	ball.is_hemisphere = true
	_hole_mat.set_shader_parameter("horizon", radius)
	for mesh: PrimitiveMesh in [disc, ball]:
		mesh.material = _hole_mat
		var mm := _copies_mmi(mesh).multimesh
		for k in copies.size():
			mm.set_instance_transform(k, copies[k] * Transform3D(Basis.IDENTITY, centre))


## True once a room-local point has fallen past the level's "kill_y".
func is_deadly(p: Vector3) -> bool:
	return to_local_room(p).y < float(level.get("kill_y", -INF))


## Put the room back where it was at level start, so room-local and scene coords match again.
func go_home() -> void:
	W = Transform3D.IDENTITY
	_apply_w()


## Pendulum angle from straight down, in radians. Starts at the -x end.
func _swing_angle(i: int) -> float:
	return -deg_to_rad(_movers[i][5]) * cos(_mover_phase[i] * TAU)


func _mover_pos(i: int) -> Vector3:
	if i >= _first_pendulum:
		var a := _swing_angle(i)
		return _movers[i][0] + Vector3(sin(a), -cos(a), 0) * float(_movers[i][2])
	return _movers[i][0] + _movers[i][2] * (0.5 - 0.5 * cos(_mover_phase[i] * TAU))


func _update_movers(delta: float) -> void:
	for i in _movers.size():
		var before := _mover_pos(i)
		_mover_phase[i] = fposmod(_mover_phase[i] + WorldClock.scaled(delta) / float(_movers[i][3]), 1.0)
		var p := _mover_pos(i)
		var m := _place_mover(i)
		# The body is placed, not moved, so a wrap never looks like motion. This carries riders.
		_mover_bodies[i].constant_linear_velocity = m.basis * (p - before) / delta
		# Too fast to touch: the player passes through instead of being launched.
		(_mover_bodies[i].get_child(0) as CollisionShape3D).set_deferred("disabled", WorldClock.time_scale > mover_solid_below)
		for k in copies.size():
			_mover_vis[i].set_instance_transform(k, copies[k] * Transform3D(Basis.IDENTITY, p))
		if i >= _first_pendulum:
			var rod := Transform3D(Basis(Vector3.BACK, _swing_angle(i)), _movers[i][0])
			for k in copies.size():
				_rod_vis[i - _first_pendulum].set_instance_transform(k, copies[k] * rod)


func _place_mover(i: int) -> Transform3D:
	var p := _mover_pos(i)
	var m: Transform3D = W * copies[_nearest_copy(p)]
	# A mirrored box is still a box: cancel the reflection, physics can't take it.
	var b := m.basis * Basis.from_scale(Vector3(-1, 1, 1)) if m.basis.determinant() < 0.0 else m.basis
	_mover_bodies[i].global_transform = Transform3D(b, m * p)
	return m


func _physics_process(delta: float) -> void:
	_update_movers(delta)
	for i in _crates.size():
		_place_crate(i)
		var m := _crate_frame[i]
		var body := _crates[i]
		var v := _crate_vel[i]
		if body.is_on_floor() and v.y < 0.0:
			v.y = 0.0
		v.y = maxf(v.y - crate_gravity * delta, -crate_max_fall)
		v.x = _crate_push[i].x
		v.z = _crate_push[i].z
		_crate_push[i] = Vector3.ZERO
		body.up_direction = (m.basis * Vector3.UP).normalized()
		body.velocity = m.basis * v
		body.move_and_slide()
		var inv := m.affine_inverse()
		var p := inv * body.global_position
		v = inv.basis * body.velocity
		for _k in 6:  # wrap back into the home box
			var axis := -1
			for a in 3:
				if absf(p[a]) > half[a]:
					axis = a
					break
			if axis < 0:
				break
			var g := gens[2 * axis] if p[axis] > 0.0 else gens[2 * axis + 1]
			p = g * p
			v = g.basis * v
		_crate_pos[i] = p
		_crate_vel[i] = v
		_place_crate(i)
	_update_crate_visuals()
	_update_plates()


func set_haze(style: int) -> void:
	haze_style = posmod(style, HAZE_NAMES.size())
	_haze_mat.set_shader_parameter("style", haze_style)


## Plates are held by the player or any crate standing on them (in any nearby copy).
func _update_plates() -> void:
	if _plates.is_empty():
		return
	var player := to_local_room(focus.global_position) if focus else Vector3(INF, INF, INF)
	var held := {}
	for i in _plates.size():
		var top: Vector3 = _plates[i][0]
		var on := _on_plate(player, top)
		for c in _crate_pos + critters:
			on = on or _on_plate(c, top)
		_plate_vis[i][0].visible = not on
		_plate_vis[i][1].visible = on
		if on:
			held[_plates[i][1]] = true
	for j in _doors.size():
		var d: Array = _doors[j]
		var closed := not held.has(d[2])
		if closed and not _door_closed[j] and _door_blocked(d, player):
			closed = false  # never close a door on something
		if closed == _door_closed[j]:
			continue
		_door_closed[j] = closed
		_door_vis[j].visible = closed
		for b in _bodies:
			(b.get_child(_door_shape_start + j) as CollisionShape3D).set_deferred("disabled", not closed)


## Floor-top centre of the plate nearest room-local point p, or Vector3.INF if there are none.
func nearest_plate(p: Vector3) -> Vector3:
	var best := Vector3.INF
	for pl: Array in _plates:
		if not best.is_finite() or p.distance_squared_to(pl[0]) < p.distance_squared_to(best):
			best = pl[0]
	return best


func _on_plate(q: Vector3, top: Vector3) -> bool:
	var r := plate_size / 2.0 + 0.2
	for k in _body_copy:
		var d := copies[k].affine_inverse() * q - top
		if absf(d.x) < r and absf(d.z) < r and d.y > 0.0 and d.y < 1.3:
			return true
	return false


func _door_blocked(d: Array, player: Vector3) -> bool:
	var box := AABB(d[0] - d[1] / 2.0, d[1])
	for k in _body_copy:
		var inv := copies[k].affine_inverse()
		if box.grow(0.5).has_point(inv * player):
			return true
		for c in _crate_pos + critters:
			if box.grow(0.5).has_point(inv * c):
				return true
	return false


## A MultiMesh with one instance per room copy, under the visual root.
## Intro zoom-out: draw only the home room (copy 0), so the pulled-back camera sees no neighbours.
func set_home_only(on: bool) -> void:
	_home_only = on
	for n in _far_vis:
		n.visible = not on
	for c in _visual_root.get_children():
		if c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			var per := maxi(mm.instance_count / copies.size(), 1)
			mm.visible_instance_count = mini(per, mm.instance_count) if on else -1


func _copies_mmi(mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = copies.size()
	for k in copies.size():
		mm.set_instance_transform(k, copies[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	_visual_root.add_child(mmi)
	return mmi


func _box_mesh(centre: Vector3, sz: Vector3, color: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, centre, sz, color)
	st.set_material(_solid_mat)
	return st.commit()


## Quads on the +x, +y, +z faces only: every face plane of the tiling is the + face of exactly
## one copy, so no two sheets overlap.
func _build_haze_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in 3:
		var u := (a + 1) % 3
		var v := (a + 2) % 3
		var corners: Array[Vector3] = []
		for su in [-1.0, 1.0]:
			for sv in [-1.0, 1.0]:
				var p := Vector3.ZERO
				p[a] = half[a] - haze_inset
				p[u] = su * half[u]
				p[v] = sv * half[v]
				corners.append(p)
		for idx in [0, 1, 3, 0, 3, 2]:
			var p: Vector3 = corners[idx]
			st.set_uv(Vector2(p[u], p[v]) / 4.0)
			st.add_vertex(p)
	return st.commit()


## Put the crate's body at the copy of its room-local position nearest the player.
func _place_crate(i: int) -> void:
	var p := _crate_pos[i]
	var m: Transform3D = W * copies[_nearest_copy(p)]
	_crate_frame[i] = m
	_crates[i].global_transform = Transform3D(Basis.IDENTITY, m * p)  # a cube: rotation doesn't matter


## The gluing that brings a room-local point that left the box back inside it.
func wrap_local(p: Vector3) -> Transform3D:
	var total := Transform3D.IDENTITY
	for _i in 6:
		var axis := -1
		for a in 3:
			if absf(p[a]) > half[a]:
				axis = a
				break
		if axis < 0:
			break
		var g := gens[2 * axis] if p[axis] > 0.0 else gens[2 * axis + 1]
		p = g * p
		total = g * total
	return total


## Line of sight between two scene points. Glass is see-through; walls, doors and crates are not.
func can_see(from: Vector3, to: Vector3, ignore: CollisionObject3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [ignore.get_rid()])
	var step := from.direction_to(to) * 0.01
	for _i in 12:
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return true
		if not _is_glass(hit):
			return false
		query.from = hit["position"] + step
	return false


## The surface a shot from `from` along `dir` lands on: {position, normal, through, miss} in scene coords.
## `miss` means there is no surface within `reach`; position is then the end of the ray. Glass is skipped; with `through`, so is the first thing that isn't glass, and the result's
## "wall" is the scene-space box that was skipped.
func aim_ray(from: Vector3, dir: Vector3, reach: float, through: bool, ignore: CollisionObject3D) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 0xFFFFFFFF, [ignore.get_rid()])
	var skipped := not through
	var wall := AABB()
	for _i in 24:
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		query.from = hit["position"] + dir * 0.01
		if _is_glass(hit):
			continue
		if not skipped:
			skipped = true
			wall = _solid_bounds(hit)
			continue
		# A surface buried in the solid we are passing through (touching walls) doesn't count.
		if in_solid(hit["position"] - dir * 0.1):
			wall = wall.merge(_solid_bounds(hit))
			continue
		return {"position": hit["position"], "normal": hit["normal"], "through": through, "wall": wall, "miss": false}
	return {"position": from + dir * reach, "normal": -dir, "through": through, "wall": wall, "miss": true}


## Every solid box right now, room-local: level boxes (glass too) and closed doors.
func solids() -> Array[AABB]:
	var out: Array[AABB] = []
	for b: Array in level["boxes"]:
		out.append(AABB(b[0] - b[1] / 2.0, b[1]))
	for j in _doors.size():
		if _door_closed[j]:
			out.append(AABB(_doors[j][0] - _doors[j][1] / 2.0, _doors[j][1]))
	return out


## Scene-space box of whatever a ray hit. Gluings only turn rooms by quarter turns, so it stays a box.
func _solid_bounds(hit: Dictionary) -> AABB:
	var shape: int = hit["shape"]
	var body := _bodies.find(hit["collider"]) if hit["collider"] is StaticBody3D else -1
	if body < 0:
		return AABB(hit["position"], Vector3.ZERO).grow(crate_size)  # a crate or a moving platform
	var box: Array = level["boxes"][shape] if shape < _door_shape_start else _doors[shape - _door_shape_start]
	return W * copies[_body_copy[body]] * AABB(box[0] - box[1] / 2.0, box[1])


func in_solid(scene_point: Vector3) -> bool:
	var p := to_local_room(scene_point)
	p = wrap_local(p) * p
	for box in solids():
		if box.has_point(p):
			return true
	return false


func _is_glass(hit: Dictionary) -> bool:
	var shape: int = hit["shape"]
	return hit["collider"] is StaticBody3D and hit["collider"] in _bodies and shape < _door_shape_start \
			and (level["boxes"][shape][2] as Color).a < 1.0


## Which copy of room-local point p is closest to the player.
func _nearest_copy(p: Vector3) -> int:
	var target := to_local_room(focus.global_position) if focus else Vector3.ZERO
	var best := 0
	var best_d := INF
	for k in _body_copy:
		var d := (copies[k] * p).distance_squared_to(target)
		if d < best_d:
			best_d = d
			best = k
	return best


func _update_crate_visuals() -> void:
	var n := copies.size()
	for i in _crates.size():
		var t := Transform3D(Basis.IDENTITY, _crate_pos[i])
		for k in n:
			_crate_mm.set_instance_transform(k * _crates.size() + i, copies[k] * t)  # home copies first


func down() -> Vector3:
	return (W.basis * Vector3.DOWN).normalized()


func is_mirrored() -> bool:
	return W.basis.determinant() < 0.0


func to_local_room(p: Vector3) -> Vector3:
	return W.affine_inverse() * p


func at_goal(p: Vector3) -> bool:
	return level.has("goal") and to_local_room(p).distance_to(level["goal"]) < goal_reach


func _apply_w() -> void:
	_visual_root.transform = W
	# Physics can't take mirrored transforms. A mirrored box is still a box, so cancel the
	# reflection on the body and mirror each shape's position instead.
	var flip := Basis.from_scale(Vector3(-1, 1, 1))
	for i in _bodies.size():
		var m: Transform3D = W * copies[_body_copy[i]]
		var mirrored := m.basis.determinant() < 0.0
		if mirrored:
			m.basis = m.basis * flip
		_bodies[i].transform = m
		var shapes := _bodies[i].get_children()
		for j in shapes.size():
			var c := _solid_centres[j]
			(shapes[j] as Node3D).position = Vector3(-c.x, c.y, c.z) if mirrored else c
	for i in _crates.size():
		_place_crate(i)
	for i in _movers.size():
		_place_mover(i)


func _enumerate_copies() -> Array[Transform3D]:
	var radius := room_size.length() * copy_radius
	var out: Array[Transform3D] = [Transform3D.IDENTITY]
	var seen := {_key(Transform3D.IDENTITY): true}
	var frontier: Array[Transform3D] = [Transform3D.IDENTITY]
	while not frontier.is_empty() and out.size() < max_copies:
		var next: Array[Transform3D] = []
		for g in frontier:
			for t in gens:
				var h := g * t
				if h.origin.length() > radius:
					continue
				var k := _key(h)
				if seen.has(k):
					continue
				seen[k] = true
				out.append(h)
				next.append(h)
		frontier = next
	return out


func _key(t: Transform3D) -> String:
	return "%s|%s%s%s" % [t.origin.snapped(Vector3.ONE * 0.01), t.basis.x.round(), t.basis.y.round(), t.basis.z.round()]


## One merged mesh per room (one draw call per copy). Unshaded with lighting baked into vertex
## colours in the room's own frame, so every copy is lit identically and wraps don't pop.
func _build_room_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in level["boxes"]:
		if (b[2] as Color).a >= 1.0:
			# A 4th entry "rock" asks for the rock texture on every face (vertex alpha 0.998, see solid.gdshader)
			_add_box(st, b[0], b[1], Color(b[2], 0.998) if b.size() > 3 and b[3] == "rock" else b[2])
	for a in (3 if show_edges else 0):
		for s1 in [-1.0, 1.0]:
			for s2 in [-1.0, 1.0]:
				var c := Vector3.ZERO
				c[(a + 1) % 3] = s1 * half[(a + 1) % 3]
				c[(a + 2) % 3] = s2 * half[(a + 2) % 3]
				var sz := Vector3.ONE * edge_thickness
				sz[a] = room_size[a]
				_add_box(st, c, sz, edge_color)
	st.set_material(_solid_mat)
	var mesh := st.commit()
	# Glass (box colour alpha < 1): second, transparent surface. Still solid: collision uses all boxes.
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any_glass := false
	for b: Array in level["boxes"]:
		if (b[2] as Color).a < 1.0:  # drawn 1 cm smaller per side so it never shares a plane (z-fighting)
			_add_box(gst, b[0], b[1] - Vector3.ONE * 0.02, b[2])
			any_glass = true
	if any_glass:
		var gmat := ShaderMaterial.new()
		gmat.shader = preload("res://scripts/glass.gdshader")
		gst.set_material(gmat)
		gst.commit(mesh)
	return mesh


## X-ray: solid.gdshader tints the level / opens a see-through cone to the home copy's goal, and
## the goal itself glows on top of everything. Plays at level start; hold X for more.
var _solid_mat: ShaderMaterial

## Poly Haven texture sets for [floor, wall, ceiling]. T key cycles through them (set 0 = flat colours).
const TEX_DIR := "res://assets/tex/"
const DEVICE_A := 0.98     ## vertex alpha that tells solid.gdshader "plate/door" (idle); DEVICE_ON_A = pressed (brighter rim)
const DEVICE_ON_A := 0.97
const TEX_SETS := [
	[],
	["interior_tiles", "white_stucco_02", "white_stucco"],
	["terrazzo_tiles", "white_stucco", "white_stucco_02"],
	["concrete_floor_worn_001", "plaster_grey_04", "concrete_wall_003"],
	["marble_01", "marble_01", "marble_01"],
	["slate_floor_02", "rock_wall_08", "concrete_wall_008"],
]
var _tex_set := 1

func cycle_textures(step := 1) -> String:
	_tex_set = (_tex_set + step) % TEX_SETS.size()
	var set: Array = TEX_SETS[_tex_set]
	var ok := not set.is_empty()
	if ok:
		var names := ["floor_tex", "wall_tex", "ceil_tex"]
		for i in 3:
			var path: String = TEX_DIR + set[i] + ".jpg"
			if ResourceLoader.exists(path):
				_solid_mat.set_shader_parameter(names[i], load(path))
			else:
				ok = false  # not imported yet: click into the Godot editor once
	_solid_mat.set_shader_parameter("tex_mix", 1.0 if ok else 0.0)
	return "flat" if set.is_empty() else str(set)
var _xray: Node3D
var _xray_mat: ShaderMaterial
var _xray_left := 0.0
var _xray_wait := 0.0
var _xray_amt := 0.0


## The goal is a glowing orb (orb.gdshader), one billboard per room copy.
func _build_orbs() -> void:
	if not level.has("goal"):
		return
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/orb.gdshader")
	m.set_shader_parameter("quad_size", goal_size * 3.75)
	quad.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = copies.size()
	for k in copies.size():
		mm.set_instance_transform(k, copies[k] * Transform3D(Basis(), level["goal"]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	_visual_root.add_child(mmi)


func _build_xray() -> void:
	# The x-ray goal is the same orb, drawn through walls (orb.gdshader with depth test off).
	var sh := (preload("res://scripts/orb.gdshader") as Shader).duplicate() as Shader
	sh.code = sh.code.replace("fog_disabled;", "fog_disabled, depth_test_disabled;")
	_xray_mat = ShaderMaterial.new()
	_xray_mat.shader = sh
	_xray_mat.render_priority = 10
	_xray_mat.set_shader_parameter("quad_size", goal_size * 3.75)
	_xray_mat.set_shader_parameter("strength", 0.0)
	_xray_mat.set_shader_parameter("ring", 1.0)
	_xray = Node3D.new()
	_xray.position = level.get("goal", Vector3.DOWN * 1000.0)  # no goal: nothing to point at
	var mi := MeshInstance3D.new()
	var bm := QuadMesh.new()
	bm.size = Vector2.ONE
	bm.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	mi.mesh = bm
	mi.material_override = _xray_mat
	_xray.add_child(mi)
	_visual_root.add_child(_xray)
	_xray_amt = 0.0
	if level.has("goal"):
		xray(xray_start_delay)
	else:
		_xray_left = 0.0
		_xray_wait = 0.0


func xray_amount() -> float:
	return _xray_amt


## Let the x-ray also open a hole in `wall` (scene space) towards `target`: the reverse gun's aim.
func set_lens(target: Vector3, wall: AABB, amount: float) -> void:
	_solid_mat.set_shader_parameter("lens_pos", target)
	_solid_mat.set_shader_parameter("lens_min", wall.position)
	_solid_mat.set_shader_parameter("lens_max", wall.end)
	_solid_mat.set_shader_parameter("lens", amount)


func xray(delay := 0.0, time := -1.0) -> void:
	_xray_wait = delay
	_xray_left = xray_time if time < 0.0 else time


func _process(delta: float) -> void:
	if _hole_mat:
		_hole_mat.set_shader_parameter("now", WorldClock.now)
	if _xray == null or not is_instance_valid(_xray):
		return
	if _xray_wait > 0.0:
		_xray_wait -= minf(delta, 0.05)  # load hitch frames would skip the delay
	else:
		_xray_left = maxf(_xray_left - delta, 0.0)
	var on := (_xray_wait <= 0.0 and _xray_left > 0.0) or (InputMap.has_action("xray") and Input.is_action_pressed("xray"))
	_xray_amt = move_toward(_xray_amt, 1.0 if on else 0.0, xray_fade_speed * delta)
	_xray.visible = _xray_amt > 0.0
	_solid_mat.set_shader_parameter("xray", _xray_amt)
	_solid_mat.set_shader_parameter("goal_pos", _xray.global_position)
	_solid_mat.set_shader_parameter("ground", 0.0)  # floor under the player stays solid
	if focus:
		_solid_mat.set_shader_parameter("ground_down", down())
		_solid_mat.set_shader_parameter("feet", focus.global_position + down() * 0.8)
	if _haze_mat:  # the x-ray sees through it
		_haze_mat.set_shader_parameter("opacity", haze_opacity * (1.0 - _xray_amt))
	_xray_mat.set_shader_parameter("strength", _xray_amt)


const CRATE_MODEL := "res://assets/models/wooden_crate_01/wooden_crate_01_1k.gltf"  # Poly Haven
const CRATE_MODEL_TEX := "res://assets/models/wooden_crate_01/textures/wooden_crate_01_diff_1k.jpg"
@export var crate_model_brightness := 1.5  ## the model's albedo is dark and the scene is unshaded

## Poly Haven chest, merged into one mesh and stretched to fill the crate_size cube (the chest is
## not cube-shaped, and the collision is). Face shading is baked into vertex colours like the boxes.
func _model_crate_mesh() -> ArrayMesh:
	var scene := load(CRATE_MODEL) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate() as Node3D
	var parts: Array = []  # [mesh, transform from root]
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node3D = it[0]
		var t: Transform3D = it[1] * n.transform if n != root else it[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			parts.append([(n as MeshInstance3D).mesh, t])
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, t])
	var box := AABB()
	var first := true
	for part in parts:
		var m: Mesh = part[0]
		var bb: AABB = part[1] * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	root.free()
	if first:
		return null
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load(CRATE_MODEL_TEX)
	mat.albedo_color = Color(crate_model_brightness, crate_model_brightness, crate_model_brightness)
	var out := ArrayMesh.new()
	var centre := box.get_center()
	var k := Vector3.ONE * crate_size / box.size.max(Vector3.ONE * 1e-4)
	for part in parts:
		var m: Mesh = part[0]
		var xf: Transform3D = part[1]
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var cols := PackedColorArray()
			cols.resize(verts.size())
			for i in verts.size():
				verts[i] = (xf * verts[i] - centre) * k
				var nn := (xf.basis * norms[i]).normalized()
				var shade := maxf(nn.y, 0.0) + 0.5 * maxf(-nn.y, 0.0) + 0.75 * absf(nn.x) + 0.62 * absf(nn.z)
				cols[i] = Color(shade, shade, shade, 1.0)
				norms[i] = nn
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_COLOR] = cols
			arr[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, mat)
	return out


func _build_crate_mesh() -> ArrayMesh:
	var model := _model_crate_mesh()
	if model:
		return model
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3.ZERO, Vector3.ONE * crate_size, Color(crate_color, 0.99))  # alpha 0.99 = "don't texture" for solid.gdshader
	# darker bands so crates read as crates, not level blocks
	var band := Color(crate_color.darkened(0.45), 0.99)
	for a in 3:
		var sz := Vector3.ONE * (crate_size + 0.02)
		sz[a] = crate_size * 0.2
		_add_box(st, Vector3.ZERO, sz, band)
	st.set_material(_solid_mat)
	return st.commit()


func _add_box(st: SurfaceTool, centre: Vector3, sz: Vector3, color: Color) -> void:
	var h := sz / 2.0
	for a in 3:
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[a] = s
			var u := Vector3.ZERO
			u[(a + 1) % 3] = h[(a + 1) % 3]
			var v := Vector3.ZERO
			v[(a + 2) % 3] = s * h[(a + 2) % 3]
			var c := centre + n * h[a]
			var shade := 0.75 if a == 0 else 0.62
			if a == 1:
				shade = 1.0 if s > 0.0 else 0.5
			st.set_color(Color(color.r * shade, color.g * shade, color.b * shade, color.a))
			st.set_normal(n)
			# UV = position on the face in metres, UV2 = face size: lets the x-ray shader draw outlines.
			var fw := 2.0 * h[(a + 1) % 3]
			var fh := 2.0 * h[(a + 2) % 3]
			st.set_uv2(Vector2(fw, fh))
			for k in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				st.set_uv(Vector2((k.x + 1.0) / 2.0 * fw, (k.y + 1.0) / 2.0 * fh))
				st.add_vertex(c + u * k.x + v * k.y)
