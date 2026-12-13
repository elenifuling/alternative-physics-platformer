extends Node3D
## 3D lettering and jump-on buttons, for the title screen (and any other menu that is a level).
## Level key "signs": [text, centre, letter height, colour].
## Level key "buttons": [text, centre of the block's top, action, colour]. The block itself is a normal
## level box, BUTTON_SIZE wide. Landing on it presses it, and `pressed` is emitted a moment later.
## Everything is room-local and drawn in every copy; this node follows the space's W.

signal pressed(action: String)

const HUGE_AABB := AABB(Vector3.ONE * -300.0, Vector3.ONE * 600.0)
const BUTTON_SIZE := 3.0
const CAP_HEIGHT := 0.22

@export var press_time := 0.15  ## seconds for the cap to go down
@export var act_delay := 0.55   ## seconds from landing on a button until it acts

var player  # set by main
var space   # GluedSpace, set by main
var _buttons: Array[Dictionary] = []
var _active := -1
var _since := 0.0


## Call after the space has loaded a level.
func reset(signs: Array, buttons: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_buttons.clear()
	_active = -1
	for s: Array in signs:
		_place(_add(_letters(s[0], s[2]), s[3]), Transform3D(Basis.IDENTITY, s[1]))
	for b: Array in buttons:
		var top: Vector3 = b[1]
		var cap := BoxMesh.new()
		cap.size = Vector3(BUTTON_SIZE - 0.3, CAP_HEIGHT, BUTTON_SIZE - 0.3)
		var edge := BUTTON_SIZE / 2.0
		# The word is on the front of the block, and on the cap for when you are above it.
		_place(_add(_letters(b[0], 0.62), b[3]), Transform3D(Basis.IDENTITY, top + Vector3(0, -0.46, edge + 0.06)))
		var flat := Basis(Vector3.RIGHT, -PI / 2.0)
		_buttons.append({"top": top, "action": b[2], "down": 0.0, "flat": flat,
			"cap": _add(cap, b[3]), "word": _add(_letters(b[0], 0.7), Color(0.07, 0.08, 0.13))})
	_draw_buttons()


func _physics_process(delta: float) -> void:
	if _buttons.is_empty():
		return
	if _active < 0:
		if not player.is_on_floor():
			return
		var p: Vector3 = space.to_local_room(player.global_position)
		for i in _buttons.size():
			var top: Vector3 = _buttons[i]["top"]
			for g: Transform3D in space.copies:
				var d := g * p - top
				if maxf(absf(d.x), absf(d.z)) < BUTTON_SIZE / 2.0 + 0.2 and d.y > 0.5 and d.y < 1.2:
					_active = i
					_since = 0.0
		return
	var before := _since
	_since += delta
	_buttons[_active]["down"] = minf(_since / press_time, 1.0)
	_draw_buttons()
	if before < act_delay and _since >= act_delay:
		pressed.emit(_buttons[_active]["action"])


func _process(_delta: float) -> void:
	transform = space.W


func _draw_buttons() -> void:
	for b in _buttons:
		var lift := lerpf(CAP_HEIGHT * 0.5, -CAP_HEIGHT * 0.4, b["down"])
		_place(b["cap"], Transform3D(Basis.IDENTITY, b["top"] + Vector3.UP * lift))
		_place(b["word"], Transform3D(b["flat"], b["top"] + Vector3.UP * (lift + CAP_HEIGHT * 0.5)))


func _letters(text: String, height: float) -> TextMesh:
	var mesh := TextMesh.new()
	mesh.text = text
	mesh.font = ThemeDB.fallback_font
	mesh.font_size = 64
	mesh.pixel_size = height / 46.0  # capitals are about 46 px tall at this size
	mesh.depth = height * 0.2
	mesh.curve_step = 1.0
	return mesh


func _add(mesh: Mesh, color: Color) -> MultiMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/signs.gdshader")
	material.set_shader_parameter("color", color)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = space.copies.size()
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.custom_aabb = HUGE_AABB
	add_child(mmi)
	return mm


func _place(mm: MultiMesh, at: Transform3D) -> void:
	for k in space.copies.size():
		mm.set_instance_transform(k, space.copies[k] * at)
