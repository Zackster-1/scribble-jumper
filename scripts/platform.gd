class_name Platform
extends Area2D
## A single platform. Types: normal, moving, breakable, plus optional
## spring / jetpack pickups attached on top.

enum Kind { NORMAL, MOVING, BREAKABLE }

const GRAVITY_FALL := 1400.0

var kind := Kind.NORMAL
var speed := 0.0            # horizontal speed for moving platforms
var dir := 1.0
var broken := false
var falling := false
var fall_velocity := 0.0
var has_spring := false
var has_jetpack := false
var wobble := 0.0           # cosmetic bounce when stepped on
var base_position := Vector2.ZERO

var _sprite: Sprite2D
var _pickup_node: Node2D
var _spring_sprite: Sprite2D
var _jet_sprite: Sprite2D


func setup(_kind: Kind, _speed: float, _dir: float, _has_spring: bool, _has_jetpack: bool) -> void:
	kind = _kind
	speed = _speed
	dir = _dir
	has_spring = _has_spring
	has_jetpack = _has_jetpack
	base_position = position


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	monitoring = false
	set_process(true)
	var art: Node = get_node_or_null("/root/Art")
	var tex: ImageTexture
	var cracked := false
	match kind:
		Kind.NORMAL:
			tex = art.platform_green if randf() < 0.6 else art.platform_blue
		Kind.MOVING:
			tex = art.platform_blue
		Kind.BREAKABLE:
			cracked = true
			tex = art.platform_brown_cracked if randf() < 0.5 else art.platform_brown
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.position = Vector2(0, 0)
	add_child(_sprite)

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(72, 14)
	shape.shape = rect
	shape.position = Vector2(0, -4)
	add_child(shape)

	if has_spring or has_jetpack:
		_pickup_node = Node2D.new()
		_pickup_node.position = Vector2(0, -18)
		add_child(_pickup_node)
	if has_spring:
		_spring_sprite = Sprite2D.new()
		_spring_sprite.texture = art.spring
		_spring_sprite.position = Vector2(0, -4)
		_pickup_node.add_child(_spring_sprite)
	if has_jetpack:
		_jet_sprite = Sprite2D.new()
		_jet_sprite.texture = art.jetpack
		_jet_sprite.position = Vector2(0, -6)
		_pickup_node.add_child(_jet_sprite)


func _process(delta: float) -> void:
	if kind == Kind.MOVING and not broken and not falling:
		position.x += speed * dir * delta
		if position.x < 40.0:
			position.x = 40.0
			dir = 1.0
		elif position.x > 440.0:
			position.x = 440.0
			dir = -1.0
	if falling:
		fall_velocity += GRAVITY_FALL * delta
		position.y += fall_velocity * delta

	# squash animation
	if wobble > 0.0:
		wobble = maxf(0.0, wobble - delta * 5.0)
		var s := sin(wobble * PI) * 0.18
		_sprite.scale = Vector2(1.0 + s, 1.0 - s)
		if _pickup_node:
			_pickup_node.position.y = -18.0 - s * 10.0
	else:
		_sprite.scale = Vector2.ONE
		if _pickup_node:
			_pickup_node.position.y = -18.0


func step_on() -> void:
	## Called by the player when landing on this platform.
	wobble = 1.0
	if kind == Kind.BREAKABLE and not broken:
		broken = true
		falling = true
		fall_velocity = 60.0
		SFX.play("break", -6.0)


func off_screen_below(camera_y: float, screen_h: float) -> bool:
	return position.y > camera_y + screen_h * 0.5 + 80.0
