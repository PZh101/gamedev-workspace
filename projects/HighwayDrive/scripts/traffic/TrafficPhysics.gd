class_name TrafficPhysics
extends RefCounted
## 交通碰撞与跟车的**纯计算**（不创建节点、不产生副作用）。
##
## ## 为什么单独成文件
## 碰撞冲量与跟车加速度是最容易"看起来对、其实错"的地方：
## 写成纯函数才能脱离游戏单独验证边界（质量为零、除零、恢复系数越界等），
## 也让 TrafficSystem 只做编排、不掺公式。
##
## ## 坐标系约定
## 纵向 = 沿路前进方向（玩家行驶方向为正）；横向 = 路宽方向（右为正）。
## 交通车的沿玩家方向速度 u = speed · direction，对向车为负。

## 碰撞类型
enum Hit { NONE, LONGITUDINAL, LATERAL }

## 两车的重叠深度（米）：返回 [纵向重叠, 横向重叠]。
## 任一 <= 0 表示这一维没压上（没碰上）。
static func overlap_depths(player_length: float, player_half_width: float,
		vehicle_length: float, vehicle_width: float,
		gap_m: float, gap_l: float) -> Array:
	var overlap_m := (player_length + vehicle_length) * 0.5 - absf(gap_m)
	var overlap_l := (player_half_width + vehicle_width * 0.5) - absf(gap_l)
	return [overlap_m, overlap_l]

## 碰撞方向分类：按**归一化穿透深度**最小的那一轴判定。
## 最小穿透轴 = 两车最先接触的方向 = 冲量应该作用的方向：
##   追尾：纵向刚压进去一点，横向却几乎整段重叠（同车道）→ 判纵向；
##   侧刮：横向刚蹭上一点，纵向几乎并排 → 判横向。
## span_m / span_l 是该轴上可能的最大重叠深度（用来归一化）。
static func classify(overlap_m: float, overlap_l: float, span_m: float,
		span_l: float) -> int:
	if overlap_m <= 0.0 or overlap_l <= 0.0:
		return Hit.NONE
	var rel_m := overlap_m / maxf(span_m, 0.001)
	var rel_l := overlap_l / maxf(span_l, 0.001)
	return Hit.LONGITUDINAL if rel_m <= rel_l else Hit.LATERAL

## 纵向一维碰撞冲量（动量守恒 + 恢复系数）。
## 返回 [玩家碰后速度, 交通车碰后速度]，均为沿玩家方向的分量。
##   j = (1+e)·(u1-u2) / (1/m1 + 1/m2)
##   u1' = u1 - j/m1,  u2' = u2 + j/m2
static func longitudinal_impulse(u1: float, u2: float, m1: float, m2: float,
		restitution: float) -> Array:
	var mm1 := maxf(m1, 1.0)
	var mm2 := maxf(m2, 1.0)
	var e := clampf(restitution, 0.0, 1.0)
	var j := (1.0 + e) * (u1 - u2) / (1.0 / mm1 + 1.0 / mm2)
	return [u1 - j / mm1, u2 + j / mm2]

## 侧刮时的法向冲量：沿横向把两车互相推开。
## closing_speed = 相对横向接近速度（m/s，取绝对值）。
## 返回 [玩家获得的横向速度, 交通车获得的横向速度]（都是幅值，方向由调用方给）。
## 兜底：只要还压在一起就必须能分开，所以按重叠深度给一个最小分离速度。
static func lateral_impulse(closing_speed: float, m1: float, m2: float,
		restitution: float, overlap_l: float) -> Array:
	var mm1 := maxf(m1, 1.0)
	var mm2 := maxf(m2, 1.0)
	var e := clampf(restitution, 0.0, 1.0)
	var j := (1.0 + e) * absf(closing_speed) / (1.0 / mm1 + 1.0 / mm2)
	var floor_v := clampf(overlap_l * 2.0, 0.2, 1.2)
	return [maxf(j / mm1, floor_v * 0.5), maxf(j / mm2, floor_v)]

## 侧刮摩擦掉速（m/s）：蹭一下会掉速度，但远小于正面碰撞的减速。
static func scrape_friction(speed: float, friction: float) -> float:
	return absf(speed) * clampf(friction, 0.0, 0.5)

## IDM 跟车加速度（m/s²）：真实车会按车距自动加减速，而不是恒速。
##   a = a_max·[1 - (v/v0)⁴ - (s_desired / gap)²]
##   s_desired = s0 + max(0, v·T + v·Δv / (2·√(a_max·b)))
## gap 无前车时传 INF → 交互项为 0，退化成"自由加速到巡航速度"。
## max_decel 是紧急制动上限（真实乘用车约 8 m/s²）：
## 跟车算出的减速度可以超过舒适减速度，但不能超过人能承受的极限。
static func idm_acceleration(speed: float, cruise: float, leader_speed: float,
		gap: float, min_gap: float, time_headway: float,
		max_accel: float, comfort_decel: float, max_decel: float) -> float:
	var v0 := maxf(cruise, 0.5)
	var v := maxf(speed, 0.0)
	var a := maxf(max_accel, 0.1)
	var b := maxf(comfort_decel, 0.1)
	var hard := maxf(max_decel, b)
	var free_term := 1.0 - pow(v / v0, 4.0)
	# 没有前车：只剩自由流项（v>v0 时为负，即自动收油回巡航速度）
	if gap >= 100000.0:
		return clampf(a * free_term, -hard, a)
	var dv := v - maxf(leader_speed, 0.0)
	var desired := min_gap + maxf(0.0, v * time_headway + v * dv / (2.0 * sqrt(a * b)))
	var s := maxf(gap, 0.05)
	var interaction := pow(desired / s, 2.0)
	return clampf(a * (free_term - interaction), -hard, a)
