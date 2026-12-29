extends Node
## Web-only bridge: the custom HTML shell reads the phone's motion
## sensors (JavaScript) and stores the tilt value on window.ScribbleTilt.
## Godot 4.2's web export has no accelerometer API of its own, and
## JavaScriptBridge can only evaluate expressions (not call GDScript),
## so this autoload POLLS the value from JS every frame on web builds.
## On desktop/mobile native builds this stays unused (the player uses
## Input.get_accelerometer() there instead).

var tilt_x: float = 0.0  # -1 (left) .. +1 (right), smoothed by the shell
var _js: Object = null
var _poll_active := false


func _ready() -> void:
	if OS.get_name() == "Web" and Engine.has_singleton("JavaScriptBridge"):
		_js = Engine.get_singleton("JavaScriptBridge")
		_poll_active = true


func _process(_delta: float) -> void:
	if not _poll_active or _js == null:
		return
	# window.ScribbleTilt.tilt is kept in sync by the HTML shell's
	# devicemotion listener; reading it is a cheap expression eval.
	var result: Variant = _js.eval("window.ScribbleTilt ? window.ScribbleTilt.tilt : 0")
	if typeof(result) == TYPE_FLOAT or typeof(result) == TYPE_INT:
		tilt_x = clampf(float(result), -1.0, 1.0)