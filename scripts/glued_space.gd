extends Node3D
## The glued room.
## Level geometry lives in the room's local frame (a box centred on the origin).
## W maps that local frame into the scene. The player never teleports: when they leave the box,
## W changes instead. So a mirror gluing mirrors the world, never the player.
## Copies of the room are drawn at every nearby gluing transform, so walls look see-through.

signal wrapped(mirrored: bool)

@export var copy_radius := 1.6        ## draw copies whose centre is within this many room diagonals
@export var max_copies := 160
@export var edge_thickness := 0.06
@export var edge_color := Color(0.9, 0.9, 1.0)
@export var goal_color := Color(1.0, 0.85, 0.1)
@export var goal_size := 0.8
@export var goal_reach := 1.2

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


func load_level(lv: Dictionary) -> void:
	for c in get_children():
		c.queue_free()
	_bodies.clear()
	_body_copy.clear()
	_solid_centres.clear()
	level = lv
	room_size = lv["room"]
	half = room_size / 2.0
	gens.clear()
	for t: Transform3D in lv["glue"]:
		gens.append(t)
		gens.append(t.affine_inverse())
	copies = _enumerate_copies()

	var mesh := _build_room_mesh()
	_visual_root = Node3D.new()
	add_child(_visual_root)
	for g in copies:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = g
		_visual_root.add_child(mi)

	# Collision only for the home room and its direct neighbours (faces, edges, corners).
	_collision_root = Node3D.new()
	add_child(_collision_root)
	for b: Array in lv["boxes"]:
		_solid_centres.append(b[0])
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
		_collision_root.add_child(body)
		_bodies.append(body)
		_body_copy.append(i)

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


func down() -> Vector3:
	return (W.basis * Vector3.DOWN).normalized()


func is_mirrored() -> bool:
	return W.basis.determinant() < 0.0


func to_local_room(p: Vector3) -> Vector3:
	return W.affine_inverse() * p


func at_goal(p: Vector3) -> bool:
	return to_local_room(p).distance_to(level["goal"]) < goal_reach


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
		_add_box(st, b[0], b[1], b[2])
	_add_box(st, level["goal"], Vector3.ONE * goal_size, goal_color)
	for a in 3:
		for s1 in [-1.0, 1.0]:
			for s2 in [-1.0, 1.0]:
				var c := Vector3.ZERO
				c[(a + 1) % 3] = s1 * half[(a + 1) % 3]
				c[(a + 2) % 3] = s2 * half[(a + 2) % 3]
				var sz := Vector3.ONE * edge_thickness
				sz[a] = room_size[a]
				_add_box(st, c, sz, edge_color)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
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
			st.set_color(Color(color.r * shade, color.g * shade, color.b * shade))
			st.set_normal(n)
			for p in [c - u - v, c + u + v, c + u - v, c - u - v, c - u + v, c + u + v]:
				st.add_vertex(p)
