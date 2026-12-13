extends Node3D
## The reverse maglev gun (level key "gun"). Click a surface: the beam starts at the impact point and
## finds its own way back to the gun, round walls and through the gluings (see beam_path.gd). It
## destroys every monster it passes through, and kills the player if it comes through them from behind.
## A copy of the player counts as a surface: aim at one and you shoot yourself in the back.
##
## With the x-ray on (hold X), the shot goes through the first wall and lands on what is behind it.
## Glass never stops a shot being aimed, but the beam still has to go round it.
## This node follows the space's W: the beam is in room-local coords and drawn in every copy.

signal hit_player

const BeamPath = preload("res://scripts/beam_path.gd")
const HUGE_AABB := AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)
const SIDES := 8  # of the beam's tube

@export var default_beam_speed := 32.0  ## metres per second, in real time (level key "beam_speed")
@export var fade_time := 0.4       ## seconds the beam lingers after reaching the gun
@export var beam_radius := 0.07
@export var tip_radius := 0.16     ## glowing ball at the front of the beam
@export var aim_range := 45.0
@export var draw_distance := 33.0  ## only draw the beam in copies whose centre is this close
@export var hurt_radius := 0.3     ## a beam this close to the middle of the player's body kills them...
@export var safe_length := 0.6     ## ...except for its last stretch, which always ends at the gun
@export var death_delay := 0.35    ## seconds between being hit and dying, so you see what happened
@export var follow_length := 4.0   ## this much of the beam bends to stay on the moving gun

var player    # set by main
var space     # GluedSpace, set by main
var monsters  # set by main
var enabled := false
var aim := {}  # what a click would hit: {position, normal, through, self}, scene coords. Empty: nothing

var beam_speed := 0.0
var _search: BeamPath
var _task := -1
var _path := PackedVector3Array()
var _lengths := PackedFloat32Array()
var _head := 0.0
var _checked := 0
var _fade := 0.0
var _kick := 0.0
var _at_self := false  # the current shot was aimed at a copy of the player
var _dying := -1.0     # seconds left to live once hit
var _beam := ArrayMesh.new()
var _beam_copies := MultiMesh.new()
var _beam_mat := ShaderMaterial.new()
var _near: Array[Transform3D] = []  # room copies the beam is drawn in
var _tips := MultiMesh.new()        # one ball per copy
var _tip_view := MultiMeshInstance3D.new()
var _model: Node3D
var _muzzle: Node3D
var _core_mat: StandardMaterial3D
var _marker: MeshInstance3D
var _marker_mat: StandardMaterial3D
var _crosshair: CanvasLayer


func _ready() -> void:
	_beam_mat.shader = preload("res://scripts/beam.gdshader")
	_beam_copies.transform_format = MultiMesh.TRANSFORM_3D
	_beam_copies.mesh = _beam
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _beam_copies
	mmi.material_override = _beam_mat
	mmi.custom_aabb = HUGE_AABB
	add_child(mmi)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 16
	ball.rings = 8
	_tips.transform_format = MultiMesh.TRANSFORM_3D
	_tips.mesh = ball
	_tip_view.multimesh = _tips
	_tip_view.material_override = _flat(Color(0.85, 1.0, 1.0))
	_tip_view.custom_aabb = HUGE_AABB
	add_child(_tip_view)
	_build_model()
	_build_marker()


func _exit_tree() -> void:
	_drop_search()


## Call after the space has loaded a level, and again when the player respawns.
func reset(on: bool, speed: float = default_beam_speed) -> void:
	enabled = on
	beam_speed = speed
	_drop_search()
	_clear_beam()
	_dying = -1.0
	aim = {}
	_near.clear()
	for g: Transform3D in (space.copies if on else []):
		if g.origin.length() <= draw_distance:
			_near.append(g)
	_beam_copies.instance_count = _near.size()
	_tips.instance_count = _near.size()
	for i in _near.size():
		_beam_copies.set_instance_transform(i, _near[i])
	_update_view()


func busy() -> bool:
	return _task >= 0 or not _path.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		fire()


func fire() -> void:
	if not enabled or busy() or aim.is_empty() or player.in_intro():
		return
	var impact: Vector3 = space.to_local_room(aim["position"] + aim["normal"] * 0.05)
	impact = space.wrap_local(impact) * impact
	_search = BeamPath.new(space.half, space.gens, space.solids())
	_task = WorkerThreadPool.add_task(_search.solve.bind(impact, _muzzle_local()))
	_at_self = aim["self"]  # no kick yet: that comes when the beam arrives


func _process(delta: float) -> void:
	if not enabled:
		return
	transform = space.W
	_kick = move_toward(_kick, 0.0, delta * 4.0)
	aim = {} if player.in_intro() else _find_aim()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_start_beam(_search.result)
		_search = null
	if not _path.is_empty():
		_advance_beam(delta)
	_update_view()
	if _dying >= 0.0:
		_dying -= delta
		if _dying < 0.0:
			hit_player.emit()  # this resets the gun


func _find_aim() -> Dictionary:
	var eye: Transform3D = player._cam.global_transform
	var dir := -eye.basis.z.normalized()
	var found: Dictionary = space.aim_ray(eye.origin, dir, aim_range, space.xray_amount() > 0.3, player)
	found["self"] = false
	# Is a copy of the player in the way? With the x-ray, only one behind the skipped wall counts.
	var start := eye.origin
	if (found["wall"] as AABB).has_volume():
		var exit: Variant = (found["wall"] as AABB).intersects_ray(found["position"], -dir)
		if exit is Vector3:
			start = exit
	_aim_at_self(found, start, dir)
	return {} if found["miss"] and not found["self"] else found


func _aim_at_self(found: Dictionary, start: Vector3, dir: Vector3) -> void:
	var body: Transform3D = space.W.affine_inverse() * player.global_transform
	for i in range(1, space.copies.size()):  # copy 0 is the player themselves
		var copy: Transform3D = space.W * space.copies[i] * body
		var near := Geometry3D.get_closest_points_between_segments(start, found["position"],
				copy * (Vector3.UP * 0.4), copy * (Vector3.DOWN * 0.4))
		var miss := near[0].distance_to(near[1])
		if miss < 0.4:
			var front := near[0] - dir * sqrt(0.16 - miss * miss)
			if (front - start).dot(dir) > 0.0:
				found["position"] = front
				found["normal"] = near[1].direction_to(front)
				found["self"] = true


## Does this point of the beam lie inside the player's body?
func _in_player(p: Vector3) -> bool:
	var body: Transform3D = (space.W.affine_inverse() * player.global_transform).affine_inverse()
	for g: Transform3D in space.copies:
		var q := body * (g * p)
		q.y = maxf(absf(q.y) - 0.4, 0.0)
		if q.length() < hurt_radius:
			return true
	return false


func _start_beam(path: PackedVector3Array) -> void:
	_path = path
	_lengths.clear()
	var total := 0.0
	for i in path.size():
		if i > 0:
			total += path[i].distance_to(path[i - 1])
		_lengths.append(total)
	_head = 0.0
	_checked = 0
	_fade = 1.0


func _advance_beam(delta: float) -> void:
	var total := _lengths[-1]
	if _head < total:
		_head = minf(_head + beam_speed * delta, total)
		while _checked < _path.size() and _lengths[_checked] <= _head:
			monsters.strike(_path[_checked])
			if _dying < 0.0 and (_at_self or _lengths[_checked] < total - safe_length and _in_player(_path[_checked])):
				_dying = death_delay
			_checked += 1
		if _head >= total:
			_kick = 1.0  # caught
	elif _dying < 0.0:
		_fade -= delta / fade_time
		if _fade <= 0.0:
			_clear_beam()
			return
	_draw_beam()


func _clear_beam() -> void:
	_path.clear()
	_beam.clear_surfaces()
	_tip_view.visible = false


## A tube along the path, rebuilt every frame so its end stays on the gun while the player moves.
func _draw_beam() -> void:
	var total := _lengths[-1]
	var muzzle: Vector3 = monsters.nearest_image(_muzzle_local(), _path[-1])
	var shift := muzzle - _path[-1]
	var points := PackedVector3Array()
	for i in _path.size():
		points.append(_path[i] + shift * smoothstep(total - follow_length, total, _lengths[i]))
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var dir := points[maxi(i - 1, 0)].direction_to(points[mini(i + 1, points.size() - 1)])
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir)
		for s in SIDES + 1:
			var a := TAU * s / SIDES
			verts.append(points[i] + (side * cos(a) + up * sin(a)) * beam_radius)
			uvs.append(Vector2(_lengths[i], float(s) / SIDES))
			if i > 0 and s > 0:
				var v := i * (SIDES + 1) + s
				var w := v - SIDES - 1
				indices.append_array([v, v - 1, w, v - 1, w - 1, w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_beam.clear_surfaces()
	_beam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_beam_mat.set_shader_parameter("head", _head)
	_beam_mat.set_shader_parameter("fade", _fade)
	# The ball leads the beam home. A big flash at the start would look like a shot landing there.
	var at := clampi(_lengths.bsearch(_head), 1, points.size() - 1)
	var along := inverse_lerp(_lengths[at - 1], _lengths[at], _head)
	var size := tip_radius * _fade * (1.0 + 0.6 * maxf(1.0 - _head / 1.5, 0.0))
	var ball := Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, 0.001)), points[at - 1].lerp(points[at], along))
	for i in _near.size():
		_tips.set_instance_transform(i, _near[i] * ball)
	_tip_view.visible = true


## Where the beam ends. Against a wall the muzzle pokes into it, so stop short on the player's side.
func _muzzle_local() -> Vector3:
	var eye: Vector3 = player._cam.global_position
	var end := eye
	for k in range(1, 11):
		var p := eye.lerp(_muzzle.global_position, k / 10.0)
		if space.in_solid(p):
			break
		end = p
	return space.to_local_room(end)


func _drop_search() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_search = null


func _update_view() -> void:
	var shown: bool = enabled and not player.in_intro()
	_model.visible = shown
	_crosshair.visible = shown
	_marker.visible = shown and not aim.is_empty() and not busy()
	if _marker.visible:
		_marker_mat.albedo_color = Color(1.0, 0.25, 0.2) if aim["self"] else Color(0.5, 1.0, 1.0)
		var n: Vector3 = aim["normal"]
		var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		_marker.global_transform = Transform3D(Basis(side, n, side.cross(n)), aim["position"] + n * 0.03)
	_model.position = Vector3(0.26, -0.22, -0.5 + 0.08 * _kick)
	_core_mat.albedo_color = Color(0.25, 0.5, 0.6).lerp(Color(0.8, 1.0, 1.0), _kick)
	# The x-ray opens a hole in the wall towards whatever the shot would land on.
	if shown and not aim.is_empty() and aim["through"]:
		space.set_lens(aim["position"], aim["wall"], space.xray_amount())
	else:
		space.set_lens(Vector3.ZERO, AABB(), 0.0)


func _build_model() -> void:
	_model = Node3D.new()
	player._cam.add_child(_model)
	var grey := _flat(Color(0.3, 0.32, 0.4))
	var dark := _flat(Color(0.16, 0.17, 0.22))
	_core_mat = _flat(Color.WHITE)
	_part(Vector3(0, -0.07, 0.12), Vector3(0.045, 0.13, 0.06), dark)    # grip
	_part(Vector3(0, 0, 0.06), Vector3(0.08, 0.09, 0.22), grey)         # body
	_part(Vector3(0, 0, -0.17), Vector3(0.025, 0.025, 0.3), _core_mat)  # glowing rail
	for s in [-1.0, 1.0]:
		_part(Vector3(0.04 * s, 0, -0.17), Vector3(0.015, 0.05, 0.3), grey)
	for k in 3:  # coils
		_part(Vector3(0, 0, -0.08 - k * 0.1), Vector3(0.11, 0.09, 0.025), dark)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0, -0.33)
	_model.add_child(_muzzle)


func _part(at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	_model.add_child(mi)


func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.disable_fog = true
	return m


func _build_marker() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.16
	ring.outer_radius = 0.22
	ring.rings = 24
	ring.ring_segments = 6
	_marker_mat = _flat(Color.WHITE)
	_marker_mat.no_depth_test = true
	_marker_mat.render_priority = 20
	_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_marker = MeshInstance3D.new()
	_marker.mesh = ring
	_marker.material_override = _marker_mat
	_marker.top_level = true
	add_child(_marker)
	_crosshair = CanvasLayer.new()
	var dot := ColorRect.new()
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -2
	dot.offset_top = -2
	dot.offset_right = 2
	dot.offset_bottom = 2
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.add_child(dot)
	add_child(_crosshair)
