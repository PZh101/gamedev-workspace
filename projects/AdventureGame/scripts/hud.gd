extends CanvasLayer

const MAX_HEALTH: int = 5

@onready var coin_label: Label = $CoinLabel
@onready var hint_label: Label = $HintLabel
@onready var game_manager: Node = get_node_or_null("/root/GameManager")

var last_coins: int = -1
var last_health: int = -1
var health_icons: Array[ColorRect] = []

func _ready() -> void:
	var title := Label.new()
	title.text = "生命"
	title.position = Vector2(24, 92)
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color.WHITE)
	add_child(title)
	for i in range(MAX_HEALTH):
		var icon := ColorRect.new()
		icon.position = Vector2(72 + i * 24, 94)
		icon.size = Vector2(18, 18)
		icon.color = Color(1.0, 0.25, 0.3)
		add_child(icon)
		health_icons.append(icon)

func _process(_delta: float) -> void:
	if game_manager == null:
		return
	if coin_label != null and game_manager.coins != last_coins:
		last_coins = game_manager.coins
		coin_label.text = "金币: %d" % last_coins
		coin_label.pivot_offset = coin_label.size * 0.5
		var tween := coin_label.create_tween()
		tween.tween_property(coin_label, "scale", Vector2(1.25, 1.25), 0.08).set_ease(Tween.EASE_OUT)
		tween.tween_property(coin_label, "scale", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if game_manager.health != last_health:
		last_health = game_manager.health
		_update_health()

func _update_health() -> void:
	for i in range(health_icons.size()):
		var filled := i < last_health
		health_icons[i].color = Color(1.0, 0.25, 0.3) if filled else Color(0.25, 0.25, 0.3, 0.55)
