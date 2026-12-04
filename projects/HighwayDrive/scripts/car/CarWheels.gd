class_name CarWheels
extends CarPart
## 四个车轮：轮胎 + 轮辋 + 轮辐。
##
## 尺寸与位置全部取自 CarDimensions，保证与车身断面表一致。

func _build_wheels() -> void:
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.055, 0.058, 0.065)
	tire_mat.roughness = 0.92

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.58, 0.61, 0.66)
	rim_mat.roughness = 0.28
	rim_mat.metallic = 0.65

	for z: float in [CarDimensions.FRONT_AXLE_Z, CarDimensions.REAR_AXLE_Z]:
		for side in [-1.0, 1.0]:
			var hub := Node3D.new()
			hub.name = "Wheel_%s_%s" % ["F" if z < 0.0 else "R", "L" if side < 0.0 else "R"]
			hub.position = Vector3(side * CarDimensions.TRACK_X, CarDimensions.GROUND_Y + CarDimensions.WHEEL_R, z)
			add_child(hub)

			var tire := MeshInstance3D.new()
			tire.name = "Tire"
			var tire_mesh := CylinderMesh.new()
			tire_mesh.top_radius = CarDimensions.WHEEL_R
			tire_mesh.bottom_radius = CarDimensions.WHEEL_R
			tire_mesh.height = CarDimensions.WHEEL_W
			tire_mesh.radial_segments = 28
			tire.mesh = tire_mesh
			tire.material_override = tire_mat
			tire.rotation.z = deg_to_rad(90.0)
			tire.layers = 1
			hub.add_child(tire)

			var rim := MeshInstance3D.new()
			rim.name = "Rim"
			var rim_mesh := CylinderMesh.new()
			rim_mesh.top_radius = CarDimensions.WHEEL_R * 0.62
			rim_mesh.bottom_radius = CarDimensions.WHEEL_R * 0.62
			rim_mesh.height = CarDimensions.WHEEL_W * 0.55
			rim_mesh.radial_segments = 20
			rim.mesh = rim_mesh
			rim.material_override = rim_mat
			rim.rotation.z = deg_to_rad(90.0)
			rim.position = Vector3(side * (CarDimensions.WHEEL_W * 0.42), 0.0, 0.0)
			rim.layers = 1
			hub.add_child(rim)

			for i in range(5):
				var spoke := MeshInstance3D.new()
				spoke.name = "Spoke"
				var spoke_mesh := BoxMesh.new()
				spoke_mesh.size = Vector3(0.030, CarDimensions.WHEEL_R * 1.05, 0.055)
				spoke.mesh = spoke_mesh
				spoke.material_override = rim_mat
				spoke.rotation.x = deg_to_rad(float(i) * 72.0)
				spoke.position = Vector3(side * (CarDimensions.WHEEL_W * 0.44), 0.0, 0.0)
				spoke.layers = 1
				hub.add_child(spoke)

## 由 CarBody 调用：装配本部件
func build(scale: float = 1.0) -> void:
	_build_wheels()
