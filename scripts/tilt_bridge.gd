extends Node
## Web-only bridge: the custom HTML shell reads the phone's motion
## sensors (JavaScript) and stores the tilt value on window.ScribbleTilt.
## Godot 4.2's web export has no accelerometer API of its own, and
## JavaScriptBridge can only evaluate expressions (not call GDScript),
## so this autoload POLLS the value from JS every frame on web builds.
##
## Web detection: the shell JS sets window.ScribbleIsWeb = "yes" (it only
## runs in a browser, so this is 100% reliable). IMPORTANT: eval() returns
## null for non-string results, so the flag must be read as a STRING.
## OS.get_name() is NOT reliable here (it reports the host OS for web
## exports in some builds).

var tilt_x: float = 0.0  # -1 (left) .. +1 (right), smoothed by the shell
var events_seen: int = 0
var perm_text: String = "none"
var orient_perm: String = "none"  # just the deviceorientation permission state ("orient:granted", "orient:denied", ...)
var is_web: bool = false
var js_alive: bool = false  # did the JS side answer at all?
var last_raw: String = ""   # raw JSON string from JS (for debugging)
var sensitivity: float = 1.0  # tilt gain multiplier (Doodle Jump-like feel)
var _js: Object = null


func _ready() -> void:
	if Engine.has_singleton("JavaScriptBridge"):
		_js = Engine.get_singleton("JavaScriptBridge")


func _process(_delta: float) -> void:
	if _js == null:
		return
	# Single JSON read carries everything: web flag, tilt, events, perm.
	# Strings only — eval() returns null for booleans/numbers.
	var result: Variant = _js.eval("JSON.stringify({web: typeof window.ScribbleIsWeb !== 'undefined', t: window.ScribbleTilt ? window.ScribbleTilt.tilt : 0, e: window.ScribbleDebug ? window.ScribbleDebug.events : -1, p: window.ScribbleDebug ? window.ScribbleDebug.perm : 'none', m: window.ScribbleDebug ? window.ScribbleDebug.mperm : 'none'})")
	if typeof(result) != TYPE_STRING or result == "":
		return
	js_alive = true
	last_raw = result
	var parsed: Variant = JSON.parse_string(result)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	is_web = bool(parsed.get("web", false))
	if not is_web:
		return
	# Fast path: the tilt value itself is read with a tiny dedicated eval
	# (one JSON round-trip for everything else is too slow and adds latency).
	# No JSON parsing here -- just parse a bare number.
	var raw_t: Variant = _js.eval("String(window.ScribbleTilt ? window.ScribbleTilt.tilt : 0)")
	if typeof(raw_t) == TYPE_STRING and raw_t != "" and raw_t.is_valid_float():
		tilt_x = clampf(float(raw_t), -1.0, 1.0)
	events_seen = int(parsed.get("e", 0))
	orient_perm = str(parsed.get("p", "none"))
	perm_text = orient_perm + " / " + str(parsed.get("m", "none"))