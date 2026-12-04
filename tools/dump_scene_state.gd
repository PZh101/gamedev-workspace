extends SceneTree
## 场景树状态快照工具 —— 用「结构化状态」代替「像素比对」做确定性回归。
##
## 背景
## ----
## 外环绕截图（--exterior-shot）两次独立运行不一致，根因已定位为
## VehicleController._move() 里的 pitch 指数平滑器按「物理帧数」积分
## （_pitch = lerpf(_pitch, target_pitch, 1.0 - exp(-8.0 * delta))），
## 而 Main._capture_exterior_shots() 用墙钟 create_timer(0.8) 等待，
## 导致已执行物理帧数每次运行都不同 → 车体微转 ~4e-7 rad
## → 车身各部件位移 ~0.4 微米 → 被 MSAA(4x) 放大成上百个边缘差异像素。
##
## 因此「逐像素一致」在**不固定帧步长**时不是可用的回归判据：
##   · 抖动源（pitch 收敛残差）无法在不修改生产代码的前提下消除；
##   · AA 采样顺序本身跨机器/驱动/引擎版本不保证一致；
##   · 上游任何一次解析错误导致整车没生成时，两次运行反而会「完全一致」，
##     给出全绿假象（实测差异像素会从几百飙到 379907）。
##
## 注意（与 README「像素级判定的确定性基线」互补，不冲突）：
##   · 像素判据**固定帧步长后是成立的** —— verify_cockpit.py --fixed-fps 60
##     下物理积分完全确定，同一份代码两次截图逐字节一致（md5 相同），
##     判据可以直接要求 0.00；
##   · 但像素判据答不出「**是哪一处**变了」，而结构化快照能精确点名节点与属性。
##     所以：重构类改动以结构化快照为主判据，画面层面的逐字节一致性由像素判据负责。
##
## 本工具的做法
## ------------
## 遍历场景树，把每个节点的
##   · 相对路径、节点类型
##   · global_transform（定点 9 位小数）
##   · 网格顶点/索引哈希、表面材质关键属性、material_override
##   · MultiMesh 实例数量与实例变换哈希
##   · 相机参数、光源参数、SubViewport 参数
##   · 车辆控制器的 pitch/yaw/speed/dist/steer
## 全部写进一份纯文本快照。
##
## 判定规则（见 tools/compare_scene_state.py）：
##   · 非车辆子树（世界/道路/地形/景观/材质/网格）→ 要求逐字节一致；
##   · 车辆子树 → pitch 用 |Δpitch| 容差单独判定（容差是给「车辆行为真实漂移」
##     留的闸，不是用来吸收噪声的；快照时机确定 → 实测 Δpitch 通常为 0）；
##   · 车辆子树里若整车没生成（CarBody 缺失）→ 直接判 FAIL，不给假绿灯。
##
## 关于「快照时机」
## ----------------
## 本工具在「世界生成完成那一帧」取快照，这个时机是**确定的**：
## LoadingLayer 被移除（Main._close_loading_page() 只在 await _road.generate()
## 之后调用）→ 物理帧数固定 → 同一份代码两次运行的 pitch 通常**完全相同**
## （实测 Δpitch = 0），而不是像外环绕截图那样有 ~4e-7 的抖动。
##
## 这正是本工具比像素比对强的地方：像素比对要跟「墙钟等待 + 帧数依赖积分器」
## 的噪声搏斗，本工具把那个噪声源整个绕开了。
## Δpitch 容差因此不是为「噪声」设的，而是给「车辆行为真的轻微漂移了」
## 留的一道闸 —— 例如把 pitch 收敛速率从 exp(-8.0*dt) 改成 exp(-6.0*dt)，
## 实测 Δpitch = 4.07e-3 rad，超出容差，工具立刻 FAIL。
##
## 用法
## ----
##   Godot_v4.2.2-stable_win64_console.exe \
##       --path projects/HighwayDrive \
##       --headless \
##       --script <绝对路径>/tools/dump_scene_state.gd \
##       -- --level 0 --out <绝对路径>/dump_A.txt
##
##   参数（均为 -- 之后的用户参数）：
##     --level N   用 config/game_config.json 的第 N 个关卡（默认 0）
##     --out PATH  快照输出路径（绝对路径）
##
## 退出码：0 = 快照已写出；非 0 = 出错。

const MAIN_SCENE := "res://scenes/Main.tscn"
const LEVELS_SECTION := "levels"

## 车辆子树的根路径。车辆子树内已知存在 pitch 抖动，判定时单独处理。
const VEHICLE_ROOT := "Main/Vehicle"

## 快照里定点输出的小数位。
const FIXED_DECIMALS := 9

## 整车根节点名。缺了它说明车根本没生成 —— 必须判 FAIL。
const CAR_BODY_NAME := "CarBody"

## 等待上限（物理帧）。超过说明场景没走到预期状态，直接失败退出。
const _timeout_frames := 600

var _out_path := ""
var _level_index := 0
var _dump_done := false
## 关卡覆盖是否已套用。必须在 autoload 的 _ready() 之后做。
var _overrides_applied := false
## 主场景是否已切入。
var _scene_entered := false


func _initialize() -> void:
	_parse_args()
	# 注意：autoload 的 _ready() 在 SceneTree._initialize() 之后才跑，
	# 这里 ConfigManager 还没读配置文件，关卡覆盖也不能在这里套用。
	# 一切延到 _process 里做。


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		var a := str(args[i])
		if a == "--level" and i + 1 < args.size():
			_level_index = int(args[i + 1])
		elif a == "--out" and i + 1 < args.size():
			_out_path = str(args[i + 1])
	if _out_path.is_empty():
		push_error("dump_scene_state: 缺少 --out 参数")
		quit(2)


## 把选定关卡的 overrides 合并进 ConfigManager。
## 与玩家路径等价：MainMenu._on_level_selected() 调 LevelManager.start_level(level)，
## 再由 Main._enter_tree() 调 LevelManager.apply_to(ConfigManager)。
func _apply_level_overrides() -> bool:
	var config_manager := root.get_node_or_null("ConfigManager")
	var level_manager := root.get_node_or_null("LevelManager")
	if config_manager == null or level_manager == null:
		return false
	var levels: Array = config_manager.get_section(LEVELS_SECTION, [])
	if levels.is_empty():
		# ConfigManager._ready() 还没跑（配置文件没读到），下一帧再试。
		return false
	var idx := clampi(_level_index, 0, levels.size() - 1)
	var level: Dictionary = levels[idx]
	level_manager.start_level(level)
	level_manager.apply_to(config_manager)
	return true


func _process(_delta: float) -> bool:
	if _dump_done:
		return true
	# 第一步：等 autoload 就绪，套用关卡覆盖，再切主场景。
	# 顺序很重要 —— Main._enter_tree() 会调 LevelManager.apply_to(ConfigManager)，
	# 覆盖必须在那之前生效，否则会读到未覆盖的默认 seed。
	if not _scene_entered:
		if not _overrides_applied:
			_overrides_applied = _apply_level_overrides()
			if not _overrides_applied:
				return false
		change_scene_to_file(MAIN_SCENE)
		_scene_entered = true
		return false
	# 第二步：等主场景生成完毕后再快照。Main._ready() 里 await _road.generate()，
	# 之后才 _vehicle.initialize(_road)。整车由 CockpitCamera 延迟一帧构建。
	var main := current_scene
	if main == null or not main.is_inside_tree():
		return false
	if main.name != "Main":
		return false
	if Engine.get_physics_frames() > _timeout_frames:
		push_error("dump_scene_state: 等待超时，主场景未就绪（当前场景=%s）。" % (
			main.name if main != null else "<null>"))
		quit(4)
		return false
	var vehicle := main.get_node_or_null("Vehicle")
	if vehicle == null:
		return false
	# 整车由 CockpitCamera.call_deferred("_build_cockpit") 构建，晚一帧。
	if vehicle.get_node_or_null(CAR_BODY_NAME) == null:
		# 整车缺失 = 上游有解析错误，车根本没生成。
		# 这时不能无限等下去，也不能给「全绿」假象 —— 直接失败退出。
		if Engine.get_physics_frames() > _timeout_frames:
			push_error("dump_scene_state: 等待超时，整车未生成（%s/%s 缺失）。" % [
				VEHICLE_ROOT, CAR_BODY_NAME])
			quit(4)
		return false
	# 世界生成完毕的判据：
	#   · RoadSystem 下挂出了部件节点，且 RoadSurface 已铺好路面网格；
	#   · LoadingLayer 被移除 —— Main._close_loading_page() 只在
	#     await _road.generate() 之后才调用，是生成收尾的可靠信号。
	var road := main.get_node_or_null("RoadSystem")
	if road == null:
		return false
	var surface := road.get_node_or_null("RoadSurface")
	if surface == null or surface.get_child_count() == 0:
		return false
	if main.get_node_or_null("LoadingLayer") != null:
		return false
	# 再多等几帧，让物理积分与延迟构建全部落定。
	if Engine.get_physics_frames() < 3:
		return false
	_dump_done = true
	_write_dump(main)
	quit(0)
	return true


func _write_dump(main: Node) -> void:
	var abs_path := _out_path
	if not abs_path.is_absolute_path():
		abs_path = ProjectSettings.globalize_path(_out_path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		push_error("dump_scene_state: 无法写入 %s（错误 %d）" % [abs_path, FileAccess.get_open_error()])
		quit(3)
		return
	f.store_line("# highwaydrive scene state dump")
	f.store_line("# level_index=%d" % _level_index)
	f.store_line("# vehicle_root=%s" % VEHICLE_ROOT)
	f.store_line("# decimals=%d" % FIXED_DECIMALS)
	f.store_line("#")
	_walk(main, main, f)
	f.store_line("END")
	f.close()
	print("dump_scene_state: 已写出 %s" % abs_path)


func _walk(node: Node, root: Node, f: FileAccess) -> void:
	var rel := str(root.get_path_to(node))
	f.store_line("NODE %s | %s" % [rel, node.get_class()])
	if node is Node3D:
		f.store_line("  XFORM %s" % _fmt_xform((node as Node3D).global_transform))
	if node is MeshInstance3D:
		f.store_line("  MESH %s" % _fmt_mesh(node as MeshInstance3D))
	elif node is MultiMeshInstance3D:
		f.store_line("  MMESH %s" % _fmt_multimesh(node as MultiMeshInstance3D))
	elif node is Camera3D:
		f.store_line("  CAM %s" % _fmt_camera(node as Camera3D))
	elif node is Light3D:
		f.store_line("  LIGHT %s" % _fmt_light(node as Light3D))
	elif node is SubViewport:
		f.store_line("  SUBVP %s" % _fmt_subviewport(node as SubViewport))
	# 车辆控制器状态单独一行，便于单独判 pitch 抖动。
	if node.get("_pitch") != null:
		f.store_line("  VEH pitch=%.12f yaw=%.12f speed=%.12f dist=%.12f steer=%.12f" % [
			float(node.get("_pitch")), float(node.get("_yaw")),
			float(node.get("_speed")), float(node.get("_distance")),
			float(node.get("_steer_angle"))])
	for child in node.get_children():
		_walk(child, root, f)


func _fmt_v3(v: Vector3) -> String:
	return "%.*f|%.*f|%.*f" % [FIXED_DECIMALS, v.x, FIXED_DECIMALS, v.y, FIXED_DECIMALS, v.z]


## 取 surface_get_arrays 里的第 slot 项，缺失或非数组一律返回空数组。
## 图元网格（BoxMesh 等）很多 slot 是 null，直接赋值会报
## "Trying to assign value of type 'Nil' to a variable of type 'Array'"。
func _arr_at(arrays: Array, slot: int) -> Array:
	if arrays.size() <= slot:
		return []
	var v: Variant = arrays[slot]
	if v == null:
		return []
	if v is Array:
		return v
	if v is PackedVector3Array or v is PackedVector2Array or v is PackedInt32Array:
		return Array(v)
	return []


func _fmt_xform(t: Transform3D) -> String:
	var b := t.basis
	return "O=%s X=%s Y=%s Z=%s S=%.9f" % [
		_fmt_v3(t.origin), _fmt_v3(b.x), _fmt_v3(b.y), _fmt_v3(b.z), t.basis.get_scale().x]


func _fmt_mesh(mi: MeshInstance3D) -> String:
	var mesh := mi.mesh
	if mesh == null:
		return "res=<null> surfaces=0"
	var parts := ["res=%s" % mesh.resource_path, "surfaces=%d" % mesh.get_surface_count()]
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		if arrays == null:
			parts.append("s%d=<null>" % i)
			continue
		# 注意：BoxMesh / CylinderMesh 这类图元返回的数组里
		# ARRAY_NORMAL / ARRAY_TEX_UV / ARRAY_INDEX 可能是 null。
		# 必须逐项判空后再取，否则类型化赋值会报错并中断整行输出。
		var verts := _arr_at(arrays, Mesh.ARRAY_VERTEX)
		var norms := _arr_at(arrays, Mesh.ARRAY_NORMAL)
		var uvs := _arr_at(arrays, Mesh.ARRAY_TEX_UV)
		var idxs := _arr_at(arrays, Mesh.ARRAY_INDEX)
		parts.append("s%d v=%d/%d n=%d/%d uv=%d/%d i=%d/%d" % [
			i,
			verts.size(), hash(verts),
			norms.size(), hash(norms),
			uvs.size(), hash(uvs),
			idxs.size(), hash(idxs)])
		parts.append("s%d mat=%s" % [i, _fmt_material(mesh.surface_get_material(i))])
	# material_override 单独记一份：车身换漆面只改这里。
	parts.append("override=%s" % _fmt_material(mi.material_override))
	return " ".join(parts)


func _fmt_multimesh(mmi: MultiMeshInstance3D) -> String:
	var mm := mmi.multimesh
	if mm == null:
		return "inst=0"
	# MultiMesh 没有 instance_transforms 属性（那是 MultiMeshInstance3D 的）。
	# 实例变换要逐个用 get_instance_transform() 取，汇总成一个哈希 ——
	# 植被/散布物的位置全靠它，位置变了必须能被发现。
	var xforms: Array = []
	for i in mm.instance_count:
		xforms.append(mm.get_instance_transform(i))
	var mesh_desc := "<null>"
	if mm.mesh != null:
		mesh_desc = "srf=%d" % mm.mesh.get_surface_count()
	return "inst=%d visible=%d xform=%d %s" % [
		mm.instance_count, mm.visible_instance_count, hash(xforms), mesh_desc]


func _fmt_material(mat: Material) -> String:
	if mat == null:
		return "<null>"
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		return "std a=%.6f/%.6f/%.6f/%.6f r=%.6f m=%.6f t=%d cull=%d shade=%d" % [
			m.albedo_color.r, m.albedo_color.g, m.albedo_color.b, m.albedo_color.a,
			m.roughness, m.metallic, int(m.transparency),
			int(m.cull_mode), int(m.shading_mode)]
	return mat.get_class()


func _fmt_camera(cam: Camera3D) -> String:
	return "fov=%.6f near=%.6f far=%.6f mask=%d" % [
		cam.fov, cam.near, cam.far, cam.cull_mask]


func _fmt_light(l: Light3D) -> String:
	return "energy=%.6f rot=%s color=%.6f/%.6f/%.6f shadow=%d" % [
		l.light_energy, _fmt_v3(l.global_rotation),
		l.light_color.r, l.light_color.g, l.light_color.b, int(l.shadow_enabled)]


func _fmt_subviewport(vp: SubViewport) -> String:
	return "size=%dx%d mode=%d" % [
		vp.size.x, vp.size.y, int(vp.render_target_update_mode)]
