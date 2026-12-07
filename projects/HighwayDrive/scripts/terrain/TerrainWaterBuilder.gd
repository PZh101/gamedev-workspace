class_name TerrainWaterBuilder
extends Node3D
## 水体网格：沿每条河流铺一条半透明水面带 + 桥位穿路基处的封闭裙边。
##
## ## 为什么水面要单独一个组件
## 水面用的是**独立材质**（半透明 + 低粗糙度 + 双面 + 波纹 shader），与地形的
## 顶点色材质规则完全不同；而且水面有一段特殊逻辑——桥位处水面要延伸到
## 桥正下方并加裙边封口。两件事都跟"地形网格"无关。
##
## ## 为什么要"裙边"（skirt）
## 桥位水面延伸进路基范围内时，水面边缘与路基侧面之间会露出一条可见的缝。
## 在穿路基的水面两端沿宽度方向垂下一圈短裙边（水面 → 河床下 0.5m），
## 侧看时水与路基严丝合缝，不再露空。
##
## ## 组件自己创建子节点
## 水面网格挂在组件自己身上，**不给父节点 add_child**——避免
## Godot "Parent node is busy setting up children" 的坑。

var mesh_instance: MeshInstance3D  ## 生成的水面网格节点（供外部检查）
var shader_material: ShaderMaterial  ## 水面材质（供波纹动画与运行时查询）

## 裙边向下延伸深度（米）：盖过路基底缘与河床之间的落差即可
const SKIRT_DEPTH := 2.5

## 按河流曲线生成水面
func build(rivers: TerrainRiverField, road: TerrainRoadField, cfg: TerrainConfig) -> void:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var vcount := 0
	var skirt_vcount := 0
	for riv in rivers.rivers:
		var pts: PackedVector3Array = riv["points"]
		var hw: float = float(riv["water_half"])
		for s in range(TerrainConstants.RIVER_STEPS):
			var pm := (pts[s] + pts[s + 1]) * 0.5
			var near_road := road.distance_at(pm.x, pm.z) < cfg.outer + 10.0
			var on_bridge := road.smooth_bridge_at(pm.x, pm.z) > 0.5
			# 桥位处水面必须延伸到桥正下方（车从桥上看水面连续）；
			# 非桥位的路基段跳过，避免水体穿进路基
			if near_road and not on_bridge:
				continue
			var t_dir := (pts[s + 1] - pts[s])
			t_dir.y = 0.0
			t_dir = t_dir.normalized()
			var n := Vector3(-t_dir.z, 0.0, t_dir.x)
			# 水面只比河床高 water_surface_lift（约 12cm）：盖住河床即可。
			# 旧版按 water_depth=2m 抬高，水面整条悬在半空（891/1768 顶点离地）。
			var y0 := pts[s].y + cfg.water_surface_lift
			var y1 := pts[s + 1].y + cfg.water_surface_lift
			var edge_s_a := Vector3(pts[s].x + n.x * hw, y0, pts[s].z + n.z * hw)
			var edge_s_b := Vector3(pts[s].x - n.x * hw, y0, pts[s].z - n.z * hw)
			var edge_e_a := Vector3(pts[s + 1].x + n.x * hw, y1, pts[s + 1].z + n.z * hw)
			var edge_e_b := Vector3(pts[s + 1].x - n.x * hw, y1, pts[s + 1].z - n.z * hw)
			vertices.append(edge_s_a)
			vertices.append(edge_s_b)
			vertices.append(edge_e_a)
			vertices.append(edge_e_b)
			uvs.append(Vector2(0.0, s * 0.05))
			uvs.append(Vector2(1.0, s * 0.05))
			uvs.append(Vector2(0.0, (s + 1) * 0.05))
			uvs.append(Vector2(1.0, (s + 1) * 0.05))
			var a := vcount
			indices.append(a); indices.append(a + 2); indices.append(a + 1)
			indices.append(a + 1); indices.append(a + 2); indices.append(a + 3)
			vcount += 4
			# 桥位处沿水面两外侧缘垂下裙边，封住"水与路基侧壁"之间的缝。
			# 只在路基影响范围内加（_near_road_edge），远处水岸与地形自然相交无需裙边。
			var skirt_start := road.distance_at(edge_s_a.x, edge_s_a.z) < cfg.outer + 10.0 \
				or road.distance_at(edge_s_b.x, edge_s_b.z) < cfg.outer + 10.0
			var skirt_end := road.distance_at(edge_e_a.x, edge_e_a.z) < cfg.outer + 10.0 \
				or road.distance_at(edge_e_b.x, edge_e_b.z) < cfg.outer + 10.0
			if on_bridge and (skirt_start or skirt_end):
				# 裙边同时补 UV（0~1 固定贴图带）：ArrayMesh 要求 UV 数与顶点数一致，
				# 否则 add_surface_from_arrays 报 ERR_INVALID_PARAMETER，水面整块生成失败
				skirt_vcount = _append_skirt(vertices, uvs, indices, skirt_vcount,
					edge_s_a, edge_s_b, edge_e_a, edge_e_b,
					skirt_start, skirt_end)
	if vcount == 0:
		return

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	# 波纹用 shader 顶点色差值 + UV 流动实现：只动画材质，不动几何，
	# 也不改变原有半透明/金属度观感。ENABLE 常量便于一键回退到纯色水面。
	shader_material = _make_water_material(cfg)
	mesh.surface_set_material(0, shader_material)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "RiverWater"
	mesh_instance.mesh = mesh
	add_child(mesh_instance)

## 追加裙边四边形：沿水面宽度方向从边缘垂到河床下 SKIRT_DEPTH 处。
## start/end 分别控制本段两个横截面的裙边开关（半段裙边也能正确闭合）。
## 返回新的顶点计数；UV 固定 0~1 竖带，仅满足顶点/UV 数一致约束。
func _append_skirt(vertices: PackedVector3Array, uvs: PackedVector2Array,
		indices: PackedInt32Array, vcount: int,
		sa: Vector3, sb: Vector3, ea: Vector3, eb: Vector3,
		start: bool, end: bool) -> int:
	var drop := Vector3(0.0, SKIRT_DEPTH, 0.0)
	var idx := vcount
	if start:
		vertices.append(sa); uvs.append(Vector2(0.0, 1.0))
		vertices.append(sb); uvs.append(Vector2(1.0, 1.0))
		vertices.append(sa - drop); uvs.append(Vector2(0.0, 0.0))
		vertices.append(sb - drop); uvs.append(Vector2(1.0, 0.0))
		indices.append(idx); indices.append(idx + 2); indices.append(idx + 1)
		indices.append(idx + 1); indices.append(idx + 2); indices.append(idx + 3)
		idx += 4
	if end:
		vertices.append(ea); uvs.append(Vector2(0.0, 1.0))
		vertices.append(eb); uvs.append(Vector2(1.0, 1.0))
		vertices.append(ea - drop); uvs.append(Vector2(0.0, 0.0))
		vertices.append(eb - drop); uvs.append(Vector2(1.0, 0.0))
		indices.append(idx); indices.append(idx + 2); indices.append(idx + 1)
		indices.append(idx + 1); indices.append(idx + 2); indices.append(idx + 3)
		idx += 4
	return idx

## 水面材质：半透明 + UV 滚动噪声波纹（shader_parameter:time 每帧推进）
func _make_water_material(cfg: TerrainConfig) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = "
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;
uniform vec4 base_color : source_color = vec4(0.16, 0.36, 0.52, 0.78);
uniform float wave_speed = 0.35;
uniform float wave_strength = 0.10;
uniform sampler2D noise_tex : hint_default_white;
void fragment() {
	vec2 scroll = vec2(TIME * wave_speed, TIME * wave_speed * 0.6);
	float n1 = texture(noise_tex, UV * 3.0 + scroll).r;
	float n2 = texture(noise_tex, UV * 7.0 - scroll * 1.7).r;
	float ripple = (n1 - 0.5) * wave_strength + (n2 - 0.5) * wave_strength * 0.6;
	ALBEDO = base_color.rgb * (1.0 + ripple);
	ROUGHNESS = clamp(0.15 - ripple, 0.05, 0.5);
	ALPHA = base_color.a;
	NORMAL_MAP = vec3(ripple * 4.0, ripple * 3.0, 1.0);
}"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_color",
		Color(cfg.water_color.r, cfg.water_color.g, cfg.water_color.b, 0.78))
	# 用内置噪声纹理（无外部资源依赖）；禁纹理时 shader 走 hint_default_white
	var noise_tex := NoiseTexture2D.new()
	var fast := FastNoiseLite.new()
	fast.seed = 911
	fast.frequency = 0.02
	noise_tex.noise = fast
	noise_tex.width = 256
	noise_tex.height = 256
	mat.set_shader_parameter("noise_tex", noise_tex)
	return mat
