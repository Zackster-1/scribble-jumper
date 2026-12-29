extends Node
## Web-only bridge: the custom HTML shell reads the phone's motion
## sensors (JavaScript) and stores the tilt value on window.ScribbleTilt.
## Godot 4.2's web export has no accelerometer API of its own, and
## JavaScriptBridge can only evaluate expressions (not call GDScript),
## so this autoload POLLS the value from JS every frame on web builds.
## On desktop/mobile native builds this stays unused (the player uses
## Input.get_accelerometer() there instead).

signal _debug_tick

var tilt_x: float = 0.0  # -1 (left) .. +1 (right), smoothed by the shell
var last_error: String = ""
var events_seen: int = 0
var _js: Object = null
var _poll_active := false


func _ready() -> void:
	if OS.get_name() == "Web" and Engine.has_singleton("JavaScriptBridge"):
		_js = Engine.get_singleton("JavaScriptBridge")
		_poll_active = true


func _process(_delta: float) -> void:
	if not _poll_active or _js == null:
		return
	# window.ScribbleTilt is kept in sync by the HTML shell's sensor
	# listeners; reading it is a cheap expression eval. Also grab the
	# raw JS-side counters for the on-screen debug readout.
	var result: Variant = _js.eval("JSON.stringify({t: window.ScribbleTilt ? window.ScribbleTilt.tilt : 0, e: window.ScribbleDebug ? window.ScribbleDebug.events : -1, p: window.ScribbleDebug ? window.ScribbleDebug.perm : 'none'})")
	if typeof(result) == TYPE_STRING and result != "":
		var parsed: Variant = JSON.parse_string(result)
		if typeof(parsed) == TYPE_DICTIONARY:
			var prev_events: int = events_seen
			tilt_x = clampf(float(parsed.get("t", 0.0)), -1.0, 1.0)
			events_seen = int(parsed.get("e", 0))
			if events_seen != prev_events:
				last_error = "events"
			_debug_tick.emit()
		else:
			last_error = "bad json: " + str(parsed)
	else:
		last_error = "no result from JS"