extends Node3D
## Boots the game: input map, environment, HUD, level switching.
## Debug: run with `-- --level=N --shot=/abs/path.png` to save a screenshot and quit.

const Levels = preload("res://scripts/levels.gd")
const Afterimages = preload("res://scripts/afterimages.gd")
const Monsters = preload("res://scripts/monsters.gd")
const ReverseGun = preload("res://scripts/reverse_gun.gd")
const KeyPrompts = preload("res://scripts/key_prompts.gd")
const Signs = preload("res://scripts/signs.gd")
const Ending = preload("res://scripts/ending.gd")
const FtlHud = preload("res://scenes/ftl_hud.tscn")

@export var start_level := -1  ## -1 is the title screen
@export var background := Color(0.06, 0.07, 0.11)
@export var fog_density := 0.045
@export var death_fade_time := 0.6  ## seconds to fade back in from black after dying

@onready var space = $GluedSpace
@onready var player = $Player

const TITLE := -1
const ENDING := -2
var level_index := 0  # or TITLE or ENDING
var _level: Dictionary  # the one being played
var _environment: Environment
var _signs: Node3D
var _ending: Node3D
var _levels: Array[Dictionary]
var _hud: Label
var _ftl_hud: CanvasLayer
var _afterimages: Node3D
var _death_fade: ColorRect
var _monsters: Node3D
var _gun: Node3D
var _prompts: CanvasLayer


func _ready() -> void:
	_setup_input()
	_setup_environment()
	var layer := CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(12, 12)
	_hud.modulate.a = 0.6
	layer.add_child(_hud)
	add_child(layer)
	_death_fade = ColorRect.new()
	_death_fade.color = Color(0, 0, 0, 0)
	_death_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_death_fade)
	player.space = space
	space.focus = player
	_afterimages = Afterimages.new()
	_afterimages.player = player
	_afterimages.space = space
	add_child(_afterimages)
	_monsters = Monsters.new()
	_monsters.player = player
	_monsters.space = space
	_monsters.caught_player.connect(_die)
	add_child(_monsters)
	_gun = ReverseGun.new()
	_gun.player = player
	_gun.space = space
	_gun.monsters = _monsters
	_gun.hit_player.connect(_die)
	add_child(_gun)
	_signs = Signs.new()
	_signs.player = player
	_signs.space = space
	_signs.pressed.connect(_on_button)
	add_child(_signs)
	_prompts = KeyPrompts.new()
	_prompts.player = player
	_prompts.gun = _gun
	add_child(_prompts)
	_ending = Ending.new()
	_ending.player = player
	_ending.space = space
	_ending.afterimages = _afterimages
	_ending.monsters = _monsters
	_ending.environment = _environment
	_ending.keycap = _prompts._keycap("Space")
	_ending.finished.connect(load_title)
	add_child(_ending)
	_ftl_hud = FtlHud.instantiate()
	_ftl_hud.drive = player.drive
	add_child(_ftl_hud)
	_levels = Levels.all()
	var args := _user_args()
	var first := int(args.get("level", start_level))
	if first == ENDING:
		load_ending()
	elif first < 0:
		load_title()
	else:
		load_level(first)
	if args.has("shot"):
		_screenshot(args)


func load_level(i: int) -> void:
	level_index = posmod(i, _levels.size())
	_start(_levels[level_index])
	player.play_intro(space.xray_start_delay, space.xray_time)


func load_title() -> void:
	level_index = TITLE
	_start(Levels.title())


func load_ending() -> void:
	level_index = ENDING
	_start(Levels.ending())
	_death_fade.color.a = 1.0
	create_tween().tween_property(_death_fade, "color:a", 0.0, 1.5)


func _start(lv: Dictionary) -> void:
	_level = lv
	_environment.fog_density = lv.get("fog", fog_density)
	space.load_level(lv)
	_signs.reset(lv.get("signs", []), lv.get("buttons", []))
	player.ftl_enabled = lv.get("ftl", false)
	_spawn_player()
	_ftl_hud.visible = player.ftl_enabled
	player.collision_mask = 0 if lv.has("ending") else 1  # nothing stops this fall
	_prompts.reset(lv.get("keys", []))
	_ending.reset(lv.has("ending"))


## The last level leads to the ending, and that back to the title.
func _next_level() -> void:
	if level_index == ENDING:
		load_title()
	elif level_index + 1 < _levels.size():
		load_level(level_index + 1)
	else:
		load_ending()


func _on_button(action: String) -> void:
	var fade := create_tween()
	fade.tween_property(_death_fade, "color:a", 1.0, 0.35)
	await fade.finished
	if action == "exit" and not OS.has_feature("web"):
		get_tree().quit()
		return
	if action == "exit":  # a web page can't be closed from here: hand back the mouse
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		load_title()
	else:
		load_level(0)
	create_tween().tween_property(_death_fade, "color:a", 0.0, death_fade_time)


func _spawn_player() -> void:
	var lv := _level
	player.reset(lv["spawn"])
	# Seeing yourself from behind is the hint for how to deal with monsters, so it is on in every level
	# (it used to be only FTL / monsters / gun levels). With the gun, those copies are something you can shoot.
	_afterimages.reset(true)
	_monsters.reset(lv.get("monsters", []), lv.get("critters", []))
	_gun.reset(lv.get("gun", false), lv.get("beam_speed", _gun.default_beam_speed))
	# No explicit spawn_yaw: face the goal (yaw and a little pitch), so the orb is in view at the start.
	var to_goal: Vector3 = lv.get("goal", lv["spawn"]) - lv["spawn"]
	var flat := Vector2(to_goal.x, to_goal.z).length()
	var yaw := rad_to_deg(atan2(-to_goal.x, -to_goal.z)) if flat > 0.1 else 0.0
	player.look(deg_to_rad(lv.get("spawn_yaw", yaw)), clampf(atan2(to_goal.y, maxf(flat, 0.1)), -0.5, 0.6))


## Back to the spawn without reloading the level or replaying the intro.
func _die() -> void:
	space.go_home()
	_spawn_player()
	_death_fade.color.a = 1.0
	create_tween().tween_property(_death_fade, "color:a", 0.0, death_fade_time)


func _physics_process(_delta: float) -> void:
	if space.is_deadly(player.global_position):
		_die()


func _process(_delta: float) -> void:
	if space.at_goal(player.global_position):
		_next_level()
	_hud.visible = level_index >= 0
	_hud.text = "%d/%d  %s%s\nR restart · N skip · Esc release mouse" % [
		level_index + 1, _levels.size(), _level["name"],
		"   [world mirrored]" if space.is_mirrored() else ""]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		if level_index < 0:
			load_title()
		else:
			load_level(level_index)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		print("textures: ", space.cycle_textures())
	elif event.is_action_pressed("next_level"):
		_next_level()


func _setup_input() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN],
		"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "restart": [KEY_R], "next_level": [KEY_N], "xray": [KEY_X],
		"run": [KEY_SHIFT],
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
	_environment = env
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
