extends Node

var _particle_texture: Texture2D
var _shake_tween: Tween
var _shake_base: Vector2
var _hitstop_token: int = 0

func _ready() -> void:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	_particle_texture = ImageTexture.create_from_image(image)

func _spawn(node: Node) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		scene = get_tree().root
	scene.add_child(node)

func _free_later(node: Node, delay: float) -> void:
	var timer := get_tree().create_timer(delay, true, false, true)
	timer.timeout.connect(_free_node.bind(node))

func _free_node(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()

func _make_gradient(from: Color, to: Color) -> Gradient:
	var gradient := Gradient.new()
	gradient.set_color(0, from)
	gradient.set_color(1, to)
	return gradient

func burst(pos: Vector2, color: Color, amount: int = 12, speed: float = 160.0,
		lifetime: float = 0.5, gravity: float = 220.0,
		direction: Vector2 = Vector2(0, -1), spread: float = 180.0) -> void:
	if _particle_texture == null:
		_ready()
	var particles := CPUParticles2D.new()
	particles.texture = _particle_texture
	particles.position = pos
	particles.z_index = 20
	particles.amount = amount
	particles.lifetime = lifetime
	particles.lifetime_randomness = 0.35
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = direction
	particles.spread = spread
	particles.gravity = Vector2(0, gravity)
	particles.initial_velocity_min = speed * 0.35
	particles.initial_velocity_max = speed
	particles.scale_amount_min = 0.25
	particles.scale_amount_max = 0.9
	particles.angular_velocity_min = -200.0
	particles.angular_velocity_max = 200.0
	var faded := color
	faded.a = 0.0
	particles.color_ramp = _make_gradient(color, faded)
	_spawn(particles)
	particles.emitting = true
	_free_later(particles, lifetime + 0.3)

func ring(pos: Vector2, color: Color, radius: float = 26.0,
		end_scale: float = 1.8, duration: float = 0.32) -> void:
	var points := PackedVector2Array()
	for i in range(24):
		var angle := TAU * float(i) / 24.0
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	var line := Line2D.new()
	line.points = points
	line.closed = true
	line.width = 3.0
	line.default_color = color
	line.position = pos
	line.scale = Vector2(0.25, 0.25)
	line.z_index = 21
	_spawn(line)
	var tween := line.create_tween()
	tween.set_parallel(true)
	tween.tween_property(line, "scale", Vector2(end_scale, end_scale), duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(line, "modulate:a", 0.0, duration)
	_free_later(line, duration + 0.1)

func float_text(pos: Vector2, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.position = pos - Vector2(14, 24)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	label.z_index = 30
	_spawn(label)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 38.0, 0.65).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	_free_later(label, 0.75)

func shake(strength: float = 6.0, duration: float = 0.24) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()
	else:
		_shake_base = camera.position
	_shake_tween = camera.create_tween()
	var steps := maxi(int(duration / 0.03), 2)
	for i in range(steps):
		var falloff := 1.0 - float(i) / float(steps)
		var offset := Vector2(randf_range(-strength, strength), randf_range(-strength, strength)) * falloff
		_shake_tween.tween_property(camera, "position", _shake_base + offset, 0.03)
	_shake_tween.tween_property(camera, "position", _shake_base, 0.03)

func zoom_punch(amount: float = 1.06, duration: float = 0.2) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	var base_zoom := camera.zoom
	var tween := camera.create_tween()
	tween.tween_property(camera, "zoom", base_zoom * amount, duration * 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(camera, "zoom", base_zoom, duration * 0.7).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_QUAD)

func hit_stop(duration: float = 0.06, time_scale: float = 0.06) -> void:
	_hitstop_token += 1
	var token := _hitstop_token
	Engine.time_scale = time_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	if token == _hitstop_token:
		Engine.time_scale = 1.0

func flash(color: Color = Color.WHITE, alpha: float = 0.3, duration: float = 0.25) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(color.r, color.g, color.b, alpha)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	_spawn(layer)
	var tween := rect.create_tween()
	tween.tween_property(rect, "modulate:a", 0.0, duration).set_ease(Tween.EASE_OUT)
	tween.tween_callback(layer.queue_free)
