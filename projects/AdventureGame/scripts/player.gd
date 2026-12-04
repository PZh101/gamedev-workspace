extends CharacterBody2D

@export var speed: float = 280.0
@export var jump_velocity: float = -520.0

@onready var game_manager: Node = get_node_or_null("/root/GameManager")
@onready var sprite: Sprite2D = $Sprite2D

var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity") as float
var is_dead: bool = false
var celebrating: bool = false
var invulnerable: bool = false
var bob_time: float = 0.0
var base_scale: Vector2 = Vector2.ONE
var base_sprite_y: float = 0.0
var spawn_position: Vector2 = Vector2.ZERO
var was_on_floor: bool = false
var step_timer: float = 0.0
var hit_stun: float = 0.0
var squash_tween: Tween
var blink_tween: Tween

func _ready() -> void:
	spawn_position = global_position
	if sprite:
		base_scale = sprite.scale
		base_sprite_y = sprite.position.y

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		if game_manager:
			game_manager.player_died()
			game_manager.reset_health()
		get_tree().reload_current_scene()

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if celebrating:
		velocity.x = move_toward(velocity.x, 0, 900.0 * delta)
		if not is_on_floor():
			velocity.y += gravity * delta
		move_and_slide()
		return

	if not is_on_floor():
		velocity.y += gravity * delta

	if hit_stun > 0.0:
		hit_stun -= delta
		velocity.x = move_toward(velocity.x, 0, 900.0 * delta)
		move_and_slide()
		if global_position.y > 800:
			_handle_fall()
		return

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity
		_on_jump()

	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0:
		velocity.x = direction * speed
		if sprite:
			sprite.flip_h = direction < 0
			bob_time += delta * 12
			sprite.position.y = base_sprite_y + sin(bob_time) * 2
			sprite.rotation = sin(bob_time) * 0.03
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		if sprite:
			sprite.rotation = move_toward(sprite.rotation, 0, delta * 8)
			sprite.position.y = move_toward(sprite.position.y, base_sprite_y, delta * 16)
			bob_time = 0.0

	var fall_speed := velocity.y
	move_and_slide()

	var on_floor := is_on_floor()
	if on_floor and not was_on_floor:
		_on_land(fall_speed)
	if on_floor and absf(velocity.x) > 60.0:
		step_timer += delta
		if step_timer >= 0.2:
			step_timer = 0.0
			Effects.burst(global_position + Vector2(0, 22), Color(0.85, 0.82, 0.7, 0.65), 4, 55.0, 0.3, 90.0)
	else:
		step_timer = 0.0
	was_on_floor = on_floor

	if global_position.y > 800:
		_handle_fall()

func _play_squash(stretch: Vector2, duration: float) -> void:
	if sprite == null:
		return
	if squash_tween != null and squash_tween.is_valid():
		squash_tween.kill()
	squash_tween = sprite.create_tween()
	squash_tween.tween_property(sprite, "scale", base_scale * stretch, duration * 0.35).set_ease(Tween.EASE_OUT)
	squash_tween.tween_property(sprite, "scale", base_scale, duration * 0.65).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

func _on_jump() -> void:
	_play_squash(Vector2(0.82, 1.2), 0.3)
	Effects.burst(global_position + Vector2(0, 22), Color(0.9, 0.88, 0.72, 0.8), 7, 90.0, 0.35, 140.0)

func _on_land(fall_speed: float) -> void:
	_play_squash(Vector2(1.22, 0.78), 0.28)
	Effects.burst(global_position + Vector2(0, 22), Color(0.9, 0.87, 0.72, 0.8), 8, 110.0, 0.35, 150.0)
	if fall_speed > 380.0:
		Effects.shake(3.0, 0.16)
		Effects.hit_stop(0.035, 0.15)

func bounce() -> void:
	if is_dead:
		return
	velocity.y = -400.0
	_play_squash(Vector2(0.8, 1.25), 0.32)
	Effects.burst(global_position, Color(1.0, 0.85, 0.35), 6, 130.0, 0.3, 180.0)

func take_damage(from_position: Vector2) -> void:
	if is_dead or invulnerable or celebrating:
		return
	var lethal := false
	if game_manager:
		lethal = game_manager.take_damage()
	invulnerable = true
	if lethal:
		die()
		return
	var knock_dir := signf(global_position.x - from_position.x)
	if knock_dir == 0.0:
		knock_dir = -1.0 if sprite != null and sprite.flip_h else 1.0
	velocity.x = knock_dir * 340.0
	velocity.y = -260.0
	hit_stun = 0.22
	Effects.burst(global_position, Color(1.0, 0.3, 0.28), 14, 210.0, 0.5, 250.0)
	Effects.ring(global_position, Color(1.0, 0.35, 0.3), 16.0, 1.6, 0.3)
	Effects.zoom_punch(1.05, 0.22)
	Effects.float_text(global_position, "-1", Color(1.0, 0.35, 0.35))
	Effects.flash(Color(1.0, 0.25, 0.25), 0.22, 0.2)
	Effects.shake(6.5, 0.22)
	Effects.hit_stop(0.05, 0.1)
	if sprite:
		if blink_tween != null and blink_tween.is_valid():
			blink_tween.kill()
		sprite.modulate.a = 1.0
		blink_tween = sprite.create_tween()
		blink_tween.set_loops(6)
		blink_tween.tween_property(sprite, "modulate:a", 0.25, 0.08)
		blink_tween.tween_property(sprite, "modulate:a", 1.0, 0.08)
	get_tree().create_timer(1.0).timeout.connect(_clear_invulnerable)

func _clear_invulnerable() -> void:
	invulnerable = false
	if not is_dead and sprite:
		sprite.modulate.a = 1.0

func _handle_fall() -> void:
	take_damage(global_position)
	if not is_dead:
		global_position = spawn_position
		velocity = Vector2.ZERO

func die() -> void:
	if is_dead:
		return
	is_dead = true
	invulnerable = true
	if blink_tween != null and blink_tween.is_valid():
		blink_tween.kill()
	if sprite:
		sprite.modulate.a = 1.0
	velocity = Vector2.ZERO
	Effects.burst(global_position, Color(1.0, 0.35, 0.3), 20, 280.0, 0.65, 260.0)
	Effects.ring(global_position, Color(1.0, 0.4, 0.35))
	Effects.shake(10.0, 0.35)
	Effects.flash(Color(1.0, 0.2, 0.2), 0.28, 0.3)
	Effects.hit_stop(0.08, 0.05)
	if sprite:
		var tween := sprite.create_tween()
		tween.set_parallel(true)
		tween.tween_property(sprite, "modulate:a", 0.0, 0.45)
		tween.tween_property(sprite, "scale", base_scale * Vector2(1.5, 0.25), 0.3).set_ease(Tween.EASE_OUT)
		tween.tween_property(sprite, "rotation", 1.2, 0.4)
	await get_tree().create_timer(1.0).timeout
	get_tree().change_scene_to_file("res://scenes/game_over.tscn")

func collect_coin() -> void:
	if game_manager:
		game_manager.add_coin()

func celebrate_level_clear(flag: Sprite2D = null) -> void:
	if is_dead or celebrating:
		return
	celebrating = true
	invulnerable = true
	hit_stun = 0.0
	velocity.x = 0.0
	if sprite:
		sprite.flip_h = false

	# 先等角色落地，再做摘旗演出
	var wait_frames := 0
	while not is_on_floor() and wait_frames < 180:
		await get_tree().physics_frame
		wait_frames += 1
	if is_on_floor():
		_on_land(0.0)
	await get_tree().create_timer(0.12).timeout

	_play_squash(Vector2(1.15, 0.9), 0.3)

	var carried: Sprite2D = null
	if flag != null:
		flag.visible = false
		carried = Sprite2D.new()
		carried.texture = flag.texture
		carried.offset = Vector2(22, -62)
		carried.position = Vector2(10, -20)
		carried.scale = Vector2(0.1, 0.1)
		carried.z_index = 10
		add_child(carried)
		var grab := create_tween()
		grab.tween_property(carried, "scale", Vector2(0.55, 0.55), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		grab.tween_property(carried, "rotation", deg_to_rad(-12.0), 0.28).set_trans(Tween.TRANS_SINE)
		await grab.finished
		Effects.hit_stop(0.05, 0.1)
		Effects.burst(carried.global_position, Color(1.0, 0.92, 0.5), 14, 160.0, 0.5, 140.0)
		Effects.ring(carried.global_position, Color(1.0, 0.95, 0.65), 14.0, 1.6, 0.3)

		for i in range(3):
			_play_squash(Vector2(1.08, 0.94), 0.2)
			var wave := create_tween()
			wave.tween_property(carried, "rotation", deg_to_rad(-38.0), 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			wave.tween_property(carried, "rotation", deg_to_rad(26.0), 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await wave.finished
			var tip := carried.global_position + Vector2(24, -42)
			Effects.burst(tip, Color(1.0, 0.86, 0.3), 12, 150.0, 0.5, 170.0)
			Effects.ring(tip, Color(1.0, 0.92, 0.55), 12.0, 1.4, 0.25)
			Effects.flash(Color(1.0, 0.95, 0.7), 0.08, 0.1)
			Effects.shake(2.0, 0.1)

		var settle := create_tween()
		settle.tween_property(carried, "rotation", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await settle.finished

	Effects.float_text(global_position + Vector2(0, -55), "关卡完成！", Color(1.0, 0.92, 0.4))
	Effects.burst(global_position, Color(1.0, 0.9, 0.35), 26, 260.0, 0.9, 180.0)
	Effects.ring(global_position, Color(1.0, 0.95, 0.6), 30.0, 2.4, 0.5)
	Effects.flash(Color(1.0, 0.97, 0.75), 0.3, 0.35)
	Effects.zoom_punch(1.08, 0.3)
	await get_tree().create_timer(0.7).timeout
	if game_manager:
		game_manager.level_completed()

func hit_enemy(from_position: Vector2 = Vector2.ZERO) -> void:
	take_damage(from_position)
