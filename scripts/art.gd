extends Node
## Procedural art factory. Draws every sprite of the game at startup with
## wobbly, hand-sketched outlines so everything looks pen-drawn on paper.

# Preload explicitly instead of relying on the global class cache, which is
# not committed to git and can be missing on a fresh checkout (runner exports).
const Ink := preload("res://scripts/ink.gd")

# --- textures exposed to the rest of the game -----------------------------
var player_idle: ImageTexture
var player_stretch: ImageTexture
var player_squash: ImageTexture
var player_hurt: ImageTexture
var platform_green: ImageTexture
var platform_blue: ImageTexture
var platform_brown: ImageTexture
var platform_brown_cracked: ImageTexture
var spring: ImageTexture
var jetpack: ImageTexture
var enemy_a: ImageTexture
var enemy_b: ImageTexture
var spike: ImageTexture
var cloud: ImageTexture
var heart: ImageTexture


func save_all() -> void:
	var dir := DirAccess.open("res://")
	var map := {
		"player_idle": player_idle, "player_stretch": player_stretch,
		"player_squash": player_squash, "player_hurt": player_hurt,
		"platform_green": platform_green, "platform_blue": platform_blue,
		"platform_brown": platform_brown, "platform_brown_cracked": platform_brown_cracked,
		"spring": spring, "jetpack": jetpack,
		"enemy_a": enemy_a, "enemy_b": enemy_b, "spike": spike,
		"cloud": cloud, "heart": heart,
	}
	for key in map:
		var img: Image = (map[key] as ImageTexture).get_image()
		img.save_png("res://dump_%s.png" % key)


func _ready() -> void:
	player_idle = _draw_player(false, 0.0)
	player_stretch = _draw_player(true, -1.0)
	player_squash = _draw_player(true, 1.0)
	player_hurt = _draw_player(false, 0.0, true)
	platform_green = _draw_platform(Color(0.36, 0.78, 0.42), Color(0.16, 0.45, 0.2), false)
	platform_blue = _draw_platform(Color(0.35, 0.62, 0.92), Color(0.15, 0.34, 0.6), false)
	platform_brown = _draw_platform(Color(0.76, 0.56, 0.36), Color(0.42, 0.28, 0.14), false)
	platform_brown_cracked = _draw_platform(Color(0.76, 0.56, 0.36), Color(0.42, 0.28, 0.14), true)
	spring = _draw_spring()
	jetpack = _draw_jetpack()
	enemy_a = _draw_enemy(0)
	enemy_b = _draw_enemy(1)
	spike = _draw_spike()
	cloud = _draw_cloud()
	heart = _draw_heart()


# ------------------------------------------------------------------ player

func _draw_player(stretchy: bool, squash_amount: float, hurt := false) -> ImageTexture:
	# Base body: 62 x 54 ellipse-ish blob with legs and big cartoon eyes.
	var w := 96
	var h := 96
	var img := Ink.new_img(w, h)
	var rng := Ink.Rng.new(777)
	var body_color := Color(0.42, 0.85, 0.62) if not hurt else Color(0.55, 0.85, 0.95)
	var outline := Color(0.10, 0.36, 0.26) if not hurt else Color(0.15, 0.3, 0.4)

	# squash_amount: -1 stretch (tall/thin), 0 normal, +1 squash (wide/flat)
	var body_rx := 26.0 + squash_amount * 8.0
	var body_ry := 24.0 - squash_amount * 7.0
	if stretchy:
		body_rx = 26.0 + squash_amount * 5.0
		body_ry = 24.0 - squash_amount * 5.0
	var center := Vector2(w * 0.5, h * 0.52)

	# legs (four stubby doodle legs)
	var leg_color := outline.darkened(0.15)
	for i in range(4):
		var lx := center.x - 21.0 + i * 14.0
		var top := center + Vector2(lx - center.x, body_ry * 0.72)
		var foot := top + Vector2(rng.rangef_range(2.0), 13.0 - absf(squash_amount) * 4.0)
		Ink._dot_disc(img, top, foot, leg_color, 3.2, rng, 0.5)
		Ink.disc(img, foot + Vector2(2.0, 1.0), 4.0, leg_color, rng)

	# sprout antenna on top
	var sprout_base := center + Vector2(2.0, -body_ry - 1.0)
	var sprout_tip := sprout_base + Vector2(5.0, -12.0)
	Ink._dot_disc(img, sprout_base, sprout_tip, Color(0.25, 0.6, 0.35), 2.2, rng, 0.4)
	Ink.disc(img, sprout_tip + Vector2(2.5, -1.5), 4.2, Color(0.5, 0.85, 0.4), rng)
	Ink.disc(img, sprout_tip + Vector2(-2.5, 0.5), 3.2, Color(0.4, 0.75, 0.35), rng)

	# body fill + wobbly outline
	var body_pts := Ink.ellipse_points(Vector2(body_rx, body_ry), 30)
	var shifted := PackedVector2Array()
	for p in body_pts:
		shifted.append(p + center)
	Ink.fill_poly(img, shifted, body_color)
	# second pass slightly offset for a sketchy double-line feel
	Ink.wobble_outline(img, shifted, outline, 3.4, rng, 1.3)
	var shifted2 := PackedVector2Array()
	for p in shifted:
		shifted2.append(p + Vector2(rng.rangef_range(0.8), rng.rangef_range(0.8)))
	Ink.wobble_outline(img, shifted2, Color(outline.r, outline.g, outline.b, 0.5), 2.0, rng, 1.0)

	# belly patch
	var belly := Ink.ellipse_points(Vector2(body_rx * 0.55, body_ry * 0.5), 18)
	var belly_pts := PackedVector2Array()
	for p in belly:
		belly_pts.append(p + center + Vector2(0, body_ry * 0.35))
	Ink.fill_poly(img, belly_pts, Color(0.85, 0.98, 0.88))

	# eyes (two big white circles with pupils looking slightly right)
	var eye_y := center.y - body_ry * 0.35
	var eye_r := 8.5
	for side in [-1.0, 1.0]:
		var eye_c := center + Vector2(side * 11.0 - 2.0, eye_y - center.y + (center.y - eye_y))
		eye_c = Vector2(center.x + side * 11.0 - 2.0, eye_y)
		Ink.disc(img, eye_c, eye_r, Color(1, 1, 1, 0.95), rng)
		Ink.wobble_outline(img, Ink.offset_points(Ink.ellipse_points(Vector2(eye_r, eye_r), 16), eye_c), outline, 1.8, rng, 0.6)
		var pupil_off := Vector2(2.5, 1.0) if not hurt else Vector2(0, 2.0)
		if hurt:
			# X_X eyes
			var r := 4.5
			Ink._dot_disc(img, eye_c + Vector2(-r, -r), eye_c + Vector2(r, r), outline, 1.8, rng, 0.2)
			Ink._dot_disc(img, eye_c + Vector2(r, -r), eye_c + Vector2(-r, r), outline, 1.8, rng, 0.2)
		else:
			Ink.disc(img, eye_c + pupil_off, 3.8, Color(0.1, 0.12, 0.15), rng)
			Ink.disc(img, eye_c + pupil_off + Vector2(1.4, -1.4), 1.3, Color(1, 1, 1, 0.9), rng)

	# mouth
	var mouth_c := center + Vector2(0.0, body_ry * 0.18)
	if hurt:
		Ink._dot_disc(img, mouth_c + Vector2(-5, 2), mouth_c + Vector2(5, -1), outline, 1.8, rng, 0.4)
	else:
		var smile := PackedVector2Array()
		for i in range(9):
			var t := float(i) / 8.0
			smile.append(mouth_c + Vector2(lerpf(-6.0, 6.0, t), sin(t * PI) * 4.0))
		Ink.wobble_outline(img, smile, outline, 2.2, rng, 0.4, false)

	return Ink.to_texture(img)


# --------------------------------------------------------------- platforms

func _draw_platform(fill: Color, outline: Color, cracked: bool) -> ImageTexture:
	var w := 92
	var h := 34
	var img := Ink.new_img(w, h)
	var rng := Ink.Rng.new(int(fill.r * 997) + int(fill.g * 131) + 42)
	var size := Vector2(76.0, 17.0)
	var pts := Ink.offset_points(Ink.rounded_rect_points(size, 8.0, 4), Vector2(w * 0.5, h * 0.45))
	Ink.fill_poly(img, pts, fill)
	# soft top highlight
	var hi := Ink.offset_points(Ink.rounded_rect_points(Vector2(64.0, 6.0), 3.0, 3), Vector2(w * 0.5, h * 0.45 - 4.0))
	Ink.fill_poly(img, hi, Color(fill.r + 0.22, fill.g + 0.18, fill.b + 0.18, 0.85))
	Ink.wobble_outline(img, pts, outline, 3.2, rng, 1.2)
	var pts2 := PackedVector2Array()
	for p in pts:
		pts2.append(p + Vector2(rng.rangef_range(0.9), rng.rangef_range(0.9)))
	Ink.wobble_outline(img, pts2, Color(outline.r, outline.g, outline.b, 0.45), 1.8, rng, 1.0)
	# little scribble texture lines on the surface
	for i in range(3):
		var y := h * 0.45 + rng.rangef(-3.0, 4.0)
		Ink._dot_disc(img, Vector2(w * 0.5 + rng.rangef(-26.0, -12.0), y), Vector2(w * 0.5 + rng.rangef(12.0, 26.0), y), Color(outline.r, outline.g, outline.b, 0.25), 1.1, rng, 0.8)
	if cracked:
		# zig-zag cracks
		for k in range(2):
			var x0 := w * 0.5 + (-14.0 if k == 0 else 10.0)
			var crack := PackedVector2Array()
			var yy := h * 0.45 - 8.0
			for i in range(6):
				crack.append(Vector2(x0 + (3.0 if i % 2 == 0 else -3.0) + rng.rangef_range(1.5), yy + i * 3.2))
			Ink.wobble_outline(img, crack, Color(0.25, 0.15, 0.08), 2.0, rng, 0.5, false)
	return Ink.to_texture(img)


# ---------------------------------------------------------------- items

func _draw_spring() -> ImageTexture:
	var img := Ink.new_img(40, 44)
	var rng := Ink.Rng.new(31)
	# coil
	var coil_color := Color(0.85, 0.3, 0.35)
	var pts := PackedVector2Array()
	for i in range(14):
		var t := float(i) / 13.0
		pts.append(Vector2(20.0 + sin(t * PI * 5.0) * 11.0, 40.0 - t * 26.0))
	Ink.wobble_outline(img, pts, coil_color, 3.4, rng, 0.7, false)
	# top pad
	var pad := Ink.offset_points(Ink.rounded_rect_points(Vector2(26.0, 8.0), 4.0, 3), Vector2(20.0, 9.0))
	Ink.fill_poly(img, pad, Color(0.95, 0.75, 0.3))
	Ink.wobble_outline(img, pad, Color(0.55, 0.38, 0.1), 2.6, rng, 0.8)
	# base
	var base := Ink.offset_points(Ink.rounded_rect_points(Vector2(22.0, 6.0), 3.0, 3), Vector2(20.0, 40.0))
	Ink.fill_poly(img, base, Color(0.6, 0.62, 0.68))
	Ink.wobble_outline(img, base, Color(0.25, 0.26, 0.3), 2.2, rng, 0.7)
	return Ink.to_texture(img)


func _draw_jetpack() -> ImageTexture:
	var img := Ink.new_img(44, 52)
	var rng := Ink.Rng.new(55)
	var body := Ink.offset_points(Ink.rounded_rect_points(Vector2(24.0, 30.0), 10.0, 4), Vector2(22.0, 20.0))
	Ink.fill_poly(img, body, Color(0.92, 0.45, 0.3))
	Ink.wobble_outline(img, body, Color(0.5, 0.18, 0.1), 3.0, rng, 1.0)
	# window
	Ink.disc(img, Vector2(22.0, 14.0), 6.0, Color(0.75, 0.92, 1.0), rng)
	Ink.wobble_outline(img, Ink.offset_points(Ink.ellipse_points(Vector2(6, 6), 14), Vector2(22, 14)), Color(0.5, 0.18, 0.1), 2.0, rng, 0.5)
	# nozzle
	var noz := PackedVector2Array([Vector2(14, 34), Vector2(30, 34), Vector2(27, 42), Vector2(17, 42)])
	Ink.fill_poly(img, noz, Color(0.55, 0.57, 0.62))
	Ink.wobble_outline(img, noz, Color(0.22, 0.23, 0.28), 2.4, rng, 0.7)
	# flame
	var flame := PackedVector2Array([Vector2(17, 42), Vector2(22, 51), Vector2(27, 42)])
	Ink.fill_poly(img, flame, Color(1.0, 0.75, 0.2, 0.95))
	Ink.wobble_outline(img, flame, Color(0.95, 0.45, 0.1), 2.0, rng, 0.6, false)
	return Ink.to_texture(img)


func _draw_enemy(frame: int) -> ImageTexture:
	var img := Ink.new_img(72, 64)
	var rng := Ink.Rng.new(900 + frame * 13)
	var center := Vector2(36, 36)
	var r := 24.0
	var body := Color(0.72, 0.4, 0.85)
	var outline := Color(0.33, 0.13, 0.42)
	# little horns / tufts that flap between frames
	var tuft_lift := -6.0 if frame == 0 else 2.0
	for side in [-1.0, 1.0]:
		var base := center + Vector2(side * 12.0, -r * 0.82)
		var tip := base + Vector2(side * 5.0, -10.0 + tuft_lift)
		Ink._dot_disc(img, base, tip, outline, 3.0, rng, 0.5)
	# blobby body
	var pts := PackedVector2Array()
	for i in range(26):
		var ang := TAU * float(i) / 26.0
		var wob := sin(ang * 3.0 + float(frame) * 1.7) * 2.2
		pts.append(center + Vector2(cos(ang), sin(ang)) * (r + wob) * Vector2(1.05, 0.92))
	Ink.fill_poly(img, pts, body)
	Ink.wobble_outline(img, pts, outline, 3.4, rng, 1.2)
	# angry eyebrows + eyes
	for side in [-1.0, 1.0]:
		var eye_c := center + Vector2(side * 9.0, -5.0)
		Ink.disc(img, eye_c, 6.5, Color(1, 1, 1, 0.95), rng)
		Ink.disc(img, eye_c + Vector2(0, 1.5), 3.0, Color(0.12, 0.08, 0.15), rng)
	# angry eyebrows + eyes
	for side in [-1.0, 1.0]:
		var eye_c := center + Vector2(side * 9.0, -5.0)
		Ink.disc(img, eye_c, 6.5, Color(1, 1, 1, 0.95), rng)
		Ink.disc(img, eye_c + Vector2(0, 1.5), 3.0, Color(0.12, 0.08, 0.15), rng)
		var brow_in := eye_c + Vector2(-5.0 * side, -4.5)
		var brow_out := eye_c + Vector2(6.0 * side, -8.0)
		Ink._dot_disc(img, brow_in, brow_out, outline, 2.4, rng, 0.3)
	# jagged mouth
	var mouth := PackedVector2Array()
	for i in range(7):
		mouth.append(center + Vector2(lerpf(-11.0, 11.0, float(i) / 6.0), 9.0 + (2.5 if i % 2 == 0 else -1.0)))
	Ink.wobble_outline(img, mouth, outline, 2.6, rng, 0.4, false)
	# feet
	for side in [-1.0, 1.0]:
		Ink.disc(img, center + Vector2(side * 12.0, r * 0.86), 6.0, outline.darkened(0.1), rng)
	return Ink.to_texture(img)


func _draw_spike() -> ImageTexture:
	# A grumpy spiked ball enemy.
	var img := Ink.new_img(60, 60)
	var rng := Ink.Rng.new(424)
	var center := Vector2(30, 32)
	var r := 16.0
	for i in range(10):
		var ang := TAU * float(i) / 10.0 + 0.3
		var tip := center + Vector2(cos(ang), sin(ang)) * (r + 9.0)
		var b1 := center + Vector2(cos(ang - 0.18), sin(ang - 0.18)) * r
		var b2 := center + Vector2(cos(ang + 0.18), sin(ang + 0.18)) * r
		var tri := PackedVector2Array([b1, tip, b2])
		Ink.fill_poly(img, tri, Color(0.35, 0.36, 0.42))
		Ink.wobble_outline(img, tri, Color(0.15, 0.16, 0.2), 2.0, rng, 0.4, false)
	Ink.disc(img, center, r, Color(0.52, 0.54, 0.6), rng)
	Ink.wobble_outline(img, Ink.offset_points(Ink.ellipse_points(Vector2(r, r), 20), center), Color(0.15, 0.16, 0.2), 2.8, rng, 0.8)
	# dizzy eyes
	for side in [-1.0, 1.0]:
		var e := center + Vector2(side * 6.0, -2.0)
		Ink._dot_disc(img, e + Vector2(-2.5, -2.5), e + Vector2(2.5, 2.5), Color(0.12, 0.12, 0.16), 1.4, rng, 0.2)
		Ink._dot_disc(img, e + Vector2(2.5, -2.5), e + Vector2(-2.5, 2.5), Color(0.12, 0.12, 0.16), 1.4, rng, 0.2)
	return Ink.to_texture(img)


func _draw_cloud() -> ImageTexture:
	var img := Ink.new_img(120, 60)
	var rng := Ink.Rng.new(12)
	var puffs := [Vector3(30, 38, 16.0), Vector3(55, 30, 21.0), Vector3(84, 38, 15.0), Vector3(60, 42, 18.0)]
	for p in puffs:
		Ink.disc(img, Vector2(p.x, p.y), p.z, Color(1, 1, 1, 0.75), rng)
	return Ink.to_texture(img)


func _draw_heart() -> ImageTexture:
	var img := Ink.new_img(28, 26)
	var rng := Ink.Rng.new(66)
	# two lobes + triangle bottom
	Ink.disc(img, Vector2(9, 9), 7.0, Color(0.92, 0.3, 0.35), rng)
	Ink.disc(img, Vector2(19, 9), 7.0, Color(0.92, 0.3, 0.35), rng)
	var tri := PackedVector2Array([Vector2(3.5, 12), Vector2(24.5, 12), Vector2(14, 23)])
	Ink.fill_poly(img, tri, Color(0.92, 0.3, 0.35))
	return Ink.to_texture(img)
