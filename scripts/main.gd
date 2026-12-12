extends Node3D
## Boots the game: input map, environment, HUD, level switching.
## Debug: run with `-- --level=N --shot=/abs/path.png` to save a screenshot and quit.

const Levels = preload("res://scripts/levels.gd")

@export var start_level := 0
@export var background := Color(0.06, 0.07, 0.11)
@export var fog_density := 0.045

@onready var space = $GluedSpace
@onready var player = $Player

var level_index := 0
var _levels: Array[Dictionary]
var _hud: Label


func _ready() -> void:
	_setup_input()
	_setup_environment()
	var layer := CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(12, 12)
	layer.add_child(_hud)
	add_child(layer)
	player.space = space
	space.focus = player
	_levels = Levels.all()
	var args := _user_args()
	load_level(int(args.get("level", start_level)))
	if args.has("haze"):
		space.set_haze(int(args["haze"]))
	if args.has("shot"):
		_screenshot(args)


func load_level(i: int) -> void:
	level_index = posmod(i, _levels.size())
	var lv := _levels[level_index]
	space.load_level(lv)
	player.reset(lv["spawn"])
	player.look(deg_to_rad(lv.get("spawn_yaw", 0.0)), 0.0)


func _process(_delta: float) -> void:
	if space.at_goal(player.global_position):
		load_level(level_index + 1)
	_hud.text = "%d/%d  %s%s\nWASD move · Space jump · X (hold) x-ray · R restart · N next · H haze (%s) · click: capture mouse · Esc: release" % [
		level_index + 1, _levels.size(), _levels[level_index]["name"],
		"   [world mirrored]" if space.is_mirrored() else "", space.haze_name()]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		load_level(level_index)
	elif event.is_action_pressed("xray"):
		space.xray()
	elif event.is_action_pressed("haze"):
		space.set_haze(space.haze_style + 1)
	elif event.is_action_pressed("next_level"):
		load_level(level_index + 1)


func _setup_input() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN],
		"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "restart": [KEY_R], "next_level": [KEY_N], "haze": [KEY_H], "xray": [KEY_X],
	}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k: Key in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = background
	env.fog_enabled = true
	env.fog_light_color = background
	env.fog_density = fog_density
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _user_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var parts := a.trim_prefix("--").split("=", true, 1)
		out[parts[0]] = parts[1] if parts.size() > 1 else ""
	return out


## Debug screenshot: --shot=path, optional --yaw=deg --pitch=deg --walk=seconds (walks forward first).
func _screenshot(args: Dictionary) -> void:
	player.look(deg_to_rad(float(args.get("yaw", "0"))), deg_to_rad(float(args.get("pitch", "0"))))
	var walk := float(args.get("walk", "0"))
	if walk > 0.0:
		Input.action_press("forward")
		await get_tree().create_timer(walk).timeout
		Input.action_release("forward")
	for i in 20:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(args["shot"])
	get_tree().quit()
