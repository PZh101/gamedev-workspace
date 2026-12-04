class_name TerrainMeshBuilder
extends Node3D
## 地形网格组装：顶点 / 法线 / 顶点色 / 索引 / 材质。
##
## 只负责"把高度表变成一块可渲染的网格"，不关心高度怎么算出来的、
## 颜色怎么定的——那是高度场与色板的职责。
##
## ## 组件自己创建子节点
## 网格挂在组件自己身上，**不给父节点 add_child**——这条规矩避免了
## Godot "Parent node is busy setting up children" 的坑。
##
## ## 为什么按行分帧
## 顶点色要逐顶点算噪声与查表，九万多个顶点一次性算完会卡住一整帧。
## 按行摊到多帧后，进关卡的等待过程是平滑的。

## 分帧生成进度（0~1）与阶段文字，由 TerrainSystem 转发给载入页
signal progress(ratio: float, stage: String)

var mesh_instance: MeshInstance3D  ## 生成的地面网格节点（供外部检查）

## 用高度场 + 色板生成地形网格
func build(hf: TerrainHeightField, palette: TerrainPalette, chunk_rows: int) -> void:
	var n := hf.grid_n
	var cell := hf.cfg.cell
	var half := hf.cfg.size * 0.5
	var heights := hf.heights
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	for j in range(n):
		var z := -half + float(j) * cell
		for i in range(n):
			var idx := j * n + i
			var h := heights[idx]
			# 法线由相邻顶点的高度差推出：坡向决定受光
			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			var x := -half + float(i) * cell
			vertices.append(Vector3(x, h + TerrainConstants.TERRAIN_Y_OFFSET, z))
			normals.append(Vector3(hl - hr, 2.0 * cell, hd - hu).normalized())
			var slope := Vector2((hr - hl) / (2.0 * cell), (hu - hd) / (2.0 * cell)).length()
			colors.append(palette.color_at(Vector2(x, z), slope,
				hf.river_dists[idx], hf.road_dists[idx], hf.seg_ss[idx]))
		if chunk_rows > 0 and j > 0 and j % chunk_rows == 0:
			progress.emit(0.6 + 0.35 * float(j) / float(n), "绘制地表色板")
			await get_tree().process_frame

	for j in range(n - 1):
		for i in range(n - 1):
			var a := j * n + i
			var b := j * n + i + 1
			var c := (j + 1) * n + i
			var d := (j + 1) * n + i + 1
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(b); indices.append(c); indices.append(d)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)

	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = mesh
	add_child(mesh_instance)
