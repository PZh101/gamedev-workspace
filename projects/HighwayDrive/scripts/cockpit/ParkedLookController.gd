class_name ParkedLookController
extends Node3D
## 停车环视：驻车停稳后按住右键拖动，绕车 360° 查看四周；滚轮拉近拉远。
##
## ## 状态流转
##   DRIVING ──驻车且车速≈0 + 右键按下──▶ LOOKING
##   LOOKING ──松开右键 / 松开驻车──▶ 补间回原视角 ──▶ DRIVING
##
## ## 边界
## · 只有「驻车制动拉起且车速≈0」才能进入，行驶中右键无效；
## · 环视使用独立的外部相机，不改车辆朝向、档位与驾驶输入；
## · 视角切换补间会被取消，结束后交还给原来的驾驶舱 / 追尾相机；
## · 暂停菜单打开时所在节点随场景暂停，不会响应鼠标。

const LOOK_TARGET := Vector3(0.0, 1.0, 0.0)
const BEGIN_BLEND := 0.18
const END_BLEND := 0.2

var _rig: VehicleCameraRig
var _vehicle
var _cam: Camera3D
var _active := false
var _dragging := false
var _yaw := 0.0
var _pitch := 0.26
var _distance := 7.0
var _default_pitch := 0.26
var _default_distance := 7.0
var _min_distance := 3.0
var _max_distance := 14.0
var _sensitivity := 1.0
var _zoom_enabled := true
var _tween: Tween
# 触屏环视：单指拖动绕车，双指捏合缩放；触摸索引单独记录，避免与虚拟按键抢手指
var _look_touch := -1
var _pinch_touch := -1
var _pinch_distance := 0.0
var _touch_positions := {}  # int touch_index -> Vector2

func setup(rig: VehicleCameraRig, vehicle) -> void:
	_rig = rig
	_vehicle = vehicle
	_cam = Camera3D.new()
	_cam.name = "OrbitView"
	_cam.cull_mask = CarDimensions.WORLD_RENDER_LAYER | CarDimensions.BODY_RENDER_LAYER
	_cam.near = CockpitConfig.number("camera", "near", 0.2)
	_cam.far = CockpitConfig.number("camera", "far", 3000.0)
	add_child(_cam)
	apply_settings()
	if _vehicle != null:
		_vehicle.parking_changed.connect(_on_parking_changed)
	DrivingSettings.changed.connect(_on_driving_settings_changed)

func is_active() -> bool:
	return _active

func apply_settings() -> void:
	_sensitivity = clampf(float(ConfigManager.get_value("camera", "look_sensitivity", 1.0)), 0.1, 4.0)
	_zoom_enabled = bool(ConfigManager.get_value("camera", "look_zoom", true))
	_min_distance = maxf(float(ConfigManager.get_value("camera", "look_zoom_min", 3.0)), 1.0)
	_max_distance = maxf(float(ConfigManager.get_value("camera", "look_zoom_max", 14.0)),
		_min_distance + 0.5)
	_default_distance = clampf(float(ConfigManager.get_value("camera", "look_distance", 7.0)),
		_min_distance, _max_distance)
	_default_pitch = deg_to_rad(float(ConfigManager.get_value("camera", "look_pitch_deg", 15.0)))
	_distance = clampf(_distance, _min_distance, _max_distance)
	if _cam != null:
		_cam.fov = float(ConfigManager.get_value("camera", "fov", 78.0))

func _on_driving_settings_changed(section: String) -> void:
	if section == "camera" or section == "view" or section == "all" or section == "reset":
		apply_settings()

func _on_parking_changed(active: bool) -> void:
	if not active and _active:
		_end()

# ---------------------------------------------------------------- 输入

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
		return
	if event is InputEventScreenDrag:
		_handle_screen_drag(event)
		return
	# 手机上触摸已被显式处理，忽略引擎模拟出来的鼠标，避免同一手势转两次
	if OS.has_feature("mobile"):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if _can_look():
					_begin()
			elif _active:
				_end()
			return
		if _active and _zoom_enabled and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_zoom(1.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(-1.0)
	elif event is InputEventMouseMotion and _active and _dragging:
		var motion := event as InputEventMouseMotion
		_yaw = fposmod(_yaw - motion.relative.x * 0.007 * _sensitivity, TAU)
		_pitch = clampf(_pitch + motion.relative.y * 0.005 * _sensitivity, -0.1, 1.25)
		_apply_orbit_now()

func _can_look() -> bool:
	return _vehicle != null and _vehicle.is_parked() and absf(_vehicle.get_speed()) <= 0.35


# ---------------------------------------------------------------- 触屏

func _handle_screen_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_touch_positions[touch.index] = touch.position
		if _look_touch == -1:
			if not _can_look() or not _is_look_point(touch.position):
				return
			_look_touch = touch.index
			if _active:
				_dragging = true
			else:
				_begin()
		elif _pinch_touch == -1 and _zoom_enabled and _look_touch != touch.index:
			_pinch_touch = touch.index
			_pinch_distance = _touch_positions[_look_touch].distance_to(touch.position)
	else:
		_touch_positions.erase(touch.index)
		if touch.index == _look_touch:
			_look_touch = -1
			if _active:
				_end()
		elif touch.index == _pinch_touch:
			_pinch_touch = -1
			_pinch_distance = 0.0


func _handle_screen_drag(drag: InputEventScreenDrag) -> void:
	_touch_positions[drag.index] = drag.position
	if drag.index == _look_touch and _active and _dragging and _pinch_touch == -1:
		_yaw = fposmod(_yaw - drag.relative.x * 0.007 * _sensitivity, TAU)
		_pitch = clampf(_pitch + drag.relative.y * 0.005 * _sensitivity, -0.1, 1.25)
		_apply_orbit_now()
	if (_pinch_touch != -1 and _zoom_enabled
			and (drag.index == _look_touch or drag.index == _pinch_touch)):
		var a: Vector2 = _touch_positions.get(_look_touch, Vector2.ZERO)
		var b: Vector2 = _touch_positions.get(_pinch_touch, Vector2.ZERO)
		var distance := a.distance_to(b)
		if _pinch_distance > 0.0:
			_distance = clampf(_distance - (distance - _pinch_distance) * 0.02,
				_min_distance, _max_distance)
			_apply_orbit_now()
		_pinch_distance = distance


## 画面中上部空白区：避开左下转向、右下踏板与右侧功能键。
func _is_look_point(point: Vector2) -> bool:
	if TouchControls.point_over_button(point):
		return false
	var view := get_viewport().get_visible_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return false
	return (point.x > view.x * 0.12 and point.x < view.x * 0.88
		and point.y > view.y * 0.08 and point.y < view.y * 0.72)

func _zoom(direction: float) -> void:
	_distance = clampf(_distance - direction * 0.8, _min_distance, _max_distance)
	_apply_orbit_now()

# ---------------------------------------------------------------- 状态切换

func _begin() -> void:
	if _active:
		return
	_active = true
	_dragging = true
	_yaw = 0.0
	_pitch = _default_pitch
	_distance = _default_distance
	_rig.cancel_blend()
	var base := _rig.get_base_camera()
	var from := base.transform
	_cam.transform = from
	_cam.make_current()
	_kill_tween()
	var to := _orbit_xform()
	_tween = create_tween()
	_tween.tween_method(func(t: float) -> void:
		_cam.transform = Transform3D(from.basis.slerp(to.basis, t), from.origin.lerp(to.origin, t)),
		0.0, 1.0, BEGIN_BLEND).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _end() -> void:
	_look_touch = -1
	_pinch_touch = -1
	_pinch_distance = 0.0
	_touch_positions.clear()
	if not _active:
		return
	_active = false
	_dragging = false
	_kill_tween()
	var base := _rig.get_base_camera()
	var to := base.transform
	var from := _cam.transform
	_tween = create_tween()
	_tween.tween_method(func(t: float) -> void:
		_cam.transform = Transform3D(from.basis.slerp(to.basis, t), from.origin.lerp(to.origin, t)),
		0.0, 1.0, END_BLEND).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.finished.connect(func() -> void: base.make_current())

func _apply_orbit_now() -> void:
	_kill_tween()
	_cam.transform = _orbit_xform()

func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

func _orbit_xform() -> Transform3D:
	var cp := cos(_pitch)
	var offset := Vector3(
		sin(_yaw) * _distance * cp,
		sin(_pitch) * _distance,
		cos(_yaw) * _distance * cp)
	var pos := LOOK_TARGET + offset
	return Transform3D(Basis.looking_at(LOOK_TARGET - pos, Vector3.UP), pos)
