class_name DidinePlayerController
extends CharacterBody3D

enum MoveMode { ON_FOOT, DRIVING_CAR, SPACE_FLIGHT }

@export var walk_speed: float = 6.5
@export var run_speed: float = 12.0
@export var car_max_speed: float = 68.0
@export var space_thrust: float = 250.0

var current_mode: MoveMode = MoveMode.ON_FOOT
var fuel_level: float = 100.0
var player_display_name: String = "Didine"

func _physics_process(delta: float) -> void:
	var input_dir: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var forward_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	match current_mode:
		MoveMode.ON_FOOT:
			if not is_on_floor():
				velocity.y -= 18.0 * delta
			var speed: float = run_speed if Input.is_action_pressed("ui_accept") else walk_speed
			velocity.x = forward_dir.x * speed
			velocity.z = forward_dir.z * speed

		MoveMode.DRIVING_CAR:
			if not is_on_floor():
				velocity.y -= 22.0 * delta
			if fuel_level > 0.0 and input_dir.length() > 0.05:
				velocity.x = lerpf(velocity.x, forward_dir.x * car_max_speed, 2.5 * delta)
				velocity.z = lerpf(velocity.z, forward_dir.z * car_max_speed, 2.5 * delta)
				fuel_level = maxf(0.0, fuel_level - 0.15 * delta)
			else:
				velocity.x = lerpf(velocity.x, 0.0, 3.0 * delta)
				velocity.z = lerpf(velocity.z, 0.0, 3.0 * delta)

		MoveMode.SPACE_FLIGHT:
			var ascend: float = 1.0 if Input.is_action_pressed("ui_accept") else 0.0
			var target_vel: Vector3 = (forward_dir + Vector3.UP * ascend).normalized() * space_thrust
			velocity = velocity.lerp(target_vel, 1.8 * delta)

	move_and_slide()
	FloatingOrigin.update_player_position(self)

func switch_mode(new_mode: MoveMode) -> void:
	current_mode = new_mode
