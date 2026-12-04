extends Area2D

@onready var game_manager: Node = get_node_or_null("/root/GameManager")

var triggered: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if triggered or not body.has_method("collect_coin"):
		return
	triggered = true
	monitoring = false
	var flag := get_parent().get_node_or_null("GoalFlag") as Sprite2D
	Effects.burst(global_position, Color(1.0, 0.9, 0.3), 20, 240.0, 0.7, 170.0)
	Effects.ring(global_position, Color(1.0, 0.95, 0.6), 26.0, 1.8, 0.35)
	Effects.shake(2.0, 0.15)
	if body.has_method("celebrate_level_clear"):
		body.celebrate_level_clear(flag)
	else:
		Effects.flash(Color.WHITE, 0.35, 0.35)
		get_tree().create_timer(0.35).timeout.connect(_complete)

func _complete() -> void:
	if game_manager:
		game_manager.level_completed()
