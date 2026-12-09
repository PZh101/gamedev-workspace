class_name VehicleCameraRig
extends Node3D
## 双视角相机架：驾驶舱视角 ↔ 追尾全景视角，C 键（camera_switch）切换。
##
## ## 坐标约定（重要）
## rig 挂在 CockpitCamera 节点下，CockpitCamera 又挂在车辆根节点下，
## 因此 rig 里的位置/朝向全部是**车体本地坐标**。相机作为车辆的子节点
## 自动继承车辆的位移、转向与俯仰——转弯时整车视野完整。
## 判断注视方向一律用本地坐标的 Basis.looking_at，**不要**用
## look_at / look_at_from_position（它们的参数是世界坐标，车在
## 闭环路的圆周上（数千公里坐标），传本地坐标会把相机甩到世界原点）。
##
## ## 两台相机
##   cockpit  驾驶位眼点（原 CockpitCamera 的机位），渲染 座舱+世界层；
##   chase    车后上方追尾位，只渲染世界层（方向盘/仪表台不可见），
##            看到的是完整车身外观。
##
## ## 过渡
## 切换时追尾相机从驾驶位眼点平滑滑到追尾位（位置 lerp + 朝向 slerp，
## 时长可配），切回时反向滑回眼点、结束后才把当前相机交还驾驶舱相机，
## 因为两者终点变换重合，交接无跳变。过渡中再按不叠加。

signal camera_changed(is_chase: bool)

var _cockpit_cam: Camera3D
var _chase_cam: Camera3D
var _eye := CarDimensions.EYE_POS
var _chase_offset := Vector3(0.0, 2.8, 5.5)
var _look_height := 1.0
var _blend := 0.3
var _is_chase := false
var _blend_tween: Tween
var _parked_look: ParkedLookController

## 建两台相机并默认进驾驶舱视角（可在设置里改成默认追尾视角）
func _ready() -> void:
	_eye = CockpitConfig.vec3("cockpit", "driver_eye_position", CarDimensions.EYE_POS)
	_chase_offset = CockpitConfig.vec3("camera", "chase_offset", Vector3(0.0, 2.8, 5.5))
	_look_height = float(ConfigManager.get_value("camera", "chase_look_height", 1.0))
	_blend = float(ConfigManager.get_value("camera", "switch_blend", 0.3))
	var fov := float(ConfigManager.get_value("camera", "fov", 78.0))

	_cockpit_cam = Camera3D.new()
	_cockpit_cam.name = "CockpitView"
	_cockpit_cam.position = _eye
	_cockpit_cam.fov = fov
	_cockpit_cam.cull_mask = CarDimensions.WORLD_RENDER_LAYER | CarDimensions.COCKPIT_RENDER_LAYER
	_cockpit_cam.near = CockpitConfig.number("camera", "near", 0.2)
	_cockpit_cam.far = CockpitConfig.number("camera", "far", 3000.0)
	add_child(_cockpit_cam)

	_chase_cam = Camera3D.new()
	_chase_cam.name = "ChaseView"
	_chase_cam.transform = _cockpit_xform()  # 过渡起点与驾驶位重合
	_chase_cam.fov = fov
	_chase_cam.cull_mask = CarDimensions.WORLD_RENDER_LAYER | CarDimensions.BODY_RENDER_LAYER
	_chase_cam.near = _cockpit_cam.near
	_chase_cam.far = _cockpit_cam.far
	add_child(_chase_cam)

	if bool(ConfigManager.get_value("camera", "default_chase", false)):
		_is_chase = true
		_chase_cam.transform = _chase_xform()
		_chase_cam.make_current()
	else:
		_cockpit_cam.make_current()

	# 停车环视：独立的外部环绕相机，驻车停稳后右键拖动查看四周
	_parked_look = ParkedLookController.new()
	_parked_look.name = "ParkedLook"
	add_child(_parked_look)
	_parked_look.setup(self, get_parent().get_parent())

	DrivingSettings.changed.connect(_on_driving_settings_changed)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_switch"):
		toggle_view()

func _on_driving_settings_changed(section: String) -> void:
	if section == "camera" or section == "view" or section == "all" or section == "reset":
		apply_settings()

## 设置页改视角参数：FOV 与追尾机位即时刷新
func apply_settings() -> void:
	var fov := float(ConfigManager.get_value("camera", "fov", 78.0))
	_cockpit_cam.fov = fov
	_chase_cam.fov = fov
	_chase_offset = CockpitConfig.vec3("camera", "chase_offset", Vector3(0.0, 2.8, 5.5))
	_look_height = float(ConfigManager.get_value("camera", "chase_look_height", 1.0))
	if _is_chase and not _is_blending():
		_chase_cam.transform = _chase_xform()
	if _parked_look != null:
		_parked_look.apply_settings()

func _is_blending() -> bool:
	return _blend_tween != null and _blend_tween.is_valid()

## 停车环视接管前先停掉视角切换补间，避免结束后把驾驶舱相机抢回来
func cancel_blend() -> void:
	if _is_blending():
		_blend_tween.kill()

## 当前基础视角相机（停车环视结束后交还给它）
func get_base_camera() -> Camera3D:
	return _chase_cam if _is_chase else _cockpit_cam

## 在两个视角间往复切换（过渡中再按会先杀掉旧补间再改向）
func toggle_view() -> void:
	if _parked_look != null and _parked_look.is_active():
		return
	_is_chase = not _is_chase
	if _blend_tween != null and _blend_tween.is_valid():
		_blend_tween.kill()

	var to := _chase_xform() if _is_chase else _cockpit_xform()
	var from := _chase_cam.transform
	# 先让追尾相机接管画面：从驾驶位滑出（去程）或从追尾位滑回（回程），
	# 终点与驾驶舱相机重合，回到驾驶舱后交接不跳变
	_chase_cam.make_current()
	_blend_tween = create_tween()
	_blend_tween.tween_method(
		func(t: float) -> void:
			_chase_cam.transform = Transform3D(
				from.basis.slerp(to.basis, t),
				from.origin.lerp(to.origin, t)),
		0.0, 1.0, _blend).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if not _is_chase:
		_blend_tween.finished.connect(_cockpit_cam.make_current)
	camera_changed.emit(_is_chase)

## 驾驶舱相机变换（本地）：眼点、无本地旋转（朝向由父节点统一给）
func _cockpit_xform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, _eye)

## 追尾相机变换（本地）：车后上方，注视车身前方路面
func _chase_xform() -> Transform3D:
	# 本地注视点：车前方 8m、高度 look_height —— 画面压向路面而非平视远方
	var look := Vector3(0.0, _look_height, -8.0)
	return Transform3D(Basis.looking_at(look - _chase_offset, Vector3.UP), _chase_offset)

## 当前是否为追尾全景视角
func is_chase_view() -> bool:
	return _is_chase
