extends Node
## Autoload "WorldClock": the clock that everything except the player runs on.
## World objects use WorldClock.scaled(delta) in place of delta.

## 1.0 is normal speed. Set by the player's FtlDrive.
var time_scale := 1.0
## World seconds since the game started.
var now := 0.0


func _physics_process(delta: float) -> void:
	now += scaled(delta)


func scaled(delta: float) -> float:
	return delta * time_scale
