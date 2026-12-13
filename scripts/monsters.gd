extends Node3D
## Monsters, from the level key "monsters": a list of floor positions (room-local), or of
## [position, speed, patrol], where patrol is an optional list of floor positions to circle through.
## A monster guards its post, chases the player when it sees them nearby, and kills on touch.
## See it from two sides at once and it turns into a harmless critter that follows you around.
##
## "Two sides at once": two room copies of the same monster are both on screen with nothing in the
## way, and the lines of sight reach the monster itself from directions at least `min_view_angle`
## apart. Works for any gluing, including mirrored and rotated ones.
##
## Positions are room-local, like crates; this node follows the space's W.
## Monsters move on the WorldClock. Being looked at works in real time, but a monster that is moving
## too fast can't be pinned down by looking: slow the world first (FTL).
## Critters love pressure plates: if the level has any, they go and sit on one.

signal caught_player

const CreatureMesh = preload("res://scripts/creature_mesh.gd")
const HUGE_AABB := AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)
const CENTRE := 0.9  ## body centre above the floor

@export var min_view_angle := 75.0  ## degrees between the two views
@export var hint_angle := 52.0      ## it starts to tremble when the two views are this far apart
@export var view_distance := 24.0   ## further copies are lost in the fog and don't count
@export var turn_time := 1.2        ## seconds both views must be held
@export var monster_speed := 5.2    ## default: just under walking speed
@export var max_look_speed := 6.0   ## looking only works on monsters slower than this
@export var patrol_notice := 3.5    ## notice_distance for monsters on patrol
@export var critter_speed := 5.0
@export var notice_distance := 6.5  ## chases a player it can see within this range...
@export var lose_distance := 9.0    ## ...until they get this far away...
@export var lose_time := 1.5        ## ...or stay out of sight this long (world seconds)
@export var detour_time := 0.8      ## stuck on a wall: walk along it this long (world seconds)
@export var catch_distance := 1.05
@export var follow_distance := 2.2  ## critters stop this close to the player
@export var turn_speed := 8.0       ## radians per second
@export var gravity := 20.0
@export var die_time := 0.45       ## seconds a monster takes to fall apart
@export var beam_reach := 0.8      ## a reverse-gun beam this close to the middle of a monster hits it

class Creature:
	var post: Vector3
	var speed: float
	var patrol: Array[Vector3] = []
	var next_stop := 0
	var pos: Vector3
	var facing := Vector3.BACK     # room-local, horizontal
	var mirrored := false          # crossed a mirror gluing an odd number of times
	var fall := 0.0
	var chasing := false
	var unseen := 0.0              # how long a chased player has been out of sight
	var stuck := 0.0
	var detour := 0.0              # time left walking along a wall...
	var detour_side := 1.0         # ...and which way
	var is_critter := false
	var seen := 0.0                # 0 to 1: how far it has turned
	var hint := 0.0                # 0 to 1: how close the player is to seeing two sides of it
	var pop := 1.0                 # 0 to 1: the critter's bounce as it appears
	var moving := false
	var dying := -1.0              # 0 to 1 once the reverse gun hits it, then it is gone
	var body: CharacterBody3D
	var mesh: MultiMesh
	var view: MultiMeshInstance3D
	var silhouette: MeshInstance3D  # x-ray view, only for the copy nearest the player
	var material: ShaderMaterial

var player  # set by main
var space   # GluedSpace, set by main
var critters_follow := true  # off in the ending
var creatures: Array[Creature] = []
var _monster_mesh: ArrayMesh = CreatureMesh.monster()
var _critter_mesh: ArrayMesh = CreatureMesh.critter()
var _time := 0.0
var _silhouette := ShaderMaterial.new()


func _ready() -> void:
	_silhouette.shader = preload("res://scripts/silhouette.gdshader")


## Call after the space has loaded a level, and again when the player respawns.
func reset(entries: Array, critters: Array = []) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	creatures.clear()
	space.critters.clear()
	for entry: Variant in entries:
		var info: Array = entry if entry is Array else [entry]
		var c := Creature.new()
		c.post = info[0] + Vector3.UP * CENTRE
		c.speed = info[1] if info.size() > 1 else monster_speed
		for stop: Vector3 in (info[2] if info.size() > 2 else []):
			c.patrol.append(stop + Vector3.UP * CENTRE)
		c.pos = c.post
		_build(c)
		creatures.append(c)
	for p: Vector3 in critters:
		var c := Creature.new()
		c.pos = p + Vector3.UP * CENTRE
		_build(c)
		creatures.append(c)
		_turn(c)
	_draw_creatures()


func _build(c: Creature) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = CENTRE * 2.0
	var collider := CollisionShape3D.new()
	collider.shape = shape
	c.body = CharacterBody3D.new()
	c.body.collision_layer = 0  # it feels walls, but never blocks or carries the player
	c.body.top_level = true
	c.body.add_child(collider)
	add_child(c.body)
	c.body.add_collision_exception_with(player)
	c.material = ShaderMaterial.new()
	c.material.shader = preload("res://scripts/creature.gdshader")
	c.material.set_shader_parameter("hide_tex", preload("res://assets/tex/concrete_wall_003.jpg"))
	c.mesh = MultiMesh.new()
	c.mesh.transform_format = MultiMesh.TRANSFORM_3D
	c.mesh.mesh = _monster_mesh
	c.mesh.use_colors = true  # without this the vertex colours come out black
	c.mesh.use_custom_data = true
	c.mesh.use_colors = true  # without it, custom data turns the creature black in the Compatibility renderer
	c.mesh.instance_count = space.copies.size()
	for k in c.mesh.instance_count:
		c.mesh.set_instance_color(k, Color.WHITE)
	c.view = MultiMeshInstance3D.new()
	c.view.multimesh = c.mesh
	c.view.material_override = c.material
	c.view.custom_aabb = HUGE_AABB
	add_child(c.view)
	c.silhouette = MeshInstance3D.new()
	c.silhouette.mesh = _monster_mesh
	c.silhouette.material_override = _silhouette
	add_child(c.silhouette)


func _physics_process(delta: float) -> void:
	if creatures.is_empty() or player.in_intro():
		return
	_time += WorldClock.scaled(delta)
	for c: Creature in creatures.duplicate():
		if c.dying >= 0.0:
			c.dying += delta / die_time
			if c.dying >= 1.0:
				_remove(c)
			continue
		var too_fast := c.speed * WorldClock.time_scale > max_look_speed
		var angle := 0.0 if c.is_critter or too_fast else _angle_between_views(c)
		var watched := angle >= min_view_angle
		# Getting warmer: shows that it is the angle that matters, not how many copies you see.
		c.hint = move_toward(c.hint, smoothstep(hint_angle, min_view_angle, angle), delta * 3.0)
		if not c.is_critter:
			c.seen = move_toward(c.seen, 1.0 if watched else 0.0, delta / turn_time)
			if c.seen >= 1.0:
				_turn(c)
		c.pop = minf(c.pop + delta / 0.5, 1.0)
		var to_player := _nearest_player(c.pos) - c.pos
		_move(c, _goal_for(c, to_player, watched, delta), delta)
		if not c.is_critter and not watched and to_player.length() < catch_distance:
			caught_player.emit()  # this resets every creature
			return
	space.critters.clear()
	for c in creatures:
		if c.is_critter:
			space.critters.append(c.pos)


## A reverse-gun beam passes through this room-local point. Critters are safe.
func strike(p: Vector3) -> void:
	for c in creatures:
		if c.is_critter or c.dying >= 0.0:
			continue
		var gap := nearest_image(c.pos, p) - p
		if Vector2(gap.x, gap.z).length() < beam_reach and absf(gap.y) < CENTRE + 0.3:
			c.dying = 0.0


func _remove(c: Creature) -> void:
	c.body.queue_free()
	c.view.queue_free()
	c.silhouette.queue_free()
	creatures.erase(c)


func _process(_delta: float) -> void:
	_silhouette.set_shader_parameter("amount", space.xray_amount())
	_draw_creatures()


## Where the creature wants to go, relative to itself. Zero to stand still.
func _goal_for(c: Creature, to_player: Vector3, watched: bool, delta: float) -> Vector3:
	var distance := to_player.length()
	if c.is_critter:
		var plate: Vector3 = space.nearest_plate(c.pos)
		if plate.is_finite():
			var to_plate := nearest_image(plate, c.pos) - c.pos
			return to_plate if Vector2(to_plate.x, to_plate.z).length() > 0.3 else Vector3.ZERO
		return to_player if distance > follow_distance else Vector3.ZERO
	if watched:
		return Vector3.ZERO  # pinned
	if distance < lose_distance:
		var sees: bool = space.can_see(_frame(c) * c.pos, player.global_position, player)
		c.unseen = 0.0 if sees else c.unseen + WorldClock.scaled(delta)
		if c.chasing:
			c.chasing = c.unseen < lose_time
		else:
			c.chasing = sees and distance < (notice_distance if c.patrol.is_empty() else patrol_notice)
	else:
		c.chasing = false
	if c.chasing:
		return to_player
	if not c.patrol.is_empty():
		var leg := nearest_image(c.patrol[c.next_stop], c.pos) - c.pos
		if Vector2(leg.x, leg.z).length() < 0.4:
			c.next_stop = (c.next_stop + 1) % c.patrol.size()
			leg = nearest_image(c.patrol[c.next_stop], c.pos) - c.pos
		return leg
	var home := nearest_image(c.post, c.pos) - c.pos
	return home if Vector2(home.x, home.z).length() > 0.3 else Vector3.ZERO


## Room copy nearest the player, mapped to the scene: where the room has collision.
func _frame(c: Creature) -> Transform3D:
	return space.W * space.copies[space._nearest_copy(c.pos)]


func _move(c: Creature, goal: Vector3, delta: float) -> void:
	goal.y = 0.0
	if c.detour > 0.0:
		c.detour -= WorldClock.scaled(delta)
		goal = goal.rotated(Vector3.UP, c.detour_side * PI / 2.0)
	c.moving = goal.length() > 0.01
	var speed := 0.0
	if c.moving:
		var want := goal.normalized()
		var angle := c.facing.signed_angle_to(want, Vector3.UP)
		var step := turn_speed * WorldClock.scaled(delta)
		c.facing = c.facing.rotated(Vector3.UP, clampf(angle, -step, step)).normalized()
		speed = (critter_speed if critters_follow else 0.0) if c.is_critter else c.speed
	c.fall = 0.0 if c.body.is_on_floor() else maxf(c.fall - gravity * WorldClock.scaled(delta), -30.0)
	# Move in the copy nearest the player, then bring the position home.
	var frame := _frame(c)
	var before := c.pos
	c.body.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, frame.basis.y.normalized())), frame * c.pos)
	c.body.up_direction = frame.basis.y.normalized()
	var velocity := goal.normalized() * speed + Vector3.UP * minf(c.fall, -0.5)
	c.body.velocity = frame.basis * velocity * WorldClock.time_scale
	c.body.move_and_slide()
	c.pos = frame.affine_inverse() * c.body.global_position
	var wanted := speed * WorldClock.scaled(delta)
	c.stuck = c.stuck + WorldClock.scaled(delta) if c.moving and c.pos.distance_to(before) < wanted * 0.3 else 0.0
	if c.stuck > 0.25:  # try one way along the wall, next time the other
		c.stuck = 0.0
		c.detour = detour_time
		c.detour_side = -c.detour_side
	var g: Transform3D = space.wrap_local(c.pos)
	c.pos = g * c.pos
	c.facing = g.basis * c.facing
	c.mirrored = c.mirrored != (g.basis.determinant() < 0.0)


func _turn(c: Creature) -> void:
	c.is_critter = true
	c.seen = 0.0
	c.pop = 0.0
	c.mesh.mesh = _critter_mesh
	c.silhouette.mesh = _critter_mesh


## Degrees between the two most different sides of the creature on screen; 0 with fewer than two copies.
func _angle_between_views(c: Creature) -> float:
	var camera: Camera3D = player.get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var widest := 0.0
	var eye := camera.global_position
	var views: Array[Vector3] = []  # direction to the eye, in the creature's own room frame
	for g: Transform3D in space.copies:
		var frame: Transform3D = space.W * g
		var at := frame * (c.pos + Vector3.UP * 0.4)
		if at.distance_to(eye) > view_distance or not camera.is_position_in_frustum(at):
			continue
		if not space.can_see(eye, at, player):
			continue
		var view := (frame.basis.inverse() * (eye - at)).normalized()
		for other in views:
			widest = maxf(widest, rad_to_deg(view.angle_to(other)))
		views.append(view)
	return widest


func _nearest_player(from: Vector3) -> Vector3:
	return nearest_image(space.to_local_room(player.global_position), from)


## The copy of room-local point p that is closest to `from`.
func nearest_image(p: Vector3, from: Vector3) -> Vector3:
	var best := p
	for g: Transform3D in space.copies:
		var q := g * p
		if q.distance_squared_to(from) < best.distance_squared_to(from):
			best = q
	return best


func _draw_creatures() -> void:
	transform = space.W
	for c in creatures:
		var basis_local := Basis.looking_at(c.facing, Vector3.UP)
		if c.mirrored:
			basis_local = basis_local * Basis.from_scale(Vector3(-1, 1, 1))
		var lift := 0.0
		var size := Vector3.ONE
		if c.is_critter:
			lift = absf(sin(_time * 9.0)) * 0.25 if c.moving else 0.0
			var bounce := 1.0 + 0.5 * sin(c.pop * PI * 3.0) * (1.0 - c.pop)
			size = Vector3(2.0 - bounce, bounce, 2.0 - bounce) * minf(c.pop * 3.0 + 0.2, 1.0)
		elif c.moving:
			basis_local = basis_local * Basis(Vector3.BACK, sin(_time * 9.0) * 0.09)
		if c.dying >= 0.0:  # stretched thin, then gone
			size = Vector3(1.0 - c.dying, 1.0 + c.dying * 1.5, 1.0 - c.dying).max(Vector3.ONE * 0.01)
		var local := Transform3D(basis_local * Basis.from_scale(size), c.pos + Vector3.UP * (lift - CENTRE))
		var near: int = space._nearest_copy(c.pos)
		if player.in_intro():  # zoom-out shows the home room only
			c.mesh.visible_instance_count = 1
			c.mesh.set_instance_transform(0, space.copies[near] * local)
			c.mesh.set_instance_custom_data(0, Color(1, 0, 0, 0))
			c.mesh.set_instance_color(0, Color.WHITE)
		else:
			c.mesh.visible_instance_count = -1
			for k in space.copies.size():
				c.mesh.set_instance_transform(k, space.copies[k] * local)
				c.mesh.set_instance_custom_data(k, Color(1.0 if k == near else 0.0, 0, 0, 0))
				c.mesh.set_instance_color(k, Color.WHITE)
		c.material.set_shader_parameter("xray", space.xray_amount())
		c.material.set_shader_parameter("tex_amount", 0.0 if c.is_critter else 1.0)
		c.silhouette.visible = space.xray_amount() > 0.0
		c.silhouette.transform = space.copies[space._nearest_copy(c.pos)] * local
		c.material.set_shader_parameter("turning",
				1.0 if c.dying >= 0.0 else 0.0 if c.is_critter else 0.6 * c.hint + 0.4 * c.seen)
