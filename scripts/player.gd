extends CharacterBody3D
## First-person player. Gravity comes from the glued space, so it can change direction at a wall;
## the body then rolls to stand up in the new gravity.

@export var move_speed := 6.0
@export var jump_velocity := 7.0
@export var gravity_strength := 20.0
@export var max_fall_speed := 30.0
@export var mouse_sensitivity := 0.0025
@export var up_align_speed := 5.0   ## radians/sec the body turns to match a new gravity
@export var eye_height := 0.6       ## camera height above body centre
@export var intro_pull_back := 2.5  ## level-start zoom out: camera moves this far behind you...
@export var intro_rise := 1.2       ## ...and this far up
@export var intro_fov := 88.0       ## ...and widens to this (normal 75)
@export var intro_ease_time := 0.7  ## seconds to zoom out, and again to zoom back
@export var intro_wall_gap := 0.4   ## pull-back stops this far short of a wall behind you

@export_group("FTL")
@export var run_speed := 8.0         ## running speed when a charge starts...
@export var max_run_speed := 30.0    ## ...and just before FTL
@export var ftl_run_speed := 12.0    ## running speed during FTL: lower, so landings are easier
@export var run_acceleration := 45.0 ## how fast the speed eases towards those
@export var min_charge_speed := 5.0  ## slower than this (e.g. into a wall) breaks the charge
@export var ftl_fov := 100.0

const FtlDrive = preload("res://scripts/ftl_drive.gd")

var ftl_enabled := false  # level key "ftl": running (Shift) only works on those levels
var drive := FtlDrive.new()
var _speed := 0.0
var space  # GluedSpace, set by main
var _head: Node3D
var _pitch := 0.0
var _cam: Camera3D
var _intro: Tween


func _ready() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.6
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)
	_head = Node3D.new()
	_head.position = Vector3(0, eye_height, 0)
	add_child(_head)
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 200.0
	cam.current = true
	_head.add_child(cam)
	_cam = cam
	add_child(drive)


func reset(pos: Vector3) -> void:
	global_transform = Transform3D(Basis.IDENTITY, pos)
	velocity = Vector3.ZERO
	_speed = move_speed
	drive.reset()
	_pitch = 0.0
	_head.rotation = Vector3.ZERO
	if _intro:
		_intro.kill()
	_set_intro(0.0)
	if space:
		space.set_home_only(false)


## Level start: wait `delay` in the normal view, zoom out while the goal x-ray shows, zoom back.
func play_intro(delay: float, hold: float) -> void:
	_intro = create_tween()
	_intro.tween_interval(delay)
	_intro.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_intro.tween_callback(space.set_home_only.bind(true))
	_intro.tween_method(_set_intro, 0.0, 1.0, intro_ease_time)
	_intro.tween_interval(maxf(hold - 2.0 * intro_ease_time, 0.0))
	_intro.tween_method(_set_intro, 1.0, 0.0, intro_ease_time)
	_intro.tween_callback(space.set_home_only.bind(false))


func in_intro() -> bool:
	return _intro != null and _intro.is_running()


## 0 = normal first-person view, 1 = fully zoomed out.
func _set_intro(t: float) -> void:
	var off := Vector3(0, intro_rise, intro_pull_back) * t
	_cam.fov = lerpf(75.0, intro_fov, t)
	if off.length() > 0.01:  # like a spring arm: never put the camera inside or behind a wall
		var from := _head.global_position
		var to := _head.global_transform * off
		var q := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			var d := maxf(from.distance_to(hit["position"]) - intro_wall_gap, 0.0)
			off = off.normalized() * minf(d, off.length())
	_cam.position = off


func look(yaw: float, pitch: float) -> void:
	rotate_object_local(Vector3.UP, yaw)
	_pitch = clampf(_pitch + pitch, -1.5, 1.5)
	_head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel") and in_intro():
		_intro.kill()  # Esc during the zoom-out skips it and the x-ray (mouse stays captured)
		_set_intro(0.0)
		space.set_home_only(false)
		space.xray(0.0, 0.0)  # ...and ends the start-of-level x-ray too
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not in_intro():
		var mm := event as InputEventMouseMotion
		look(-mm.relative.x * mouse_sensitivity, -mm.relative.y * mouse_sensitivity)


func _physics_process(delta: float) -> void:
	if space == null:
		return
	var up: Vector3 = -space.down()
	up_direction = up
	_align_to(up, delta)

	var v_up := velocity.dot(up)
	if is_on_floor() and v_up < 0.0:
		v_up = 0.0
	v_up = maxf(v_up - gravity_strength * delta, -max_fall_speed)
	if is_on_floor() and Input.is_action_just_pressed("jump") and not in_intro():
		v_up = jump_velocity

	var input := Vector2.ZERO if in_intro() else Input.get_vector("left", "right", "forward", "back")  # no flying during the zoom-out
	var dir := global_basis.x * input.x + global_basis.z * input.y
	dir -= up * dir.dot(up)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var running := ftl_enabled and Input.is_action_pressed("run") and not input.is_zero_approx()
	_speed = move_toward(_speed, _target_speed(running), run_acceleration * delta) if ftl_enabled else move_speed
	velocity = dir * _speed + up * v_up
	move_and_slide()
	if ftl_enabled:
		var planar := velocity - up * velocity.dot(up)
		drive.tick(delta, running and planar.length() >= min_charge_speed)
		_update_fov(delta)
	for c in get_slide_collision_count():
		var col := get_slide_collision(c)
		space.push_crate(col.get_collider(), -col.get_normal())
	space.check_wrap(self)


func _target_speed(running: bool) -> float:
	if not running:
		return move_speed
	if drive.state == FtlDrive.State.ACTIVE:
		return ftl_run_speed
	return lerpf(run_speed, max_run_speed, drive.charge)


func _update_fov(delta: float) -> void:
	if in_intro():
		return  # the intro drives the camera
	var amount := 1.0 if drive.state == FtlDrive.State.ACTIVE else drive.charge
	_cam.fov = lerpf(_cam.fov, lerpf(75.0, ftl_fov, amount), 1.0 - exp(-8.0 * delta))


func _align_to(up: Vector3, delta: float) -> void:
	var cur := global_basis.y
	var angle := cur.angle_to(up)
	if angle < 0.001:
		return
	var axis := cur.cross(up)
	if axis.length() < 0.001:
		axis = global_basis.z  # 180° flip: roll, so you keep facing the same way
	var step := minf(angle, up_align_speed * delta)
	global_basis = (Basis(axis.normalized(), step) * global_basis).orthonormalized()
