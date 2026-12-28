extends Control
## Handler for the pause menu. The game tree is paused while this menu is up,
## so this node runs with PROCESS_MODE_ALWAYS to keep listening for input
## (ESC to resume, M to toggle music) and keep buttons clickable.
## Also drives the autotest pause-button phase machine while paused.

signal resume_requested
signal mute_requested
signal phase_tick

var _cooldown := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	if OS.get_cmdline_user_args().has("autotest_pause_buttons"):
		phase_tick.emit(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _cooldown > 0.0:
		return
	if event.is_action_pressed("pause"):
		_cooldown = 0.3
		resume_requested.emit()
	elif event.is_action_pressed("mute"):
		_cooldown = 0.3
		mute_requested.emit()