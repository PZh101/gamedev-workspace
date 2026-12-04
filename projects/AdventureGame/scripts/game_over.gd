extends Control

@onready var coin_label: Label = $CoinLabel
@onready var restart_button: Button = $RestartButton
@onready var menu_button: Button = $MenuButton
@onready var game_manager: Node = get_node_or_null("/root/GameManager")

func _ready() -> void:
	if coin_label and game_manager:
		coin_label.text = "本局收集金币: %d" % game_manager.coins
	restart_button.pressed.connect(_on_restart_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

func _on_restart_pressed() -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm:
		gm.reset_game()
	get_tree().change_scene_to_file("res://scenes/level_1.tscn")

func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
