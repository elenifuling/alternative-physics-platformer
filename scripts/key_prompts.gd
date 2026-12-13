extends CanvasLayer
## Shows which key to press the first time it is useful, and nothing about what it does: the levels
## are built so that finding out is the fun part. Level key "keys": a list of names from KEYS.
## A prompt goes away for good once the player has done it.

const FtlDrive = preload("res://scripts/ftl_drive.gd")
const KEYS := {  # name -> keycaps, and what is written in front of them
	"move": ["", ["W", "A", "S", "D"]],
	"look": ["", ["Mouse"]],
	"jump": ["", ["Space"]],
	"xray": ["hold", ["X"]],
	"run": ["hold", ["Shift"]],
	"aim_xray": ["hold", ["X"]],  # again when it gets a second use: aiming the gun through a wall
	"fire": ["", ["Left click"]],
}

@export var hold_time := 0.4  ## seconds of doing it before the prompt goes away

var player  # set by main
var gun     # set by main
var _row := HBoxContainer.new()
var _start := _keycap("Click")
var _shown := {}  # name -> its Control
var _done := {}   # name -> seconds done so far
var _yaw := 0.0


func _ready() -> void:
	_row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_row.offset_top = -190.0
	_row.offset_bottom = -140.0
	_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 36)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_start)
	add_child(centre)


func reset(names: Array) -> void:
	for c in _row.get_children():
		c.queue_free()
	_shown.clear()
	for key: String in names:
		if _done.get(key, 0.0) >= hold_time:
			continue
		var group := HBoxContainer.new()
		group.add_theme_constant_override("separation", 6)
		if KEYS[key][0] != "":
			var word := Label.new()
			word.text = KEYS[key][0]
			group.add_child(word)
		for cap: String in KEYS[key][1]:
			group.add_child(_keycap(cap))
		group.modulate.a = 0.0
		_row.add_child(group)
		_shown[key] = group


func _process(delta: float) -> void:
	_start.visible = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	_row.visible = not _start.visible
	if _start.visible or player.in_intro():
		return
	for key: String in _shown:
		if _is_doing(key):
			_done[key] = _done.get(key, 0.0) + delta
		var done: bool = _done.get(key, 0.0) >= hold_time
		var group: Control = _shown[key]
		group.modulate.a = move_toward(group.modulate.a, 0.0 if done else 1.0, delta * 2.0)
	_yaw = player.rotation.y


func _is_doing(key: String) -> bool:
	match key:
		"move":
			return not Input.get_vector("left", "right", "forward", "back").is_zero_approx()
		"look":
			return absf(player.rotation.y - _yaw) > 0.001
		"jump":
			return not player.is_on_floor()
		"run":
			return player.drive.state == FtlDrive.State.ACTIVE  # running for a moment is not enough
		"fire":
			return gun.busy()
		"aim_xray":
			return gun.busy() and Input.is_action_pressed("xray")
	return Input.is_action_pressed(key)


func _keycap(text: String) -> Control:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.14, 0.75)
	style.border_color = Color(0.85, 0.9, 1.0, 0.9)
	style.set_border_width_all(2)
	style.border_width_bottom = 5
	style.set_corner_radius_all(7)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	var cap := Label.new()
	cap.text = text
	cap.add_theme_font_size_override("font_size", 22)
	cap.add_theme_stylebox_override("normal", style)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return cap
