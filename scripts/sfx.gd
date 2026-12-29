extends Node
## Procedural audio: every sound effect and the background music are
## synthesized at runtime, so the game needs zero audio files.

const SAMPLE_RATE := 22050

var _streams := {}
var _players := {}
var _music: AudioStreamPlayer
var _music_timer := 0.0
var _music_step := 0
var _music_enabled := false  # music removed for now; stays in the files, off by default
var _sfx_enabled := true


func _ready() -> void:
	_build_streams()
	_music = AudioStreamPlayer.new()
	_music.stream = _make_music_loop()
	_music.volume_db = -9.0
	_music.bus = "Music"
	add_child(_music)


func _process(delta: float) -> void:
	if _music_enabled and not _music.playing:
		_music.play()


# ---------------------------------------------------------------- playback

func play(name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _sfx_enabled or not _streams.has(name):
		return
	var p: AudioStreamPlayer = _players.get(name)
	if p == null:
		p = AudioStreamPlayer.new()
		p.stream = _streams[name]
		p.bus = "SFX"
		add_child(p)
		_players[name] = p
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.play()


func set_music_enabled(v: bool) -> void:
	_music_enabled = v
	_music.stream_paused = not v


func set_sfx_enabled(v: bool) -> void:
	_sfx_enabled = v


func toggle_music() -> void:
	set_music_enabled(not _music_enabled)


# ------------------------------------------------------- stream generation

func _build_streams() -> void:
	_streams["jump"] = _tone([{"f0": 320.0, "f1": 640.0, "t": 0.14}], 0.5, "sine", 3.0)
	_streams["boing"] = _tone([{"f0": 200.0, "f1": 520.0, "t": 0.16}, {"f0": 520.0, "f1": 260.0, "t": 0.12}], 0.55, "sine", 4.0)
	_streams["spring"] = _tone([{"f0": 300.0, "f1": 900.0, "t": 0.18}, {"f0": 900.0, "f1": 1400.0, "t": 0.12}], 0.55, "square", 4.0)
	_streams["jetpack"] = _noise_burst(0.35, 0.4, 900.0)
	_streams["stomp"] = _tone([{"f0": 400.0, "f1": 120.0, "t": 0.18}], 0.6, "square", 6.0)
	_streams["hurt"] = _tone([{"f0": 240.0, "f1": 90.0, "t": 0.4}], 0.55, "sawtooth", 2.5)
	_streams["break"] = _noise_burst(0.3, 0.5, 2500.0)
	_streams["pickup"] = _tone([{"f0": 660.0, "f1": 660.0, "t": 0.07}, {"f0": 880.0, "f1": 880.0, "t": 0.07}, {"f0": 1320.0, "f1": 1320.0, "t": 0.12}], 0.4, "square", 5.0)
	_streams["click"] = _tone([{"f0": 880.0, "f1": 880.0, "t": 0.05}], 0.35, "square", 8.0)


## seq: array of {f0,f1,t} frequency ramps. Builds a wobbling tonal sound.
func _tone(seq: Array, amp: float, wave: String, decay: float = 4.0) -> AudioStreamWAV:
	var total := 0.0
	for s in seq:
		total += s["t"]
	var n := int(total * SAMPLE_RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	for i in n:
		var tt := float(i) / SAMPLE_RATE
		# find current segment
		var acc := 0.0
		var seg: Dictionary = seq[0]
		for s in seq:
			if tt < acc + s["t"] or s == seq[seq.size() - 1]:
				seg = s
				break
			acc += s["t"]
		var local := clampf((tt - acc) / seg["t"], 0.0, 1.0)
		var f: float = lerpf(seg["f0"], seg["f1"], local)
		phase += f / SAMPLE_RATE
		var sample := 0.0
		match wave:
			"sine":
				sample = sin(TAU * phase)
			"square":
				sample = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			"sawtooth":
				sample = fmod(phase, 1.0) * 2.0 - 1.0
		var env := pow(1.0 - float(i) / float(n), decay)
		# tiny attack to avoid clicks
		env *= minf(tt / 0.005, 1.0)
		var v := int(clampf(sample * amp * env, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _noise_burst(duration: float, amp: float, lowpass := 3000.0) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var lp := 0.0
	var coeff := clampf(lowpass / SAMPLE_RATE, 0.01, 1.0)
	for i in n:
		var white := randf_range(-1.0, 1.0)
		lp += (white - lp) * coeff
		var env := pow(1.0 - float(i) / float(n), 2.0)
		var v := int(clampf(lp * amp * env * 2.0, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


## A simple, cheerful looping chiptune bassline + arpeggio.
func _make_music_loop() -> AudioStreamWAV:
	var bpm := 132.0
	var step_time := 60.0 / bpm / 2.0  # eighth notes
	# A minor pentatonic-ish progression, 32 eighth-note steps.
	var bass := [110.0, 110.0, 164.81, 164.81, 87.31, 87.31, 130.81, 130.81,
		98.0, 98.0, 146.83, 146.83, 110.0, 110.0, 164.81, 196.0]
	var lead := [440.0, 523.25, 659.25, 523.25, 349.23, 440.0, 523.25, 440.0,
		392.0, 493.88, 587.33, 493.88, 440.0, 523.25, 659.25, 783.99]
	var steps := bass.size()
	var total := step_time * steps
	var n := int(total * SAMPLE_RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase_b := 0.0
	var phase_l := 0.0
	for i in n:
		var tt := float(i) / SAMPLE_RATE
		var step := int(tt / step_time) % steps
		var local := fmod(tt, step_time)
		# bass: soft triangle on the root, each step
		var fb: float = bass[step]
		phase_b += fb / SAMPLE_RATE
		var bph := fmod(phase_b, 1.0)
		var bass_s := absf(bph * 4.0 - 2.0) - 1.0  # triangle
		var b_env := clampf(1.0 - local / step_time * 1.4, 0.0, 1.0)
		# lead: square blips, only every other step for a spacious feel
		var fl: float = lead[step]
		phase_l += fl / SAMPLE_RATE
		var lead_s := 1.0 if fmod(phase_l, 1.0) < 0.5 else -1.0
		var l_env := clampf(1.0 - local / step_time * 2.2, 0.0, 1.0) * 0.5
		var mix := bass_s * 0.34 * b_env + lead_s * 0.16 * l_env
		var v := int(clampf(mix, -1.0, 1.0) * 30000.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
