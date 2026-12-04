extends Area2D

@onready var sprite: Sprite2D = $Sprite2D

var base_scale: Vector2 = Vector2.ONE
var anim_time: float = 0.0
var collected: bool = false

func _ready() -> void:
	if sprite:
		base_scale = sprite.scale
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	if collected or sprite == null:
		return
	anim_time += delta
	sprite.position.y = sin(anim_time * 3.0) * 3.0
	sprite.rotation = sin(anim_time * 2.0) * 0.09
	sprite.scale.x = base_scale.x * (0.82 + 0.18 * absf(sin(anim_time * 4.0)))

func _on_body_entered(body: Node2D) -> void:
	if collected or not body.has_method("collect_coin"):
		return
	collected = true
	monitoring = false
	body.collect_coin()
	Effects.burst(global_position, Color(1.0, 0.85, 0.25), 14, 190.0, 0.5, 200.0)
	Effects.ring(global_position, Color(1.0, 0.88, 0.35), 20.0, 1.7, 0.3)
	Effects.float_text(global_position, "+1", Color(1.0, 0.92, 0.45))
	Effects.hit_stop(0.03, 0.12)
	var tween := sprite.create_tween()
	tween.set_parallel(true)
	tween.tween_property(sprite, "scale", base_scale * 1.8, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "modulate:a", 0.0, 0.2)
	tween.tween_property(sprite, "rotation", sprite.rotation + 0.9, 0.2)
	get_tree().create_timer(0.25).timeout.connect(queue_free)
