class_name MirrorRig
extends CockpitPart
## 后视镜组：车内后视镜 + 两侧后视镜。
##
## 车内后视镜挂在风挡上沿，两侧后视镜长在车门外侧（真实位置，不再悬空）。
##
## ## 性能约定
## 副视口共享主世界（world_3d），相机位姿每帧从车辆坐标同步；
## 但**渲染降频轮询**：每 N 帧只刷新一个副视口，
## 整体世界渲染次数从 3 次/帧降到 1 次/帧。
## 镜像内容小且位于视野边缘，20Hz 左右的刷新肉眼几乎无感。

var _cameras: Array[Camera3D] = []
var _sides: Array[float] = []
var _viewports: Array[SubViewport] = []
var _center_camera: Camera3D
var _frame_idx := 0
var _mirror_interval := 3

var _camera_local := Vector3(0.94, 0.05, -0.86)
var _look_local := Vector3(0.75, -0.16, 5.0)
var _center_camera_local := Vector3(0.0, 0.355, -0.60)
var _center_look_local := Vector3(0.0, -0.06, 6.0)

func _build() -> void:
	var vp_conf: Array = ConfigManager.get_value("camera", "mirror_viewport_size", [256, 144])
	var vp_w: int = vp_conf[0]
	var vp_h: int = vp_conf[1]
	var mirror_fov: float = CockpitConfig.number("camera", "mirror_fov", 75.0)
	var mirror_near: float = CockpitConfig.number("camera", "mirror_near", 0.05)
	_camera_local = CockpitConfig.vec3(
		"camera", "mirror_camera_local_position", _camera_local
	)
	_look_local = CockpitConfig.vec3("camera", "mirror_look_local_offset", _look_local)

	var shell_mat := StandardMaterial3D.new()
	shell_mat.albedo_color = CockpitDimensions.MIRROR_SHELL_COLOR

	for side: float in [-1.0, 1.0]:
		var side_name := "Left" if side < 0.0 else "Right"
		# 真实位置：车门外侧、前门上前角
		var anchor := Vector3(
			side * CockpitDimensions.MIRROR_ANCHOR_X,
			CockpitDimensions.MIRROR_ANCHOR_Y,
			CockpitDimensions.MIRROR_ANCHOR_Z
		)

		# 镜壳
		var shell := MeshInstance3D.new()
		shell.name = "MirrorShell_" + side_name
		var shell_mesh := BoxMesh.new()
		shell_mesh.size = CockpitDimensions.MIRROR_SHELL_SIZE
		shell.mesh = shell_mesh
		shell.material_override = shell_mat
		shell.position = anchor
		shell.layers = CarDimensions.COCKPIT_RENDER_LAYER
		add_child(shell)

		# 支臂：从车身侧面（A 柱根部）伸出托住镜子，避免"悬空的镜子"
		var stalk := MeshInstance3D.new()
		stalk.name = "MirrorStalk_" + side_name
		var stalk_mesh := BoxMesh.new()
		stalk_mesh.size = CockpitDimensions.MIRROR_STALK_SIZE
		stalk.mesh = stalk_mesh
		stalk.material_override = shell_mat
		stalk.position = Vector3(
			side * CockpitDimensions.MIRROR_STALK_X,
			CockpitDimensions.MIRROR_STALK_Y,
			CockpitDimensions.MIRROR_STALK_Z
		)
		stalk.rotation.y = deg_to_rad(-side * CockpitDimensions.MIRROR_STALK_YAW)
		stalk.layers = CarDimensions.COCKPIT_RENDER_LAYER
		add_child(stalk)

		# 副视口共享主世界；相机位姿每帧从车辆坐标同步
		var vp := SubViewport.new()
		vp.name = "MirrorView_" + side_name
		vp.size = Vector2i(vp_w, vp_h)
		vp.transparent_bg = false
		vp.world_3d = get_world_3d()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		_viewports.append(vp)

		var view_cam := Camera3D.new()
		view_cam.name = "MirrorCam_" + side_name
		view_cam.fov = mirror_fov
		view_cam.near = mirror_near
		view_cam.cull_mask = (
			CarDimensions.WORLD_RENDER_LAYER | CarDimensions.BODY_RENDER_LAYER
		)
		vp.add_child(view_cam)
		view_cam.make_current()
		_cameras.append(view_cam)
		_sides.append(side)

		# 镜面玻璃：朝驾驶员一侧（+z 方向略微内倾）
		var glass := MeshInstance3D.new()
		glass.name = "MirrorGlass_" + side_name
		var glass_mesh := QuadMesh.new()
		glass_mesh.size = CockpitDimensions.MIRROR_GLASS_SIZE
		glass.mesh = glass_mesh
		var glass_mat := StandardMaterial3D.new()
		glass_mat.albedo_texture = vp.get_texture()
		glass_mat.uv1_scale = Vector3(-1.0, 1.0, 1.0)
		glass_mat.uv1_offset = Vector3(1.0, 0.0, 0.0)
		glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.material_override = glass_mat
		glass.position = anchor + Vector3(0.0, 0.0, CockpitDimensions.MIRROR_GLASS_Z)
		glass.rotation.y = deg_to_rad(-side * CockpitDimensions.MIRROR_GLASS_YAW)
		glass.layers = CarDimensions.COCKPIT_RENDER_LAYER
		add_child(glass)

	_build_center_mirror()

# ---------------------------------------------------------------- 车内后视镜
func _build_center_mirror() -> void:
	var vp_conf: Array = ConfigManager.get_value(
		"camera", "center_mirror_viewport_size", [320, 92]
	)
	_center_camera_local = CockpitConfig.vec3(
		"camera", "center_mirror_camera_local_position", _center_camera_local
	)
	_center_look_local = CockpitConfig.vec3(
		"camera", "center_look_local_offset", _center_look_local
	)

	var mount_mat := StandardMaterial3D.new()
	mount_mat.albedo_color = CockpitDimensions.CENTER_MOUNT_COLOR

	# 镜壳挂在风挡上沿（前围与车顶之间）
	var frame := MeshInstance3D.new()
	frame.name = "CenterMirrorFrame"
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = CockpitDimensions.CENTER_FRAME_SIZE
	frame.mesh = frame_mesh
	frame.material_override = mount_mat
	frame.position = CockpitDimensions.CENTER_FRAME_POS
	frame.rotation.x = deg_to_rad(CockpitDimensions.CENTER_FRAME_TILT_DEG)
	frame.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(frame)

	var stem := MeshInstance3D.new()
	stem.name = "CenterMirrorStem"
	var stem_mesh := BoxMesh.new()
	stem_mesh.size = CockpitDimensions.CENTER_STEM_SIZE
	stem.mesh = stem_mesh
	stem.material_override = mount_mat
	stem.position = CockpitDimensions.CENTER_STEM_POS
	stem.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(stem)

	var vp := SubViewport.new()
	vp.name = "CenterMirrorView"
	vp.size = Vector2i(vp_conf[0], vp_conf[1])
	vp.transparent_bg = false
	vp.world_3d = get_world_3d()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	_viewports.append(vp)

	_center_camera = Camera3D.new()
	_center_camera.name = "CenterMirrorCam"
	_center_camera.fov = CockpitConfig.number("camera", "mirror_fov", 75.0)
	_center_camera.near = CockpitConfig.number("camera", "mirror_near", 0.02)
	# 车内后视镜必须渲染**内饰层**（COCKPIT_RENDER_LAYER）：
	# 镜头上半本来看到的是车顶内皮的红漆——车漆是双面材质，
	# 而内饰（顶棚内衬、后舱盖板）都在座舱层，之前的遮罩把内饰整个排除了，
	# 于是镜面上半整条都是车身漆色。带上内饰层后，
	# 上半是顶棚内衬、中段是后窗（能看出去）、下半是后舱盖板，
	# 和真车后视镜看到的东西一致。
	_center_camera.cull_mask = (
		CarDimensions.WORLD_RENDER_LAYER
		| CarDimensions.BODY_RENDER_LAYER
		| CarDimensions.COCKPIT_RENDER_LAYER
	)
	vp.add_child(_center_camera)
	_center_camera.make_current()

	var glass := MeshInstance3D.new()
	glass.name = "CenterMirrorGlass"
	var glass_mesh := QuadMesh.new()
	glass_mesh.size = CockpitDimensions.CENTER_GLASS_SIZE
	glass.mesh = glass_mesh
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_texture = vp.get_texture()
	glass_mat.uv1_scale = Vector3(-1.0, 1.0, 1.0)
	glass_mat.uv1_offset = Vector3(1.0, 0.0, 0.0)
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.material_override = glass_mat
	glass.position = CockpitDimensions.CENTER_GLASS_POS
	glass.rotation.x = deg_to_rad(CockpitDimensions.CENTER_FRAME_TILT_DEG)
	glass.layers = CarDimensions.COCKPIT_RENDER_LAYER
	add_child(glass)

# ---------------------------------------------------------------- 每帧同步
func _process(_delta: float) -> void:
	_sync_cameras()

	# 后视镜降频轮询：每 N 帧轮到一个副视口重新渲染（整体世界渲染次数 3→1），
	# 镜像内容小且位于视野边缘，20Hz 左右的刷新肉眼几乎无感。
	#
	# 注意 N=1 也必须走这条分支：interval=1 的语义是"每帧轮一面"，
	# 三面镜子各自约 20Hz。若写成 `N > 1` 才执行，interval=1 时
	# 副视口只在创建时渲染一次就停住，后视镜画面会永远冻结。
	_frame_idx += 1
	if not _viewports.is_empty() and _frame_idx % _mirror_interval == 0:
		var vp := _viewports[(_frame_idx / _mirror_interval) % _viewports.size()]
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

## 从车辆坐标同步各镜像相机位姿
func _sync_cameras() -> void:
	if vehicle == null:
		return

	for i in range(_cameras.size()):
		var side := _sides[i]
		var local_position := Vector3(
			_camera_local.x * side,
			_camera_local.y,
			_camera_local.z
		)
		var local_target := local_position + Vector3(
			_look_local.x * side,
			_look_local.y,
			_look_local.z
		)
		var view_cam := _cameras[i]
		view_cam.global_position = vehicle.to_global(local_position)
		view_cam.look_at(vehicle.to_global(local_target), Vector3.UP)

	if _center_camera != null:
		_center_camera.global_position = vehicle.to_global(_center_camera_local)
		_center_camera.look_at(
			vehicle.to_global(_center_camera_local + _center_look_local), Vector3.UP
		)

## 设置降频间隔（帧）。1 = 每帧渲染一面。
func set_update_interval(interval: int) -> void:
	_mirror_interval = maxi(1, interval)
