class_name TerrainWaterBuilder
extends Node3D
## 水体网格：沿每条河流铺一条半透明水面带。
##
## ## 为什么水面要单独一个组件
## 水面用的是**独立材质**（半透明 + 低粗糙度 + 双面），与地形的
## 顶点色材质规则完全不同；而且水面有一段特殊逻辑——道路路基穿过河道时
## 要跳过水面，否则水体会穿进路基里。两件事都跟"地形网格"无关。
##
## ## 组件自己创建子节点
## 水面网格挂在组件自己身上，**不给父节点 add_child**——避免
## Godot "Parent node is busy setting up children" 的坑。

var mesh_instance: MeshInstance3D  ## 生成的水面网格节点（供外部检查）

## 按河流曲线生成水面
func build(rivers: TerrainRiverField, road: TerrainRoadField, cfg: TerrainConfig) -> void:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var vcount := 0
	for riv in rivers.rivers:
		var pts: PackedVector3Array = riv["points"]
		var hw: float = float(riv["water_half"])
		for s in range(TerrainConstants.RIVER_STEPS):
			var pm := (pts[s] + pts[s + 1]) * 0.5
			# 非桥位处道路路基穿过河道时跳过水面（避免水体穿入路基）
			if road.distance_at(pm.x, pm.z) < cfg.outer + 10.0 and road.smooth_bridge_at(pm.x, pm.z) < 0.5:
				continue
			var t_dir := (pts[s + 1] - pts[s])
			t_dir.y = 0.0
			t_dir = t_dir.normalized()
			var n := Vector3(-t_dir.z, 0.0, t_dir.x)
			var y0 := pts[s].y + cfg.water_depth
			var y1 := pts[s + 1].y + cfg.water_depth
			vertices.append(Vector3(pts[s].x + n.x * hw, y0, pts[s].z + n.z * hw))
			vertices.append(Vector3(pts[s].x - n.x * hw, y0, pts[s].z - n.z * hw))
			vertices.append(Vector3(pts[s + 1].x + n.x * hw, y1, pts[s + 1].z + n.z * hw))
			vertices.append(Vector3(pts[s + 1].x - n.x * hw, y1, pts[s + 1].z - n.z * hw))
			var a := vcount
			indices.append(a); indices.append(a + 2); indices.append(a + 1)
			indices.append(a + 1); indices.append(a + 2); indices.append(a + 3)
			vcount += 4
	if vcount == 0:
		return

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(cfg.water_color.r, cfg.water_color.g, cfg.water_color.b, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.metallic = 0.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "RiverWater"
	mesh_instance.mesh = mesh
	add_child(mesh_instance)
