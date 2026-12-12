extends Node
## Turns continuous running into FTL, and slows the WorldClock to match.

signal state_changed(state: State)

enum State { NORMAL, CHARGING, ACTIVE }

## Seconds of unbroken running needed to reach FTL.
@export var charge_time := 3.0
## Seconds that FTL lasts, whether or not the player keeps running.
@export var active_time := 5.0
## World speed during FTL, as a fraction of normal.
@export_range(0.01, 1.0) var slow_scale := 0.05
## Seconds for the world to get back to full speed afterwards.
@export var recover_time := 0.4

var state := State.NORMAL
## 0 to 1 while charging.
var charge := 0.0
## Seconds of FTL left while active.
var remaining := 0.0


func _ready() -> void:
	reset()


func reset() -> void:
	charge = 0.0
	remaining = 0.0
	_set_state(State.NORMAL)
	WorldClock.time_scale = 1.0


## Called by the player once per physics frame, in real time.
func tick(delta: float, is_running: bool) -> void:
	match state:
		State.NORMAL:
			if is_running:
				_set_state(State.CHARGING)
		State.CHARGING:
			if not is_running:
				charge = 0.0
				_set_state(State.NORMAL)
			else:
				charge = minf(charge + delta / charge_time, 1.0)
				if charge >= 1.0:
					remaining = active_time
					_set_state(State.ACTIVE)
		State.ACTIVE:
			remaining = maxf(remaining - delta, 0.0)
			if remaining <= 0.0:
				charge = 0.0
				_set_state(State.NORMAL)
	_update_clock(delta)


func _update_clock(delta: float) -> void:
	var target := 1.0
	if state == State.ACTIVE:
		target = slow_scale
	elif state == State.CHARGING:
		# Gentle at first, then steep as FTL gets close.
		target = pow(slow_scale, charge * charge)
	if target < WorldClock.time_scale:
		WorldClock.time_scale = target
	else:
		WorldClock.time_scale = move_toward(WorldClock.time_scale, target, delta / recover_time)


func _set_state(new_state: State) -> void:
	state = new_state
	state_changed.emit(state)
