class_name CarDimensions
extends RefCounted
## 尺寸基准（真实紧凑型三厢轿车比例，单位 m）：车长 4.10 / 车宽 1.76 / 车高 1.38 / 轴距 2.90
# ---------------------------------------------------------------- 车身主尺寸
const GROUND_Y := -0.92       # 车轮触地平面（车身坐标）
const NOSE_Z := -2.05         # 车头端面
const FRONT_AXLE_Z := -1.30   # 前轴中心
const COWL_Z := -1.05         # 前围 / 风挡下沿
const HEADER_Z := -0.50       # 风挡上沿 = 车顶前缘
const B_PILLAR_Z := 0.18      # B 柱
const ROOF_REAR_Z := 0.82     # 车顶后缘
const DECK_Z := 1.35          # 后窗下沿 / 后备箱前缘
const REAR_AXLE_Z := 1.60     # 后轴中心
const TAIL_Z := 2.05          # 车尾
const HALF_W := 0.88          # 车身最大半宽
const BELT_Y := 0.00          # 腰线基准（窗台）
const FLOOR_Y := -0.62        # 地板
const ROOF_EDGE_FRONT := 0.450 # 车顶前缘边缘高度
const ROOF_EDGE_REAR := 0.415  # 车顶后缘边缘高度
const ROOF_CROWN := 0.016      # 车顶中央拱起
const ROOF_HALF_FRONT := 0.600
const ROOF_HALF_REAR := 0.585
const HEADLINER_HALF := 0.575 # 车顶内衬半宽
const GLASS_BOT_X := 0.700    # 侧窗下沿（门肩上）
const DOOR_INNER_W := 0.660   # 门板内表面
const WHEEL_R := 0.30
const WHEEL_W := 0.215
const TRACK_X := 0.760
# ---------------------------------------------------------------- 驾驶位基准
## 垂直布局按真实轿车人机工程推导（眼点为基准）：
##   · 仪表罩顶（= 台面上第一个遮挡视线的东西）必须比眼点**低 14cm 以上**。
##     真车里这个落差是 15~20cm；曾经只有 2.6cm，导致仪表罩在屏幕上只占
##     "向下 2°"的一条带 —— 恰好是 30m 以外的整段路面，于是正前方看不见路。
##     现在 0.245 - 0.096(罩顶) ≈ 0.15m → 仪表罩顶落在向下 10.5°，
##     可见路面带对应 6.5m 以外，正前方重新有路。
##   · 方向盘中心在眼高下 0.405m / 径向 0.505m（真车约 0.40m），
##     轮圈顶落在向下 27°，只露出盘顶弧，仪表组完整露在盘上沿之上。
##   · 眼点在腰线（BELT_Y=0）以上 0.245m，车顶内衬 0.42 → 头顶余量 17.5cm。
const EYE_POS := Vector3(-0.33, 0.245, 0.00)     # 驾驶员眼点（左舵）
const CLUSTER_POS := Vector3(-0.33, 0.004, -0.760)
const CLUSTER_TILT_DEG := 22.0
const CLUSTER_SIZE := Vector2(0.40, 0.18)
const WHEEL_POS := Vector3(-0.33, -0.16, -0.505)
const WHEEL_TILT_DEG := 65.0
const CAR_CENTER := Vector3(0.0, 0.0, 0.0)   # 判定外/内表面法线朝向的参考中心
# ---------------------------------------------------------------- 仪表台台面
## **关键约束：前缘必须与风挡下沿齐平或略高** —— 台面一旦低了，驾驶视线就越过
## 台面直接看到发动机舱的红色漆面。前缘取 z=-1.034 / y=+0.030，
## 正好压在风挡下沿（z=-1.05 / y=+0.020）上，只留一道 12mm 的排水缝。
const DASH_FRONT_Z := -1.034
const DASH_REAR_Z := -0.62
const DASH_HALF_FRONT := 0.800
const DASH_HALF_REAR := 0.720
const DASH_Y_FRONT := 0.030
const DASH_Y_REAR := -0.185
const DASH_PAD_STATIONS := [-1.034, -0.98, -0.92, -0.86]
const DASH_FASCIA_STATIONS := [-0.86, -0.80, -0.74, -0.68, -0.62]
## 仪表组正下方的浅凹：让仪表罩"坐"进台面而不是浮在上面
const DASH_RECESS_DEPTH := 0.018
const DASH_RECESS_RX := 0.245
const DASH_RECESS_RZ := 0.135
const DASH_FOLD_Z := -0.575
const DASH_FOLD_Y := -0.520
const DASH_FOLD_HALF_FRONT := 0.700
const DASH_FOLD_HALF_REAR := 0.680
const DASH_EDGE_HALF := 0.780
const DASH_EDGE_TAPER := 0.008
const DASH_EDGE_LIFT := 0.016
const DASH_EDGE_SETBACK := 0.018
const DASH_TRIM_HALF := 0.782
const DASH_TRIM_INSET := 0.030
const DASH_TRIM_WIDTH := 0.026
const DASH_TRIM_LIFT := 0.0018
## 横向缎面特征线：压在软包与硬塑交界处的横向贯通亮线
## （台面唯一能横向贯通的大特征线，只靠 8mm 分缝线在掠射角下读不出来）
const TRIM_LINE_W := 0.022
const TRIM_LINE_LIFT := 0.0022
## 分缝线：软包/硬塑交界 + 仪表/中控/副驾三区分界
const DASH_SEAM_Z := -0.868
const DASH_SEAM_HALF := 0.740
const DASH_SEAM_W := 0.008
const DASH_SEAM_LIFT := 0.0012
const DASH_ZONE_X := [-0.082, 0.386]
const DASH_ZONE_Z0 := -1.000
const DASH_ZONE_Z1 := -0.640
const DASH_SIDE_VENT_X := 0.630
const DASH_SIDE_VENT_Z := -0.775
const DASH_SIDE_VENT_HALF_W := 0.036
const DASH_SIDE_VENT_HALF_D := 0.050
## 仪表罩（binnacle）：从台面长出来的一整块楔形
const DASH_POD_MARGIN := 0.014
const DASH_POD_BACK_DROP := 0.115
const DASH_POD_BACK_SETBACK := 0.075
const DASH_BEZEL_MARGIN := 0.016
# ---------------------------------------------------------------- 中控台
## 中控台（屏幕 + 空调控制）：屏幕略微抬高并朝驾驶员倾斜，旋钮在下方一排。
## 位置经相机投影核算：眼点 (-0.33,0.245,0)、垂直 FOV 78°、相机无下俯时，
## 屏幕中心落在画面约 (936,492)（1280×720），比仪表组低一档、不参与前视遮挡。
const CONSOLE_SCREEN_CENTER := Vector3(0.150, 0.030, -0.722)
const CONSOLE_SCREEN_SIZE := Vector2(0.200, 0.150)
const CONSOLE_SCREEN_TILT_DEG := 11.0
const CONSOLE_HALF_W := 0.200
const CONSOLE_TOP := 0.082
const CONSOLE_BOTTOM := -0.200
const CONSOLE_VENT_US := [-0.150, 0.150]
const CONSOLE_VENT_HALF_W := 0.035
const CONSOLE_VENT_HALF_H := 0.036
const CONSOLE_KNOB_US := [-0.058, 0.0, 0.058]
const CONSOLE_KNOB_V := -0.128
const CONSOLE_KNOB_R := 0.021
# ---------------------------------------------------------------- 门内饰板
## 门内饰板：扶手、储物槽、内饰门把手、扬声器网罩（把手高度与 CarDetails 外门把手对齐）。
const DOOR_HANDLE_Z := [-0.280, 0.460]
const DOOR_HANDLE_Y := -0.100
const DOOR_HANDLE_X := 0.650
const DOOR_HANDLE_OUT := 0.034
const DOOR_HANDLE_LEN := 0.118
const DOOR_HANDLE_H := 0.026
const DOOR_HANDLE_CUP_D := 0.024
const DOOR_ARM_Z := [[-0.470, -0.060], [0.370, 0.590]]
const DOOR_ARM_Y := -0.150
const DOOR_ARM_X_IN := 0.544
const DOOR_ARM_DROP := 0.082
const DOOR_ARM_BOTTOM := -0.232
const DOOR_POCKET_Z := [[-0.430, -0.090], [0.390, 0.570]]
const DOOR_POCKET_TOP := -0.246
const DOOR_POCKET_BOTTOM := -0.334
const DOOR_POCKET_X_IN := 0.542
const DOOR_POCKET_DEPTH := 0.084
const DOOR_TRIM_Z := [-0.980, 0.960]
const DOOR_TRIM_Y := -0.040
const DOOR_TRIM_X := 0.654
const DOOR_TRIM_H := 0.016
const DOOR_SPEAKER_Z := -0.640
const DOOR_SPEAKER_Y := -0.392
const DOOR_SPEAKER_R := 0.058
const DOOR_SPEAKER_X := 0.624
const DOOR_SPEAKER_RINGS := 3
# ---------------------------------------------------------------- 座椅
## 座椅：坐垫 + 靠背 + 头枕 + 侧翼 + 分缝
const SEAT_X := 0.330
const SEAT_CUSHION_Z0 := -0.180
const SEAT_CUSHION_Z1 := 0.140
const SEAT_CUSHION_Y0 := -0.320
const SEAT_CUSHION_Y1 := -0.340
const SEAT_CUSHION_HALF_W0 := 0.220
const SEAT_CUSHION_HALF_W1 := 0.240
const SEAT_BACK_Z0 := 0.150
const SEAT_BACK_Z1 := 0.215
const SEAT_BACK_Y0 := -0.320
const SEAT_BACK_Y1 := 0.190
const SEAT_BACK_HALF_W0 := 0.220
const SEAT_BACK_HALF_W1 := 0.230
const SEAT_BOLSTER_W := 0.056
const SEAT_BOLSTER_LIFT := 0.032
const SEAT_BOLSTER_LEAN := 0.024
const SEAT_HEADREST_Y := 0.264   # 头枕中心高度：与靠背顶面留 20mm 缝（不是浮在半空的盒子）
const SEAT_HEADREST_Z := 0.186
const SEAT_HEADREST_HALF_W := 0.098
const SEAT_HEADREST_H := 0.108
const SEAT_HEADREST_DEPTH := 0.088
const SEAT_HEADREST_POST_R := 0.009
const SEAT_HEADREST_POST_GAP := 0.050
const SEAT_SEAM_HALF_W := 0.062
const SEAT_SEAM_W := 0.006
const SEAT_SEAM_Y := 0.060
const SEAT_SEAM_TOP := 0.165
# ---------------------------------------------------------------- 后舱内饰
## 缺了它，回头或看后视镜看到的就是行李厢内壁的**红漆**（车漆是双面材质）。
const REAR_BENCH_Z0 := 0.290
const REAR_BENCH_Z1 := 0.335        # 靠背向后倾
const REAR_BENCH_TOP := 0.160
const REAR_BENCH_BOTTOM := -0.620
const REAR_BENCH_HALF_W := 0.655    # 与后侧板齐平，避免留出能看穿到行李厢的缝
const REAR_SHELF_Z0 := 0.335        # 盖板前沿贴住靠背上沿
const REAR_SHELF_Z1 := 1.320        # 盖板后沿（后窗下沿之前）
const REAR_SHELF_Y0 := 0.012
const REAR_SHELF_Y1 := 0.030        # 随腰线微微抬高
const REAR_SHELF_HALF_W := 0.655
const REAR_SIDE_X := 0.655
const REAR_SIDE_Z0 := 0.250
const REAR_SIDE_Z1 := 1.320
const REAR_BULKHEAD_Z := 1.320      # 后围板（挡在行李厢前面）
const REAR_BULKHEAD_TOP := 0.050
# ---------------------------------------------------------------- 窗台内法兰
const SILL_FLANGE_X := 0.690        # 藏在侧窗玻璃边缘之内
const SILL_FLANGE_TOP := 0.045      # 相对腰线抬高
const SILL_FLANGE_BOTTOM := -0.045
const SILL_FLANGE_Z := [-0.980, 1.150]

# 渲染层
const WORLD_RENDER_LAYER := 1
const COCKPIT_RENDER_LAYER := 2
const BODY_RENDER_LAYER := 4
# ---------------------------------------------------------------- 断面表
# 车身纵向断面表：z 站位 / w 半宽 / flr 底面 / sill 门槛下沿 / belt 腰线上沿
# / ctr 顶面中线 / cap 是否封顶（座舱段不封顶，留给风挡与车顶）
const EXT_STATIONS := [
	{"z": -2.05, "w": 0.56, "flr": -0.46, "sill": -0.40, "belt": -0.28, "ctr": -0.26, "cap": true},
	{"z": -1.90, "w": 0.75, "flr": -0.58, "sill": -0.52, "belt": -0.18, "ctr": -0.10, "cap": true},
	{"z": -1.72, "w": 0.86, "flr": -0.65, "sill": -0.62, "belt": -0.09, "ctr": 0.02, "cap": true},
	{"z": -1.58, "w": 0.88, "flr": -0.69, "sill": -0.67, "belt": -0.03, "ctr": 0.06, "cap": true},
	{"z": -1.48, "w": 0.845, "flr": -0.69, "sill": -0.30, "belt": 0.00, "ctr": 0.07, "cap": true},
	{"z": -1.30, "w": 0.845, "flr": -0.69, "sill": -0.30, "belt": 0.01, "ctr": 0.07, "cap": true},
	{"z": -1.12, "w": 0.845, "flr": -0.69, "sill": -0.30, "belt": 0.00, "ctr": 0.07, "cap": true},
	{"z": -1.05, "w": 0.88, "flr": -0.70, "sill": -0.66, "belt": 0.02, "ctr": 0.02, "cap": true},
	{"z": -0.90, "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.01, "ctr": 0.00, "cap": false},
	{"z": -0.50, "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.00, "ctr": 0.00, "cap": false},
	{"z": -0.15, "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.00, "ctr": 0.00, "cap": false},
	{"z": 0.18,  "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.00, "ctr": 0.00, "cap": false},
	{"z": 0.50,  "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.01, "ctr": 0.00, "cap": false},
	{"z": 0.82,  "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.02, "ctr": 0.00, "cap": false},
	{"z": 1.02,  "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.03, "ctr": 0.00, "cap": false},
	{"z": 1.20,  "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.04, "ctr": 0.00, "cap": false},
	{"z": 1.35,  "w": 0.88, "flr": -0.70, "sill": -0.70, "belt": 0.05, "ctr": 0.05, "cap": true},
	{"z": 1.48,  "w": 0.875,"flr": -0.70, "sill": -0.60, "belt": 0.05, "ctr": 0.05, "cap": true},
	{"z": 1.60,  "w": 0.840,"flr": -0.68, "sill": -0.30, "belt": 0.03, "ctr": 0.05, "cap": true},
	{"z": 1.72,  "w": 0.840,"flr": -0.68, "sill": -0.30, "belt": 0.02, "ctr": 0.04, "cap": true},
	{"z": 1.84,  "w": 0.86, "flr": -0.66, "sill": -0.55, "belt": 0.01, "ctr": 0.03, "cap": true},
	{"z": 1.95,  "w": 0.83, "flr": -0.62, "sill": -0.58, "belt": -0.03,"ctr": 0.00, "cap": true},
	{"z": 2.05,  "w": 0.68, "flr": -0.46, "sill": -0.42, "belt": -0.16,"ctr": -0.14,"cap": true},
]
## 门板 / 门槛沿用断面表上的腰线点，保证门板上缘与车门蒙皮严丝合缝
const DOOR_STATIONS := [-1.00, -0.60, -0.20, 0.20, 0.60, 0.98]
# ---------------------------------------------------------------- 几何查询
static func ext_profile(s: Dictionary) -> Array:
	var w := float(s["w"])
	var flr := float(s["flr"])
	var sill := float(s["sill"])
	var belt := float(s["belt"])
	var ctr := float(s["ctr"])
	var z := float(s["z"])
	var sill_x := w - 0.055
	var p2y := sill + 0.17
	var p3y := maxf(belt - 0.12, p2y + 0.03)
	return [
		Vector3(0.0, flr, z),
		Vector3(sill_x * 0.58, flr, z),
		Vector3(sill_x, sill, z),
		Vector3(w, p2y, z),
		Vector3(w - 0.040, belt, z),
		Vector3(w * 0.42, belt + (ctr - belt) * 0.85, z),
		Vector3(0.0, ctr, z),
	]

static func mirror(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, p.z)

static func ext_edge_at(z: float) -> Vector3:
	for i in range(EXT_STATIONS.size() - 1):
		var s0: Dictionary = EXT_STATIONS[i]
		var s1: Dictionary = EXT_STATIONS[i + 1]
		var z0 := float(s0["z"])
		var z1 := float(s1["z"])
		if z >= z0 and z <= z1:
			var t := 0.0 if is_equal_approx(z1, z0) else (z - z0) / (z1 - z0)
			return Vector3(
				lerpf(float(s0["w"]) - 0.040, float(s1["w"]) - 0.040, t),
				lerpf(float(s0["belt"]), float(s1["belt"]), t),
				z
			)
	return Vector3(HALF_W - 0.040, BELT_Y, z)

static func roof_t(z: float) -> float:
	return clampf((z - HEADER_Z) / (ROOF_REAR_Z - HEADER_Z), 0.0, 1.0)

static func roof_half(z: float) -> float:
	return lerpf(ROOF_HALF_FRONT, ROOF_HALF_REAR, roof_t(z))

static func roof_y(x: float, z: float) -> float:
	var half := roof_half(z)
	var u := clampf(absf(x) / maxf(half, 0.001), 0.0, 1.0)
	var edge := lerpf(ROOF_EDGE_FRONT, ROOF_EDGE_REAR, roof_t(z))
	return edge + ROOF_CROWN * (1.0 - pow(u, 2.0))

static func belt_at(z: float) -> float:
	return ext_edge_at(z).y

static func headliner_y(z: float) -> float:
	var edge := lerpf(ROOF_EDGE_FRONT, ROOF_EDGE_REAR, roof_t(z))
	return edge - 0.030

static func roof_crown(x: float) -> float:
	return 0.014 * (1.0 - pow(absf(x) / HEADLINER_HALF, 2.0))
# ---------------------------------------------------------------- 仪表台查询
## 台面纵向进度：0 = 前缘（风挡下沿），1 = 后缘（驾驶员膝部）
static func dash_t(z: float) -> float:
	return clampf((z - DASH_FRONT_Z) / (DASH_REAR_Z - DASH_FRONT_Z), 0.0, 1.0)

static func dash_half_at(z: float) -> float:
	return lerpf(DASH_HALF_FRONT, DASH_HALF_REAR, dash_t(z))

## 台面在 (x, z) 处的高度：纵向按 t^2.2 下沉，仪表组正下方再挖一个浅凹
static func dash_surface_y(x: float, z: float) -> float:
	var y := lerpf(DASH_Y_FRONT, DASH_Y_REAR, pow(dash_t(z), 2.2))
	var dx := (x - CLUSTER_POS.x) / DASH_RECESS_RX
	var dz := (z - CLUSTER_POS.z) / DASH_RECESS_RZ
	var recess := clampf(1.0 - (dx * dx + dz * dz), 0.0, 1.0)
	return y - DASH_RECESS_DEPTH * recess

static func dash_slope_at(z: float) -> float:
	var h := 0.006
	return (dash_surface_y(0.0, z + h) - dash_surface_y(0.0, z - h)) / (2.0 * h)
