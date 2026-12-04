extends Node3D

@onready var _road: Node3D = $RoadSystem
@onready var _vehicle: Node3D = $Vehicle
@onready var _hud: CanvasLayer = $HUD
@onready var _cockpit: Camera3D = $Vehicle/CockpitCamera

func _ready() -> void:
	_setup_environment()
	_road.generate()
	_vehicle.initialize(_road)
	_vehicle.speed_changed.connect(_hud.on_speed_changed)
	_vehicle.speed_changed.connect(_cockpit.set_speed_reading)
	_vehicle.distance_changed.connect(_cockpit.set_odometer_reading)
	_vehicle.steer_changed.connect(_cockpit.set_steer_visual)
	_vehicle.state_changed.connect(_cockpit.set_vehicle_state)

func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.53, 0.72, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.70, 0.72)
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.2
	add_child(sun)
