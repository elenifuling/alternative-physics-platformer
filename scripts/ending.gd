extends Node3D
## The ending: you fall into a black hole, along with every copy of you, until the universe is a
## point of light overhead. Level key "ending": true. The level itself is Levels.ending().

signal finished  # the player is done looking at "The end"

@export var fall_time := 17.0      ## seconds from the start to the horizon
@export var start_distance := 34.0 ## in hole radii
@export var max_stretch := 7.0     ## how many times longer everything gets along the fall...
@export var stretch_from := 4.0    ## ...starting this many seconds in
@export var squeeze := 0.3         ## ...and narrower: 0 = not at all, 0.5 = keeps its volume
@export var start_pitch := -1.05   ## looking down at it, but still seeing who falls with you
@export var look_up_from := 10.0   ## between these seconds the view rolls up to the closing sky...
@export var look_up_to := 14.5
@export var look_up_angle := 2.45  ## ...by this much; the mouse still works

var player      # set by main
var afterimages # set by main
var monsters    # set by main
var space       # GluedSpace, set by main
var environment: Environment  # set by main
var keycap: Control           # set by main: what to press at the end
var playing := false
var _time := 0.0
var _sky := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _text := VBoxContainer.new()
var _black := ColorRect.new()


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 150.0
	sphere.height = 300.0
	_material.shader = preload("res://scripts/black_hole_sky.gdshader")
	_sky.mesh = sphere
	_sky.material_override = _material
	_sky.visible = false
	add_child(_sky)
	var layer := CanvasLayer.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.alignment = BoxContainer.ALIGNMENT_CENTER
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_constant_override("separation", 18)
	_text.add_child(_line("THE END", 84, Color(1.0, 0.8, 0.35)))
	_text.add_child(_line("Thanks for playing", 30, Color(0.95, 0.6, 0.8)))
	var gap := Control.new()
	gap.custom_minimum_size.y = 40.0
	_text.add_child(gap)
	keycap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_text.add_child(keycap)
	layer.add_child(_text)
	add_child(layer)
	reset(false)


## Call for every level; `on` starts the fall.
func reset(on: bool) -> void:
	playing = on
	_time = 0.0
	_sky.visible = on
	_black.color.a = 0.0
	_text.modulate.a = 0.0
	_text.visible = on
	monsters.critters_follow = not on
	afterimages.tumble = Basis.IDENTITY
	if on:
		player.look(0.0, start_pitch)


func _process(delta: float) -> void:
	if not playing:
		return
	var turned := smoothstep(look_up_from, look_up_to, _time)
	_time += delta
	player.look(0.0, (smoothstep(look_up_from, look_up_to, _time) - turned) * look_up_angle)
	var t := clampf(_time / fall_time, 0.0, 1.0)
	_sky.global_position = player._cam.global_position
	_material.set_shader_parameter("distance_to_hole", 1.0005 + start_distance * pow(1.0 - t, 2.3))
	var near := smoothstep(0.45, 1.0, t)
	_stretch_world(pow(max_stretch, smoothstep(stretch_from, fall_time - 2.0, _time)))
	afterimages.tumble = Basis(Vector3(1.0, 0.3, 0.2).normalized(), _time * 0.7)
	player._cam.fov = lerpf(75.0, 105.0, near)
	environment.fog_density = lerpf(0.03, 0.12, smoothstep(0.75, 1.0, t))  # the others fade out with the light
	_black.color.a = smoothstep(fall_time - 0.5, fall_time + 1.0, _time)
	_text.modulate.a = smoothstep(fall_time + 1.5, fall_time + 3.0, _time)


## Tides: the hole pulls harder on what is closer to it, so everything is drawn out along the fall and
## squeezed sideways, gaps included. Only the drawing changes. These nodes set their transform to the
## space's W every frame; this node comes after them in the tree, so it has the last word.
func _stretch_world(long: float) -> void:
	var me: Vector3 = player.global_position
	var thin := pow(long, -squeeze)
	var tide := Transform3D(Basis.from_scale(Vector3(thin, long, thin)), Vector3.ZERO)
	var pulled: Transform3D = Transform3D(Basis.IDENTITY, me) * tide * Transform3D(Basis.IDENTITY, -me) * space.W
	for node: Node3D in [space._visual_root, afterimages, monsters]:
		node.transform = pulled


func _unhandled_input(event: InputEvent) -> void:
	if playing and _time > fall_time + 2.0 and event.is_action_pressed("jump"):
		playing = false
		finished.emit()


func _line(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
