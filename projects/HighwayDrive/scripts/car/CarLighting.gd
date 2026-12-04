class_name CarLighting
extends CarPart
## 灯具与前脸细节：前大灯 / 尾灯 / 格栅 / 前后保险杠。
##
## 灯组是"这是一台车"最强的识别信号，缺了就像一块铁皮。

func _build_lights() -> void:
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.92, 0.94, 0.98)
	head_mat.emission_enabled = true
	head_mat.emission = Color(0.85, 0.90, 1.0)
	head_mat.emission_energy_multiplier = 1.4
	head_mat.roughness = 0.10

	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.70, 0.06, 0.05)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(0.90, 0.10, 0.06)
	tail_mat.emission_energy_multiplier = 0.9

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.09, 0.10, 0.11)
	dark_mat.roughness = 0.65

	for side in [-1.0, 1.0]:
		var head := MeshInstance3D.new()
		head.name = "HeadLight"
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.30, 0.11, 0.09)
		head.mesh = head_mesh
		head.material_override = head_mat
		head.position = Vector3(side * 0.40, -0.16, -1.98)
		head.rotation.y = deg_to_rad(side * 6.0)
		head.layers = 1
		add_child(head)

		var tail := MeshInstance3D.new()
		tail.name = "TailLight"
		var tail_mesh := BoxMesh.new()
		tail_mesh.size = Vector3(0.26, 0.10, 0.08)
		tail.mesh = tail_mesh
		tail.material_override = tail_mat
		tail.position = Vector3(side * 0.44, -0.10, 1.97)
		tail.layers = 1
		add_child(tail)

	var bumper := MeshInstance3D.new()
	bumper.name = "FrontBumper"
	var bumper_mesh := BoxMesh.new()
	bumper_mesh.size = Vector3(1.02, 0.16, 0.12)
	bumper.mesh = bumper_mesh
	bumper.material_override = dark_mat
	bumper.position = Vector3(0.0, -0.36, -1.98)
	bumper.layers = 1
	add_child(bumper)

	var grille := MeshInstance3D.new()
	grille.name = "Grille"
	var grille_mesh := BoxMesh.new()
	grille_mesh.size = Vector3(0.66, 0.13, 0.06)
	grille.mesh = grille_mesh
	grille.material_override = dark_mat
	grille.position = Vector3(0.0, -0.20, -1.98)
	grille.layers = 1
	add_child(grille)

	var rear_bumper := MeshInstance3D.new()
	rear_bumper.name = "RearBumper"
	var rb_mesh := BoxMesh.new()
	rb_mesh.size = Vector3(0.98, 0.15, 0.10)
	rear_bumper.mesh = rb_mesh
	rear_bumper.material_override = dark_mat
	rear_bumper.position = Vector3(0.0, -0.28, 1.99)
	rear_bumper.layers = 1
	add_child(rear_bumper)

# ---------------------------------------------------------------- 座舱内饰

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_lights()
