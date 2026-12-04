extends Node

const MAX_HEALTH: int = 5

var coins: int = 0
var health: int = MAX_HEALTH
var current_level: int = 1
var total_levels: int = 5

func add_coin() -> void:
	coins += 1

func take_damage() -> bool:
	health = maxi(health - 1, 0)
	return health == 0

func reset_health() -> void:
	health = MAX_HEALTH

func player_died() -> void:
	coins = 0

func reset_game() -> void:
	coins = 0
	health = MAX_HEALTH
	current_level = 1

func level_completed() -> void:
	if current_level < total_levels:
		current_level += 1
		get_tree().change_scene_to_file("res://scenes/level_%d.tscn" % current_level)
	else:
		get_tree().change_scene_to_file("res://scenes/victory.tscn")
