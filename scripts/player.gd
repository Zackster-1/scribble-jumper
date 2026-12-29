class_name Player
extends Node2D
## The doodle hero. Custom platformer physics: gravity, one-way platforms,
## screen wrap, squash & stretch, springs, jetpack and stomping.

signal died
signal score_changed(new_score: int)

const GRAVITY := 1300.0
const JUMP_VELOCITY := 760.0        # apex ~222px, always clears max gap
const MAX_FALL := 900.0             # terminal velocity keeps landings reliable
const SPRING_VELOCITY := 1250.0
const JETPACK_VELOCITY := 980.0
const JETPACK_TIME := 1.35
const MAX_SPEED := 475.0
# Direct-velocity steering (Doodle Jump feel): tilt maps straight to a target
# horizontal speed, and the actual speed chases that target quickly. This is
# far more controllable than acceleration-based movement, where momentum makes
# the doodle overshoot every mid-air correction. The chase rate (below) sets
# responsiveness: high = snappy/direct, low = floaty. Tuned so a tilt change
# is felt almost immediately but still eases in slightly (not robotically
# instant), which reads as "controlled" rather than "slippery".
const STEER_RESPONSE := 14.0   # 1/seconds: how fast speed chases the target
const FEET_OFFSET := 26.0           # feet below origin
const BODY_HALF_W := 20.0

var velocity := Vector2.ZERO
var facing := 1.0
var alive := true
var score := 0
var auto_dir := 0.0   # autotest steering override
var touch_dir := 0.0  # mobile: -1/0/1 from touch zones or tilt
var _touch_ids := {}  # touch index -> direction (last pressed wins)
var _touch_order := []
var _tilt_enabled := false
var _web_tilt := false  # tilt via TiltBridge (web export only)

var _jetpack_timer := 0.0
var _stretch := 0.0                 # -1 stretched .. +1 squashed
var _prev_feet := 0.0
var _hurt := false
var _trail_enabled := false

@onready var _sprite: Sprite2D = $Sprite


func _ready() -> void:
	_sprite.texture = (get_node_or_null("/root/Art") as Node).player_idle
	z_index = 10
	_tilt_enabled = DisplayServer.is_touchscreen_available()
	# On the web export there is no accelerometer API, so tilt comes in
	# through the TiltBridge autoload (fed by the HTML shell's JS).
	# Touchscreen detection can be unreliable in mobile browsers, so on
	# web we enable tilt unconditionally. Web detection is done by the
	# bridge (JS-side flag), not OS.get_name().
	var tb: Node = get_node_or_null("/root/TiltBridge")
	_web_tilt = tb != null and tb.is_web
	if _web_tilt:
		_tilt_enabled = true


func _unhandled_input(event: InputEvent) -> void:
	if not (_tilt_enabled or _web_tilt):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var dir := -1.0 if event.position.x < 240.0 else 1.0
			_touch_ids[event.index] = dir
			_touch_order.append(event.index)
		else:
			_touch_ids.erase(event.index)
			_touch_order.erase(event.index)
		_recompute_touch_dir()


func _recompute_touch_dir() -> void:
	if _touch_order.is_empty():
		touch_dir = 0.0
		return
	# the most recently pressed touch wins
	touch_dir = _touch_ids[_touch_order[-1]]


func start_game(start_pos: Vector2) -> void:
	position = start_pos
	velocity = Vector2(0, -JUMP_VELOCITY)
	alive = true
	score = 0
	_jetpack_timer = 0.0
	_hurt = false
	_trail_enabled = false
	_prev_feet = position.y + FEET_OFFSET
	_sprite.texture = (get_node_or_null("/root/Art") as Node).player_idle
	_sprite.rotation = 0.0
	visible = true


func is_stomping() -> bool:
	return velocity.y > 60.0


func hurt() -> void:
	if not alive or _jetpack_timer > 0.0:
		return
	alive = false
	_hurt = true
	_sprite.texture = (get_node_or_null("/root/Art") as Node).player_hurt
	velocity = Vector2(randf_range(-120.0, 120.0), -350.0)
	_trail_enabled = false
	SFX.play("hurt", 0.0)
	died.emit()


func _physics_process(delta: float) -> void:
	if not alive:
		# dramatic tumble after death
		velocity.y += GRAVITY * delta
		position += velocity * delta
		_sprite.rotation += 9.0 * delta
		return

	var input_dir := auto_dir
	if input_dir == 0.0:
		input_dir = touch_dir
	if input_dir == 0.0:
		if Input.is_action_pressed("move_left"):
			input_dir -= 1.0
		if Input.is_action_pressed("move_right"):
			input_dir += 1.0
	if input_dir == 0.0:
		# On web, tilt comes from the HTML shell via TiltBridge. The bridge
		# confirms is_web only after its first JS poll, which can land after
		# _ready(), so check the live flag here rather than a latched one.
		var tb: Node = get_node_or_null("/root/TiltBridge")
		var web_tilt_live: bool = tb != null and tb.is_web
		if web_tilt_live:
			# Direct-velocity steering (Doodle Jump feel). The shell already
			# applies a deadzone and maps tilt proportionally to -1..+1, so
			# here we just use the value directly (no extra deadzone that
			# would double-apply and create a felt "jump" at the threshold).
			input_dir = clampf(tb.tilt_x * tb.sensitivity, -1.0, 1.0)
		elif _tilt_enabled:
			# gyro tilt steering (device held in portrait)
			var ax: float = Input.get_accelerometer().x
			if absf(ax) > 0.12:
				input_dir = clampf(ax * 2.2, -1.0, 1.0)

	# Horizontal steering: DIRECT velocity model (Doodle Jump feel).
	# The tilt/touch/key input sets a target speed; the actual speed chases
	# that target quickly. No momentum buildup, no overshoot — the doodle
	# tracks the input closely, which is what makes tilt steering feel
	# controllable. Re-centering the phone stops the doodle promptly.
	var target_speed := input_dir * MAX_SPEED
	velocity.x = lerpf(velocity.x, target_speed, clampf(STEER_RESPONSE * delta, 0.0, 1.0))
	if input_dir != 0.0:
		facing = input_dir
	velocity.x = clampf(velocity.x, -MAX_SPEED, MAX_SPEED)

	_prev_feet = position.y + FEET_OFFSET

	if _jetpack_timer > 0.0:
		_jetpack_timer -= delta
		velocity.y = -JETPACK_VELOCITY
		_stretch = lerpf(_stretch, -0.7, 12.0 * delta)
		_trail_enabled = true
		# flame particles
		if randf() < 0.9:
			_emit_flame()
	else:
		velocity.y += GRAVITY * delta
		velocity.y = minf(velocity.y, MAX_FALL)
		_trail_enabled = velocity.y < -500.0

	position += velocity * delta

	# screen wrap
	var hw := 24.0
	if position.x < -hw:
		position.x = 480.0 + hw
	elif position.x > 480.0 + hw:
		position.x = -hw

	if _jetpack_timer <= 0.0:
		_check_platform_bounces()
		_check_enemy_contacts()
		_update_visuals(delta)
	else:
		_update_visuals(delta)


func _emit_flame() -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 10
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.direction = Vector2(0, 1)
	p.spread = 30.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 260.0
	p.gravity = Vector2(0, 300)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.color = Color(1.0, 0.6, 0.15, 0.9)
	p.position = position + Vector2(rng_x(), FEET_OFFSET * 0.55)
	get_parent().add_child(p)
	get_tree().create_timer(0.6).timeout.connect(p.queue_free)


func rng_x() -> float:
	return randf_range(-4.0, 4.0)


func _check_platform_bounces() -> void:
	if velocity.y <= 0.0:
		return
	var feet := position.y + FEET_OFFSET
	var best: Platform = null
	var best_top := INF
	var platforms := get_tree().get_nodes_in_group("platforms")
	for platform in platforms:
		if not is_instance_valid(platform):
			continue
		var p: Platform = platform
		if p.broken:
			continue
		var top := p.position.y - 11.0
		if _prev_feet > top + 4.0:
			continue
		if feet < top - 2.0:
			continue
		if absf(position.x - p.position.x) > 46.0 + BODY_HALF_W:
			continue
		if top < best_top:
			best_top = top
			best = p
	if best != null:
		_on_land(best, best_top)


func _on_land(p: Platform, _top: float) -> void:
	position.y = _top - FEET_OFFSET
	velocity.y = -JUMP_VELOCITY
	_stretch = 0.8
	_prev_feet = position.y + FEET_OFFSET
	p.step_on()

	if p.has_spring and absf(position.x - p.position.x) < 22.0:
		velocity.y = -SPRING_VELOCITY
		_stretch = -1.0
		SFX.play("spring", 0.0)
		_burst_spark(Color(1.0, 0.8, 0.3))
	elif p.has_jetpack:
		_jetpack_timer = JETPACK_TIME
		SFX.play("jetpack", -2.0)
		_burst_spark(Color(1.0, 0.55, 0.2))
	else:
		SFX.play("jump", -8.0, 1.0 + minf(score / 4000.0, 0.25))


func _burst_spark(color: Color) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 14
	p.lifetime = 0.4
	p.explosiveness = 1.0
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 220.0
	p.gravity = Vector2(0, 400)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 5.0
	p.color = color
	p.position = position + Vector2(0, FEET_OFFSET * 0.5)
	get_parent().add_child(p)
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)


func _check_enemy_contacts() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var enemy: Enemy = e
		if enemy.dead:
			continue
		var dx := absf(position.x - enemy.position.x)
		var dy := position.y - enemy.position.y
		if dx < 30.0 and absf(dy) < 30.0:
			if velocity.y > 60.0 and _prev_feet <= enemy.position.y - 2.0:
				enemy.stomp()
				velocity.y = -JUMP_VELOCITY * 0.9
				_stretch = -0.8
			else:
				hurt()
				return


func _update_visuals(delta: float) -> void:
	# settle stretch toward 0
	_stretch = lerpf(_stretch, 0.0, 6.0 * delta)
	var art: Node = get_node_or_null("/root/Art")
	if _jetpack_timer > 0.0:
		_sprite.texture = art.player_stretch if _stretch < 0.0 else art.player_idle
	elif absf(_stretch) > 0.35:
		_sprite.texture = art.player_stretch if _stretch < 0.0 else art.player_squash
	else:
		_sprite.texture = art.player_idle
	# lean into movement
	_sprite.rotation = lerpf(_sprite.rotation, clampf(velocity.x / MAX_SPEED, -1, 1) * 0.18, 10.0 * delta)
	# squash axis follows velocity a little when falling fast
	if velocity.y > 700.0 and absf(_stretch) < 0.2:
		_sprite.scale = Vector2(0.94, 1.06)
	else:
		_sprite.scale = Vector2.ONE

	if _trail_enabled:
		if randf() < 0.4:
			var t := CPUParticles2D.new()
			t.one_shot = true
			t.emitting = true
			t.amount = 5
			t.lifetime = 0.3
			t.explosiveness = 1.0
			t.direction = Vector2(0, 1)
			t.spread = 40.0
			t.initial_velocity_min = 40.0
			t.initial_velocity_max = 90.0
			t.scale_amount_min = 2.0
			t.scale_amount_max = 4.0
			t.color = Color(0.6, 0.85, 1.0, 0.7)
			t.position = position + Vector2(rng_x() * 2.0, FEET_OFFSET * 0.4)
			get_parent().add_child(t)
			get_tree().create_timer(0.6).timeout.connect(t.queue_free)


func add_score(amount: int) -> void:
	score += amount
	score_changed.emit(score)
