extends CharacterBody2D

@export var speed: float = 60.0
@export var patrol_distance: float = 80.0

var start_x: float
var direction: int = 1
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity") as float
var bob_time: float = 0.0
var is_defeated: bool = false
var base_scale: Vector2 = Vector2.ONE
var base_sprite_y: float = 0.0

@onready var detection_zone: Area2D = $DetectionZone
@onready var sprite: Sprite2D = $Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D

func _ready() -> void:
	start_x = global_position.x
	if sprite:
		base_scale = sprite.scale
		base_sprite_y = sprite.position.y
		sprite.flip_h = direction < 0
	if detection_zone:
		detection_zone.body_entered.connect(_on_detection_zone_body_entered)

func _physics_process(delta: float) -> void:
	if is_defeated:
		return
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = speed * direction
	if global_position.x > start_x + patrol_distance:
		direction = -1
	elif global_position.x < start_x - patrol_distance:
		direction = 1
	move_and_slide()

	if sprite:
		bob_time += delta * 4.0
		sprite.flip_h = direction < 0
		sprite.position.y = base_sprite_y + sin(bob_time) * 1.5
		sprite.rotation = sin(bob_time) * 0.04

func _on_detection_zone_body_entered(body: Node2D) -> void:
	if is_defeated or not body.has_method("hit_enemy"):
		return
	if body.global_position.y < global_position.y - 8:
		_defeat(body)
	else:
		Effects.burst(global_position, Color(1.0, 0.35, 0.3), 10, 150.0, 0.35)
		Effects.ring(global_position, Color(1.0, 0.4, 0.32), 16.0, 1.5, 0.25)
		if body.has_method("take_damage"):
			body.take_damage(global_position)
		else:
			body.hit_enemy(global_position)

func _defeat(body: Node2D) -> void:
	is_defeated = true
	set_physics_process(false)
	detection_zone.monitoring = false
	body_shape.set_deferred("disabled", true)
	if body.has_method("bounce"):
		body.bounce()
	var contact := Vector2(body.global_position.x, global_position.y - 20)
	Effects.burst(contact, Color(1.0, 1.0, 0.85), 12, 220.0, 0.35, 120.0)
	Effects.ring(contact, Color(1.0, 0.95, 0.7), 14.0, 1.8, 0.24)
	Effects.burst(global_position, Color(1.0, 0.82, 0.32), 16, 220.0, 0.55, 260.0, Vector2(0, -1), 150.0)
	Effects.ring(global_position, Color(1.0, 0.85, 0.4), 22.0, 1.5, 0.28)
	Effects.flash(Color.WHITE, 0.16, 0.12)
	Effects.zoom_punch(1.07, 0.18)
	Effects.shake(7.0, 0.2)
	Effects.hit_stop(0.07, 0.05)
	if sprite:
		var tween := sprite.create_tween()
		tween.set_parallel(true)
		tween.tween_property(sprite, "scale", base_scale * Vector2(1.5, 0.25), 0.15).set_ease(Tween.EASE_OUT)
		tween.tween_property(sprite, "modulate:a", 0.0, 0.25)
	get_tree().create_timer(0.3).timeout.connect(queue_free)
