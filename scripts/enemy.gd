class_name Enemy
extends Area2D
## A doodle creature. Drifts sideways with a sine bob; can be stomped.

enum Type { WOBBLE, SPIKER }

var type := Type.WOBBLE
var speed := 40.0
var dir := 1.0
var base_y := 0.0
var dead := false
var phase := 0.0

var _sprite: Sprite2D
var _frame_timer := 0.0
var _frame := 0


func setup(_type: Type, _speed: float, _dir: float) -> void:
	type = _type
	speed = _speed
	dir = _dir


func _ready() -> void:
	collision_layer = 4
	collision_mask = 2
	base_y = position.y
	phase = randf() * TAU
	var art: Node = get_node_or_null("/root/Art")
	_sprite = Sprite2D.new()
	add_child(_sprite)
	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	if type == Type.SPIKER:
		_sprite.texture = art.spike
		circ.radius = 18.0
	else:
		_sprite.texture = art.enemy_a
		circ.radius = 20.0
	shape.shape = circ
	add_child(shape)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if dead:
		return
	phase += delta
	position.x += speed * dir * delta
	if position.x < 34.0:
		position.x = 34.0
		dir = 1.0
	elif position.x > 446.0:
		position.x = 446.0
		dir = -1.0
	position.y = base_y + sin(phase * 2.2) * 8.0
	if type == Type.WOBBLE:
		_frame_timer += delta
		if _frame_timer > 0.35:
			_frame_timer = 0.0
			_frame = 1 - _frame
			var art: Node = get_node_or_null("/root/Art")
			_sprite.texture = art.enemy_a if _frame == 0 else art.enemy_b
		_sprite.scale = Vector2(1.0 + sin(phase * 4.4) * 0.06, 1.0 - sin(phase * 4.4) * 0.06)
		_sprite.rotation = sin(phase * 2.2) * 0.12


func stomp() -> void:
	## Player landed on top of us.
	dead = true
	SFX.play("stomp", -3.0, 1.2)
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 16
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = Vector2(0, -1)
	p.spread = 80.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 200.0
	p.gravity = Vector2(0, 500)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 6.0
	p.color = Color(0.7, 0.4, 0.85, 0.9)
	p.position = Vector2.ZERO
	get_parent().add_child(p)
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)
	# flatten and fade out
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector2(1.4, 0.15), 0.12)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.2)
	tw.tween_callback(queue_free)


func _on_body_entered(body: Node) -> void:
	if dead:
		return
	if body is Player:
		if body.is_stomping():
			stomp()
		else:
			body.hurt()


func off_screen_below(camera_y: float, screen_h: float) -> bool:
	return position.y > camera_y + screen_h * 0.5 + 100.0
