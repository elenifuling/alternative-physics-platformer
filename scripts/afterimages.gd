extends Node3D
## Draws the player in the neighbouring room copies, and leaves frozen afterimages of them behind during
## FTL. On levels without FTL, monsters or the gun, the copies only show up in the x-ray.
## Afterimages age on the WorldClock, so they hang almost still during FTL and dissolve when normal
## time comes back. Everything here is in room-local coords; this node just follows the space's W.

const FtlDrive = preload("res://scripts/ftl_drive.gd")
const CharacterMesh = preload("res://scripts/character_mesh.gd")
const HUGE_AABB := AABB(Vector3.ONE * -200.0, Vector3.ONE * 400.0)

@export var spacing := 1.6         ## metres travelled between afterimages
@export var lifetime := 0.5        ## world seconds: 10 real seconds at 5% world speed
@export var max_images := 48
@export var draw_distance := 33.0  ## only leave afterimages in copies whose centre is this close

var tumble := Basis.IDENTITY  ## ending: turns the copies as they fall
var player  # set by main
var space   # GluedSpace, set by main
var _copies: Array[Transform3D] = []  # home first
var _images: MultiMesh
var _echoes: MultiMesh
var _always := false
var _material := ShaderMaterial.new()
var _next := 0
var _travelled := 0.0
var _flip := false
# The character mesh stands 1.8 m with its origin at the feet; the player is 1.6 m, origin centred.
var _mesh_offset := Transform3D(Basis.from_scale(Vector3.ONE * 0.9), Vector3(0, -0.8, 0))


func _ready() -> void:
	var mesh := CharacterMesh.build()
	_material.shader = preload("res://scripts/afterimage.gdshader")
	_material.set_shader_parameter("lifetime", lifetime)
	_images = _add_multimesh(mesh, _material, true)
	var runner := ShaderMaterial.new()
	runner.shader = preload("res://scripts/runner.gdshader")
	_echoes = _add_multimesh(mesh, runner, false)


## Call after the space has loaded a level.
func reset(always: bool) -> void:
	_always = always
	_next = 0
	_travelled = spacing
	_copies.clear()
	for g: Transform3D in space.copies:
		if g.origin.length() <= draw_distance:
			_copies.append(g)
	_images.instance_count = 0
	_images.instance_count = max_images * _copies.size()
	_images.visible_instance_count = 0
	_echoes.instance_count = space.copies.size() - 1  # every copy but home


func _process(_delta: float) -> void:
	visible = _always or (space.xray_amount() > 0.3 and not player.in_intro())
	transform = space.W
	_material.set_shader_parameter("now", WorldClock.now)
	_echoes.visible_instance_count = 0 if player.in_intro() else -1  # intro shows the home room only
	var local := _player_local()
	if tumble != Basis.IDENTITY:
		local = Transform3D(tumble, space.W.affine_inverse() * player.global_position) * _mesh_offset
	for k in _echoes.instance_count:
		_echoes.set_instance_transform(k, space.copies[k + 1] * local)


func _physics_process(delta: float) -> void:
	if player.drive.state != FtlDrive.State.ACTIVE:
		_travelled = spacing  # so FTL starts with an image
		return
	_travelled += player.get_real_velocity().length() * delta
	if _travelled >= spacing:
		_travelled = 0.0
		_leave_image()


func _leave_image() -> void:
	var local := _player_local()
	if _flip:  # mirror every other image so the legs alternate
		local.basis = local.basis * Basis.from_scale(Vector3(-1, 1, 1))
	_flip = not _flip
	var slot := _next % max_images
	_next += 1
	for k in _copies.size():
		var i := slot * _copies.size() + k
		_images.set_instance_transform(i, _copies[k] * local)
		_images.set_instance_custom_data(i, Color(WorldClock.now, 0, 0))
	_images.visible_instance_count = mini(_next, max_images) * _copies.size()


func _player_local() -> Transform3D:
	return space.W.affine_inverse() * player.global_transform * _mesh_offset


func _add_multimesh(mesh: Mesh, material: Material, custom_data: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom_data
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.custom_aabb = HUGE_AABB
	add_child(mmi)
	return mm
