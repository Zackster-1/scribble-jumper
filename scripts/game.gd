extends Node2D
## Main game orchestrator: spawning, camera, scoring, menus and restart.

const SCREEN_H := 800.0
const SCREEN_W := 480.0
const START_PLATFORM_Y := 700.0

@onready var player: Player = $Player
@onready var platforms_root: Node2D = $Platforms
@onready var enemies_root: Node2D = $Enemies
@onready var camera: Camera2D = $Camera
@onready var clouds_root: Node2D = $Clouds

var state := "menu"  # menu | playing | paused | over
var camera_y := 0.0            # world y of the screen center
var platforms_above := 700.0   # y of the topmost generated platform
var rng := RandomNumberGenerator.new()
var _shake := 0.0

var ui: CanvasLayer
var score_label: Label
var best_label: Label
var tilt_debug: Label
var menu_root: Control
var pause_root: Control
var over_root: Control
var over_title: Label
var over_score: Label
var menu_preview: Sprite2D


func _ready() -> void:
	rng.randomize()
	_build_background()
	_build_ui()
	_reset_world()
	state = "menu"
	_show_menu()
	player.died.connect(_on_player_died)
	_autotest = OS.get_cmdline_user_args().has("autotest")
	if OS.get_cmdline_user_args().has("autotest_pause_buttons"):
		_start_game()
	elif OS.get_cmdline_user_args().has("autotest_play"):
		# headless smoke test: start a run, wiggle left/right, then report
		_start_game()


var _pause_phase := 0
var _pause_t := 0.0
var _resume_btn_pos := Vector2.ZERO
var _restart_btn_pos := Vector2.ZERO
var _menu_btn_pos := Vector2.ZERO


func _click_at(world_pos: Vector2) -> void:
	# synthesize a mouse click at a screen position
	var move := InputEventMouseMotion.new()
	move.position = world_pos
	move.global_position = world_pos
	Input.parse_input_event(move)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = world_pos
	down.global_position = world_pos
	Input.parse_input_event(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = world_pos
	up.global_position = world_pos
	Input.parse_input_event(up)


var _autotest := false
var _autotest_t := 0.0


func _physics_process(delta: float) -> void:
	if not _autotest:
		return
	if OS.get_cmdline_user_args().has("autotest_pause_buttons"):
		return  # driven by the always-processing pause handler while paused
	_autotest_t += delta
	if OS.get_cmdline_user_args().has("autotest_menu"):
		print("[autotest] menu state=%s menu_visible=%s" % [state, menu_root.visible])
		if OS.get_cmdline_user_args().has("screenshot"):
			# showcase: spawn every entity type in view for an art check
			player.visible = false
			menu_root.visible = false
			score_label.visible = false
			best_label.visible = false
			# place items relative to the current camera view
			var cy := camera.position.y
			_spawn_platform_at(Vector2(110, cy + 100), Platform.Kind.BREAKABLE)
			_spawn_platform_at(Vector2(370, cy + 100), Platform.Kind.MOVING, 80.0, 1.0, true, false)
			_spawn_platform_at(Vector2(240, cy - 120), Platform.Kind.NORMAL, 0.0, 1.0, false, true)
			_spawn_enemy(Vector2(110, cy - 40), Enemy.Type.WOBBLE, 0.0)
			_spawn_enemy(Vector2(370, cy - 40), Enemy.Type.SPIKER, 0.0)
			await get_tree().create_timer(0.4).timeout
			await RenderingServer.frame_post_draw
			var shot := get_viewport().get_texture().get_image()
			shot.save_png("res://shot_menu.png")
			print("[autotest] saved shot_menu.png")
		_autotest = false
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("autotest_play"):
		if OS.get_cmdline_user_args().has("autotest_pause") and _autotest_t > 1.5 and not _shot_taken:
			_shot_taken = true
			_pause_game()
			await get_tree().create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			var shot4 := get_viewport().get_texture().get_image()
			shot4.save_png("res://shot_pause.png")
			print("[autotest] saved shot_pause.png")
			get_tree().quit()
			return
		if OS.get_cmdline_user_args().has("screenshot") and _autotest_t > 2.5 and not _shot_taken and not OS.get_cmdline_user_args().has("autotest_die"):
			_shot_taken = true
			var shot2 := get_viewport().get_texture().get_image()
			shot2.save_png("res://shot_play.png")
			print("[autotest] saved shot_play.png at score %d" % player.score)
			get_tree().quit()
			return
		_autotest_die_step(delta)
	if state != "playing":
		if state == "over" and _autotest_t > 6.0:
			print("[autotest] bot died at t=%.1f score=%d (expected sometimes)" % [_autotest_t, player.score])
			_autotest = false
			get_tree().quit()
		return
	# simple bot: steer toward the lowest platform above the player
	var target_x := player.position.x
	var best_y := -INF
	for pl in platforms_root.get_children():
		var pp: Platform = pl
		if pp.broken or pp.has_jetpack:
			continue
		# avoid enemies hovering over candidate platforms
		var near_enemy := false
		for en in enemies_root.get_children():
			var ee: Enemy = en
			if not ee.dead and absf(ee.position.x - pp.position.x) < 55.0 and absf(ee.position.y - pp.position.y) < 65.0:
				near_enemy = true
				break
		if near_enemy:
			continue
		# prefer platforms within jump reach that are above the player
		if pp.position.y > player.position.y + 10.0 or pp.position.y < player.position.y - 260.0:
			continue
		if pp.position.y > best_y:
			best_y = pp.position.y
			target_x = pp.position.x
	var dx := target_x - player.position.x
	if absf(dx) > 8.0:
		player.auto_dir = signf(dx)
	else:
		player.auto_dir = 0.0
	# report once per second using a simple counter
	var sec := int(_autotest_t)
	if sec != _autotest_last_sec:
		_autotest_last_sec = sec
		print("[autotest] t=%.1f pos=%s score=%d platforms=%d enemies=%d state=%s" % [
			_autotest_t, str(player.position), player.score,
			platforms_root.get_child_count(), enemies_root.get_child_count(), state])
	if _autotest_t > 60.0:
		print("[autotest] DONE final_score=%d state=%s" % [player.score, state])
		_autotest = false
		get_tree().quit()


func _pause_phase_step(delta: float) -> void:
	_pause_t += delta
	match _pause_phase:
		0:
			if _pause_t > 1.0:
				print("[pause-test] pausing")
				_pause_game()
				_pause_phase = 1
				_pause_t = 0.0
		1:
			if get_tree().paused and _pause_t > 0.5:
				print("[pause-test] tree paused; clicking Resume at %s" % str(_resume_btn_pos))
				_click_at(_resume_btn_pos)
				_pause_phase = 2
				_pause_t = 0.0
		2:
			if state == "playing" and not get_tree().paused:
				print("[pause-test] Resume button worked")
				_pause_phase = 3
				_pause_t = 0.0
		3:
			if _pause_t > 0.6:
				_pause_game()
				_pause_phase = 4
				_pause_t = 0.0
		4:
			if get_tree().paused and _pause_t > 0.5:
				print("[pause-test] clicking Restart at %s" % str(_restart_btn_pos))
				_click_at(_restart_btn_pos)
				_pause_phase = 5
				_pause_t = 0.0
		5:
			if state == "playing" and not get_tree().paused:
				print("[pause-test] Restart button worked")
				_pause_phase = 6
				_pause_t = 0.0
		6:
			if _pause_t > 0.6:
				_pause_game()
				_pause_phase = 7
				_pause_t = 0.0
		7:
			if get_tree().paused and _pause_t > 0.5:
				print("[pause-test] clicking Menu at %s" % str(_menu_btn_pos))
				_click_at(_menu_btn_pos)
				_pause_phase = 8
				_pause_t = 0.0
		8:
			if state == "menu" and not get_tree().paused:
				print("[pause-test] Menu button worked")
				print("[pause-test] ALL PAUSE BUTTONS PASS")
				get_tree().quit()
		_:
			pass
	if _pause_t > 6.0:
		print("[pause-test] TIMEOUT at phase %d state=%s paused=%s" % [_pause_phase, state, get_tree().paused])
		get_tree().quit()


func _autotest_die_step(delta: float) -> void:
	if not OS.get_cmdline_user_args().has("autotest_die"):
		return
	if OS.get_cmdline_user_args().has("autotest_menu"):
		print("[autotest] menu state=%s menu_visible=%s" % [state, menu_root.visible])
		_autotest = false
		get_tree().quit()
		return
	_die_t += delta
	match _die_phase:
		0:
			if state == "playing" and _die_t > 3.0:
				print("[autotest] forcing death to test game-over flow")
				player.hurt()
				_die_phase = 1
				_die_t = 0.0
		1:
			if state == "over" and _die_t > 1.5:
				print("[autotest] state after death=%s over_visible=%s" % [state, over_root.visible])
				if OS.get_cmdline_user_args().has("screenshot"):
					var shot3 := get_viewport().get_texture().get_image()
					shot3.save_png("res://shot_over.png")
					print("[autotest] saved shot_over.png")
				_die_phase = 2
				_die_t = 0.0
		2:
			if _die_t > 0.5:
				print("[autotest] restarting via start_game()")
				_start_game()
				_die_phase = 3
				_die_t = 0.0
		3:
			if _die_t > 1.0:
				print("[autotest] state after restart=%s score=%d" % [state, player.score])
				_autotest = false
				get_tree().quit()


var _die_phase := 0
var _die_t := 0.0
var _shot_taken := false


var _autotest_last_sec := -1
var _autotest_last_q := -1


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.material = GraphPaper.make_material()
	bg.size = Vector2(SCREEN_W, SCREEN_H)
	bg.z_index = -100
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)


func _process(delta: float) -> void:
	if _input_cooldown > 0.0:
		_input_cooldown -= delta
	var bg := get_node_or_null("Background") as ColorRect
	if bg:
		bg.position = camera.position - Vector2(SCREEN_W, SCREEN_H) * 0.5
		(bg.material as ShaderMaterial).set_shader_parameter("offset", Vector2(0.0, camera_y))

	if state == "playing":
		_scroll_camera()
		_generate_ahead()
		_update_clouds()
		_cull_below()
		_update_score()
		if _shake > 0.0:
			_shake = maxf(0.0, _shake - delta * 3.0)
			camera.offset = Vector2(rng.randf_range(-_shake * 7.0, _shake * 7.0), rng.randf_range(-_shake * 7.0, _shake * 7.0))
		else:
			camera.offset = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if state == "playing":
			_pause_game()
		elif state == "paused":
			_resume_game()
		return
	if event.is_action_pressed("restart") and state == "over":
		if _input_cooldown <= 0.0:
			_start_game()
		return
	if event.is_action_pressed("mute"):
		SFX.toggle_music()
		return
	if event.is_action_pressed("confirm"):
		if _input_cooldown > 0.0:
			return
		if state == "menu" or state == "over":
			_start_game()
		elif state == "paused":
			_resume_game()


var _input_cooldown := 0.0


func _process_cooldown(delta: float) -> void:
	if _input_cooldown > 0.0:
		_input_cooldown -= delta


# ------------------------------------------------------------------- world

func _reset_world() -> void:
	for c in platforms_root.get_children():
		platforms_root.remove_child(c)
		c.queue_free()
	for c in enemies_root.get_children():
		enemies_root.remove_child(c)
		c.queue_free()
	camera_y = SCREEN_H * 0.5
	camera.position = Vector2(SCREEN_W * 0.5, SCREEN_H * 0.5)
	platforms_above = START_PLATFORM_Y
	player.start_game(Vector2(SCREEN_W * 0.5, START_PLATFORM_Y - 60.0))
	_spawn_platform_at(Vector2(SCREEN_W * 0.5, START_PLATFORM_Y), Platform.Kind.NORMAL)
	platforms_above = START_PLATFORM_Y
	_generate_ahead()


func _scroll_camera() -> void:
	# the camera only ever moves up
	var target := player.position.y - SCREEN_H * 0.18
	if target < camera_y:
		camera_y = target
	camera.position.y = camera_y
	_camera_step = camera_y - _last_camera_y
	_last_camera_y = camera_y
	# falling below the bottom of the screen is fatal
	if player.position.y - camera_y > SCREEN_H * 0.5 + 40.0:
		if player.alive:
			player.alive = false
			player.velocity = Vector2.ZERO
			_game_over()


func _difficulty() -> float:
	return clampf(-camera_y / 12000.0, 0.0, 1.0)


func _generate_ahead() -> void:
	var top_needed := camera_y - SCREEN_H * 0.75
	var guard := 0
	while platforms_above > top_needed and guard < 30:
		guard += 1
		_spawn_next_row()


func _spawn_next_row() -> void:
	var d := _difficulty()
	# gap grows with difficulty but stays well under the jump apex (~222px)
	var min_gap := lerpf(55.0, 95.0, d)
	var max_gap := lerpf(95.0, 150.0, d)
	var y: float = platforms_above - rng.randf_range(min_gap, max_gap)
	platforms_above = y

	# horizontal placement: horizontally reachable within one jump
	var reach := lerpf(150.0, 230.0, d)
	var x := clampf(player.position.x + rng.randf_range(-reach, reach), 46.0, SCREEN_W - 46.0)

	var kind := Platform.Kind.NORMAL
	var speed := 0.0
	var move_dir := 1.0 if rng.randf() < 0.5 else -1.0
	if y < -600.0:
		var roll := rng.randf()
		if roll < lerpf(0.08, 0.22, d):
			kind = Platform.Kind.MOVING
			speed = lerpf(60.0, 150.0, d)
		elif roll < lerpf(0.16, 0.32, d):
			kind = Platform.Kind.BREAKABLE

	var has_spring := false
	var has_jetpack := false
	if y < -400.0 and kind == Platform.Kind.NORMAL:
		var item_roll := rng.randf()
		if item_roll < 0.05:
			has_spring = true
		elif item_roll > 0.975 and y < -1500.0:
			has_jetpack = true

	_spawn_platform_at(Vector2(x, y), kind, speed, move_dir, has_spring, has_jetpack)

	# sometimes a second platform for route choice
	if rng.randf() < lerpf(0.35, 0.15, d):
		var x2: float = x + (180.0 if x < SCREEN_W * 0.5 else -180.0) * rng.randf_range(0.8, 1.2)
		x2 = clampf(x2, 46.0, SCREEN_W - 46.0)
		if absf(x2 - x) > 90.0:
			_spawn_platform_at(Vector2(x2, y + rng.randf_range(-24.0, 24.0)), Platform.Kind.NORMAL)

	# enemies
	if y < -800.0:
		var enemy_roll := rng.randf()
		var chance := lerpf(0.05, 0.16, d)
		if enemy_roll < chance * 0.6:
			_spawn_enemy(Vector2(rng.randf_range(60.0, SCREEN_W - 60.0), y - rng.randf_range(40.0, 80.0)), Enemy.Type.WOBBLE, lerpf(40.0, 90.0, d))
		elif enemy_roll < chance:
			_spawn_enemy(Vector2(rng.randf_range(60.0, SCREEN_W - 60.0), y - rng.randf_range(40.0, 80.0)), Enemy.Type.SPIKER, 0.0)

	# decorative clouds (parallax layer)
	if rng.randf() < 0.10:
		_spawn_cloud(y - rng.randf_range(0.0, 200.0))


func _spawn_cloud(y: float) -> void:
	var art: Node = get_node("/root/Art")
	var c := Sprite2D.new()
	c.texture = art.cloud
	c.position = Vector2(rng.randf_range(40.0, SCREEN_W - 40.0), y)
	c.scale = Vector2.ONE * rng.randf_range(0.7, 1.6)
	c.modulate = Color(1, 1, 1, 0.8)
	c.z_index = -50
	clouds_root.add_child(c)


func _update_clouds() -> void:
	# clouds live in world space but scroll slower: nudge them back down
	# proportionally to camera movement so they lag behind
	for c in clouds_root.get_children():
		c.position.y += _camera_step * 0.6
		if c.position.y - camera_y > SCREEN_H * 0.6:
			clouds_root.remove_child(c)
			c.queue_free()


var _last_camera_y := 0.0
var _camera_step := 0.0


func _spawn_platform_at(pos: Vector2, kind: Platform.Kind, speed := 0.0, move_dir := 1.0, spring := false, jetpack := false) -> Platform:
	var p := Platform.new()
	p.position = pos
	p.setup(kind, speed, move_dir, spring, jetpack)
	platforms_root.add_child(p)
	p.add_to_group("platforms")
	return p


func _spawn_enemy(pos: Vector2, type: Enemy.Type, speed: float) -> void:
	var e := Enemy.new()
	e.position = pos
	e.setup(type, speed, 1.0 if rng.randf() < 0.5 else -1.0)
	enemies_root.add_child(e)
	e.add_to_group("enemies")


func _cull_below() -> void:
	for p in platforms_root.get_children():
		var plat: Platform = p
		if plat.off_screen_below(camera_y, SCREEN_H):
			plat.queue_free()
	for e in enemies_root.get_children():
		var en: Enemy = e
		if en.off_screen_below(camera_y, SCREEN_H):
			en.queue_free()


func _update_score() -> void:
	var climb := int(maxf(0.0, START_PLATFORM_Y - player.position.y))
	if climb != player.score:
		player.score = climb
		score_label.text = str(climb)


# ------------------------------------------------------------ game states

func _start_game() -> void:
	_input_cooldown = 0.4
	get_tree().paused = false
	SFX.play("click")
	_reset_world()
	state = "playing"
	menu_root.visible = false
	pause_root.visible = false
	over_root.visible = false
	score_label.visible = true
	best_label.visible = true


func _pause_game() -> void:
	state = "paused"
	pause_root.visible = true
	# pause the tree AFTER showing the menu; the menu itself keeps
	# processing via its PauseHandler (PROCESS_MODE_ALWAYS)
	await get_tree().process_frame
	get_tree().paused = true


func _resume_game() -> void:
	get_tree().paused = false
	pause_root.visible = false
	state = "playing"


func _game_over() -> void:
	if state == "over":
		return
	state = "over"
	_shake = 1.2
	var final_score := player.score
	var is_record := Scores.submit_score(final_score)
	over_title.text = "Game Over!"
	over_score.text = "Score: %d" % final_score
	if is_record:
		over_score.text += "\nNew best!"
	else:
		over_score.text += "\nBest: %d" % Scores.high_score
	SFX.play("hurt", -2.0, 0.8)
	await get_tree().create_timer(0.9).timeout
	if state == "over":
		over_root.visible = true


func _on_player_died() -> void:
	_game_over()


func _show_menu() -> void:
	menu_root.visible = true
	menu_preview.visible = true
	best_label.visible = false
	score_label.visible = false


func _quit_to_menu() -> void:
	get_tree().paused = false
	state = "menu"
	_reset_world()
	menu_root.visible = true
	pause_root.visible = false
	over_root.visible = false
	score_label.visible = false
	best_label.visible = false
	_show_menu()


# --------------------------------------------------------------------- UI

func _check_web_debug() -> void:
	var tb: Node = get_node_or_null("/root/TiltBridge")
	if tb == null or not tb.is_web:
		tilt_debug.visible = false
		return
	tilt_debug.visible = true
	tilt_debug.text = "tilt: %.2f" % tb.tilt_x


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)

	score_label = Label.new()
	score_label.add_theme_font_size_override("font_size", 34)
	score_label.add_theme_color_override("font_color", Color(0.15, 0.18, 0.25))
	score_label.position = Vector2(18, 14)
	ui.add_child(score_label)

	best_label = Label.new()
	best_label.add_theme_font_size_override("font_size", 19)
	best_label.add_theme_color_override("font_color", Color(0.4, 0.45, 0.55))
	best_label.position = Vector2(18, 58)
	ui.add_child(best_label)

	# Web tilt debug readout (bottom-left; helps diagnose on devices).
	# Web detection: TiltBridge polls a JS-side flag (reliable).
	# Poll it lazily via a timer so the label appears even if the bridge
	# starts a frame later than the UI.
	tilt_debug = Label.new()
	tilt_debug.add_theme_font_size_override("font_size", 17)
	tilt_debug.add_theme_color_override("font_color", Color(0.7, 0.15, 0.15))
	tilt_debug.position = Vector2(10, SCREEN_H - 34)
	tilt_debug.text = "..."
	tilt_debug.visible = false
	ui.add_child(tilt_debug)
	var web_timer: Timer = Timer.new()
	web_timer.wait_time = 0.5
	web_timer.one_shot = false
	web_timer.autostart = true
	web_timer.timeout.connect(_check_web_debug)
	ui.add_child(web_timer)

	# ---- menu ----
	menu_root = Control.new()
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu_root)

	var title := Label.new()
	title.text = "Scribble Jumper"
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.13, 0.17, 0.22))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, SCREEN_H * 0.13)
	title.size = Vector2(SCREEN_W, 70)
	menu_root.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "~ a doodle ascent ~"
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", Color(0.35, 0.42, 0.52))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.position = Vector2(0, SCREEN_H * 0.13 + 66)
	subtitle.size = Vector2(SCREEN_W, 40)
	menu_root.add_child(subtitle)

	menu_preview = Sprite2D.new()
	menu_preview.texture = get_node("/root/Art").player_idle
	menu_preview.position = Vector2(SCREEN_W * 0.5, SCREEN_H * 0.38)
	menu_preview.scale = Vector2(2.2, 2.2)
	menu_root.add_child(menu_preview)
	var tw := menu_preview.create_tween().set_loops()
	tw.tween_property(menu_preview, "position:y", SCREEN_H * 0.38 - 20.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(menu_preview, "position:y", SCREEN_H * 0.38, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	var play_btn := _menu_button("PLAY", 0.55)
	play_btn.pressed.connect(_start_game)
	menu_root.add_child(play_btn)

	# On the web build, an "Enable Tilt Controls" button covers the PLAY
	# button until motion permission is granted; the game cannot start
	# before tilt is enabled there. Web detection cannot rely on
	# TiltBridge.is_web here (its first JS poll may not have run yet when
	# the menu is built), so the JavaScriptBridge singleton itself is the
	# reliable signal. The overlay hides the moment permission is granted.
	var js_menu: Object = Engine.get_singleton("JavaScriptBridge")
	if js_menu != null:
		var tb_menu: Node = get_node_or_null("/root/TiltBridge")
		var gate := Button.new()
		gate.text = "Enable Tilt Controls"
		gate.add_theme_font_size_override("font_size", 22)
		gate.add_theme_color_override("font_color", Color(0.15, 0.18, 0.25))
		gate.custom_minimum_size = Vector2(220, 54)
		gate.position = Vector2(SCREEN_W * 0.5 - 110, SCREEN_H * 0.55)
		gate.size = Vector2(220, 54)
		var gate_normal := StyleBoxFlat.new()
		gate_normal.bg_color = Color(0.99, 0.97, 0.9, 0.98)
		gate_normal.border_color = Color(0.2, 0.24, 0.32)
		gate_normal.set_border_width_all(3)
		gate_normal.set_corner_radius_all(12)
		gate_normal.shadow_color = Color(0.2, 0.2, 0.25, 0.3)
		gate_normal.shadow_size = 4
		gate_normal.shadow_offset = Vector2(2, 4)
		gate.add_theme_stylebox_override("normal", gate_normal)
		var gate_hl := gate_normal.duplicate()
		gate_hl.bg_color = Color(1.0, 0.98, 0.82, 1.0)
		gate.add_theme_stylebox_override("hover", gate_hl)
		var gate_pr := gate_normal.duplicate()
		gate_pr.bg_color = Color(0.9, 0.88, 0.8, 1.0)
		gate_pr.shadow_size = 1
		gate_pr.shadow_offset = Vector2(1, 1)
		gate.add_theme_stylebox_override("pressed", gate_pr)
		gate.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		gate.pressed.connect(func() -> void:
			var js: Object = Engine.get_singleton("JavaScriptBridge")
			if js != null:
				js.eval("window.ScribbleRequestTilt && window.ScribbleRequestTilt()"))
		menu_root.add_child(gate)
		# Tell the shell JS that Godot owns the gate button, so it does NOT
		# build its own DOM permission button on top of the canvas (two
		# buttons = the top one eats taps and the Godot one looks dead).
		js_menu.eval("window.ScribbleGameGate = true")
		# Hide the overlay as soon as the JS side confirms permission.
		# Read ONLY the orientation permission field (orient_perm) — the
		# combined perm_text also carries the devicemotion state, and its
		# "denied" would never match the begins_with("orient:granted") check.
		var gate_timer := Timer.new()
		gate_timer.wait_time = 0.3
		gate_timer.autostart = true
		gate_timer.timeout.connect(func() -> void:
			if gate.visible and tb_menu != null and tb_menu.orient_perm.begins_with("orient:granted"):
				gate.visible = false)
		menu_root.add_child(gate_timer)
		# PLAY is inert while the overlay is up.
		play_btn.disabled = true
		var play_timer := Timer.new()
		play_timer.wait_time = 0.3
		play_timer.autostart = true
		play_timer.timeout.connect(func() -> void:
			play_btn.disabled = gate.visible)
		menu_root.add_child(play_timer)

	var best_menu := Label.new()
	best_menu.text = "Best: %d" % Scores.high_score
	best_menu.add_theme_font_size_override("font_size", 26)
	best_menu.add_theme_color_override("font_color", Color(0.5, 0.38, 0.15))
	best_menu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	best_menu.position = Vector2(0, SCREEN_H * 0.68)
	best_menu.size = Vector2(SCREEN_W, 40)
	menu_root.add_child(best_menu)
	menu_best_ref = best_menu

	var help := Label.new()
	help.text = "A / D or arrow keys to move\nBounce as high as you can!\nESC pause   -   M music   -   R restart"
	help.add_theme_font_size_override("font_size", 18)
	help.add_theme_color_override("font_color", Color(0.32, 0.36, 0.45))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.position = Vector2(0, SCREEN_H * 0.76)
	help.size = Vector2(SCREEN_W, 90)
	menu_root.add_child(help)

	# ---- pause ----
	var pause_handler := preload("res://scripts/pause_handler.gd").new()
	pause_handler.name = "PauseHandler"
	pause_handler.resume_requested.connect(_resume_game)
	pause_handler.mute_requested.connect(func(): SFX.toggle_music())
	pause_handler.phase_tick.connect(_pause_phase_step)
	pause_root = _make_dim_panel("Paused")
	pause_root.add_child(pause_handler)
	pause_root.visible = false
	ui.add_child(pause_root)
	var pause_title := Label.new()
	pause_title.text = "Paused"
	pause_title.add_theme_font_size_override("font_size", 44)
	pause_title.add_theme_color_override("font_color", Color(0.15, 0.18, 0.25))
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.position = Vector2(0, SCREEN_H * 0.28)
	pause_title.size = Vector2(SCREEN_W, 60)
	pause_root.add_child(pause_title)
	var resume_btn := _menu_button("Resume", 0.42)
	resume_btn.pressed.connect(_resume_game)
	pause_root.add_child(resume_btn)
	_resume_btn_pos = resume_btn.position + Vector2(110, 27)
	var restart_btn := _menu_button("Restart", 0.54)
	restart_btn.pressed.connect(_start_game)
	pause_root.add_child(restart_btn)
	_restart_btn_pos = restart_btn.position + Vector2(110, 27)
	var quit_btn := _menu_button("Menu", 0.66)
	quit_btn.pressed.connect(_quit_to_menu)
	pause_root.add_child(quit_btn)
	_menu_btn_pos = quit_btn.position + Vector2(110, 27)

	# ---- game over ----
	over_root = _make_dim_panel("")
	over_root.visible = false
	ui.add_child(over_root)

	over_title = Label.new()
	over_title.add_theme_font_size_override("font_size", 46)
	over_title.add_theme_color_override("font_color", Color(0.55, 0.15, 0.15))
	over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_title.position = Vector2(0, SCREEN_H * 0.3)
	over_title.size = Vector2(SCREEN_W, 60)
	over_root.add_child(over_title)

	over_score = Label.new()
	over_score.add_theme_font_size_override("font_size", 28)
	over_score.add_theme_color_override("font_color", Color(0.2, 0.23, 0.3))
	over_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_score.position = Vector2(0, SCREEN_H * 0.3 + 70)
	over_score.size = Vector2(SCREEN_W, 90)
	over_root.add_child(over_score)

	var again_btn := _menu_button("Play Again", 0.0)
	again_btn.pressed.connect(_start_game)
	again_btn.position = Vector2(SCREEN_W * 0.5 - 110, SCREEN_H * 0.55)
	over_root.add_child(again_btn)
	var menu_btn := _menu_button("Menu", 1.0)
	menu_btn.pressed.connect(_quit_to_menu)
	menu_btn.position = Vector2(SCREEN_W * 0.5 - 110, SCREEN_H * 0.55 + 66)
	over_root.add_child(menu_btn)


var menu_best_ref: Label


func _menu_button(text: String, index: float) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", 26)
	btn.add_theme_color_override("font_color", Color(0.15, 0.18, 0.25))
	btn.add_theme_color_override("font_hover_color", Color(0.05, 0.08, 0.12))
	btn.add_theme_color_override("font_pressed_color", Color(0.3, 0.35, 0.45))
	btn.custom_minimum_size = Vector2(220, 54)
	btn.position = Vector2(SCREEN_W * 0.5 - 110, SCREEN_H * index)
	# paper-doodle style
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.99, 0.97, 0.9, 0.98)
	normal.border_color = Color(0.2, 0.24, 0.32)
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(12)
	normal.shadow_color = Color(0.2, 0.2, 0.25, 0.3)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(2, 4)
	var hover := normal.duplicate()
	hover.bg_color = Color(1.0, 0.98, 0.82, 1.0)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.9, 0.88, 0.8, 1.0)
	pressed.shadow_size = 1
	pressed.shadow_offset = Vector2(1, 1)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.mouse_entered.connect(func(): SFX.play("click", -10.0, 1.4))
	return btn


func _make_dim_panel(_title: String) -> Control:
	var panel := Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	# keep this panel processing even while the tree is paused,
	# so its buttons stay clickable
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	# frosted "eraser dust" overlay: light, keeps the paper feeling
	var dim := ColorRect.new()
	dim.color = Color(0.93, 0.91, 0.84, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(dim)
	return panel


func _exit_tree() -> void:
	get_tree().paused = false
