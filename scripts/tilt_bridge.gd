extends Node
## Web-only bridge: the custom HTML shell reads the phone's motion
## sensors (JavaScript) and stores the tilt value on window.ScribbleTilt.
## Godot 4.2's web export has no accelerometer API of its own, and
## JavaScriptBridge can only evaluate expressions (not call GDScript),
## so this autoload POLLS the value from JS every frame on web builds.
##
## Web detection: the shell JS sets window.ScribbleIsWeb = true (it only
## runs in a browser, so this is 100% reliable). GDScript polls that flag
## via JavaScriptBridge. OS.get_name() is NOT reliable here (it reports
## the host OS for web exports in some builds).

var tilt_x: float = 0.0  # -1 (left) .. +1 (right), smoothed by the shell
var last_error: String = ""
var events_seen: int = 0
var perm_text: String = "none"
var is_web: bool = false
var _js: Object = null
var _started := false


func _ready() -> void:
	if Engine.has_singleton("JavaScriptBridge"):
		_js = Engine.get_singleton("JavaScriptBridge")
		_started = true
		# Poll the JS side for the web flag and sensor values.
		var result: Variant = _js.eval("typeof window.ScribbleIsWeb !== 'undefined' && window.ScribbleIsWeb")
		is_web = result == true or str(result) == "true"


func _process(_delta: float) -> void:
	if not _started or _js == null or not is_web:
		return
	var result: Variant = _js.eval("JSON.stringify({t: window.ScribbleTilt ? window.ScribbleTilt.tilt : 0, e: window.ScribbleDebug ? window.ScribbleDebug.events : -1, p: window.ScribbleDebug ? window.ScribbleDebug.perm : 'none'})")
	if typeof(result) == TYPE_STRING and result != "":
		var parsed: Variant = JSON.parse_string(result)
		if typeof(parsed) == TYPE_DICTIONARY:
			tilt_x = clampf(float(parsed.get("t", 0.0)), -1.0, 1.0)
			events_seen = int(parsed.get("e", 0))
			perm_text = str(parsed.get("p", "none"))
		else:
			last_error = "bad json"
	else:
		last_error = "no js result"