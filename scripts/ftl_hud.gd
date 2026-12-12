extends CanvasLayer
## FTL charge, time left and world speed. Main shows it only on FTL levels.

const FtlDrive = preload("res://scripts/ftl_drive.gd")

var drive: FtlDrive  # set by main

@onready var _status: Label = %Status
@onready var _bar: ProgressBar = %Bar
@onready var _clock: Label = %Clock
@onready var _vignette: ColorRect = %Vignette


func _process(delta: float) -> void:
	var glow := 0.0
	match drive.state:
		FtlDrive.State.NORMAL:
			_status.text = "Hold Shift and keep running"
			_bar.value = 0.0
		FtlDrive.State.CHARGING:
			_status.text = "Charging"
			_bar.value = drive.charge
			glow = drive.charge * 0.4
		FtlDrive.State.ACTIVE:
			_status.text = "FTL  %.1f s" % drive.remaining
			_bar.value = drive.remaining / drive.active_time
			glow = 1.0
	_clock.text = "World speed %d%%" % roundi(WorldClock.time_scale * 100.0)
	var shader := _vignette.material as ShaderMaterial
	var current: float = shader.get_shader_parameter("strength")
	shader.set_shader_parameter("strength", lerpf(current, glow, 1.0 - exp(-8.0 * delta)))
