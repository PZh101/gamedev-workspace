class_name WheelEffects
extends Node3D
## 轮下特效：按地表状态（干/湿/雪）在四个轮位喷水雾或雪雾。
##
## ## 为什么是独立组件
## 表现层只监听 VehicleController 的 surface_changed / speed_changed 信号，
## 不做任何地表判定、不读物理量——逻辑与表现严格解耦（AGENTS.md 第 1.3 条）。
## 换粒子造型、调发射率只看这个文件；地表判定改了也不用碰它。
##
## ## 为什么用 GPUParticles3D + ParticleProcessMaterial
## 引擎自带的粒子系统（AGENTS.md 第 3.3 条"引擎优先"），一次 draw call
## 出全部粒子；CPU 侧只在状态切换时改发射量，不逐帧算粒子。
##
## ## 组件自己创建子节点
## 不给父节点 add_child，规避 Godot "Parent node is busy setting up children"。

## 轮位（车体坐标）：前轴/后轴 × 左/右轮距，贴地
const WHEEL_OFFSETS := [
	Vector3(-0.76, -0.92, -1.30),
	Vector3(0.76, -0.92, -1.30),
	Vector3(-0.76, -0.92, 1.60),
	Vector3(0.76, -0.92, 1.60),
]

## 每种状态的发射量（m²/s 粒子数基准，速度不足时按比例衰减）
const RATE_WET := 24.0
const RATE_SNOW := 20.0

var _particles: Array[GPUParticles3D] = []
var _wet_material: ParticleProcessMaterial
var _snow_material: ParticleProcessMaterial
var _kind: int = 0  # 当前地表状态（RoadSurfaceState.Kind）
var _speed: float = 0.0

func _ready() -> void:
	_wet_material = _make_process_material(Color(0.85, 0.92, 0.98, 0.5), 1.2, 2.4)
	_snow_material = _make_process_material(Color(0.95, 0.97, 1.0, 0.85), 0.8, 1.6)
	for offset: Vector3 in WHEEL_OFFSETS:
		var p := GPUParticles3D.new()
		p.name = "WheelSpray"
		p.amount = 64
		p.lifetime = 0.7
		p.local_coords = false
		p.emitting = false
		p.process_material = _wet_material
		p.position = offset
		p.draw_pass_1 = _make_quad_mesh()
		add_child(p)
		_particles.append(p)

## 车辆装配完成后由 Main 接线；两个信号都来自 VehicleController
func connect_vehicle(vehicle: Node3D) -> void:
	vehicle.surface_changed.connect(_on_surface_changed)
	vehicle.speed_changed.connect(_on_speed_changed)

## 每帧按当前状态与速度开关发射：干路不发射；速度低于 3m/s 淡出
func _process(_delta: float) -> void:
	var strength := clampf((_speed - 3.0) / 12.0, 0.0, 1.0)
	var emitting_kind := _kind if strength > 0.01 else 0
	for p in _particles:
		match emitting_kind:
			1:
				p.emitting = true
				p.process_material = _wet_material
				p.amount_ratio = clampf(RATE_WET / 64.0 * strength, 0.05, 1.0)
			2:
				p.emitting = true
				p.process_material = _snow_material
				p.amount_ratio = clampf(RATE_SNOW / 64.0 * strength, 0.05, 1.0)
			_:
				p.emitting = false

## 水雾/雪雾共用一套粒子参数，只换颜色、初速与重力
func _make_process_material(tint: Color, vel_min: float, vel_max: float) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0.0, 1.0, 1.0)  # 朝车后上方喷
	m.spread = 35.0
	m.initial_velocity_min = vel_min
	m.initial_velocity_max = vel_max
	m.gravity = Vector3(0.0, -4.0, 0.0)   # 比真重力轻，让雾团飘一会
	m.scale_min = 0.4
	m.scale_max = 1.0
	m.color = tint
	return m

## 粒子渲染用的小四边形（无外部资源依赖）
func _make_quad_mesh() -> Mesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.35, 0.35)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.55)
	mesh.material = mat
	return mesh

func _on_surface_changed(kind: int) -> void:
	_kind = kind

func _on_speed_changed(speed: float) -> void:
	_speed = speed
