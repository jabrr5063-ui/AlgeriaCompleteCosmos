class_name DidinePlayerController
extends CharacterBody3D

enum MoveMode { ON_FOOT, DRIVING_CAR, SPACE_FLIGHT }

@export var walk_speed: float = 8.0
@export var run_speed: float = 15.0
@export var car_max_speed: float = 75.0
@export var space_thrust: float = 300.0

var current_mode: MoveMode = MoveMode.ON_FOOT
var fuel_level: float = 100.0
var move_vec: Vector2 = Vector2.ZERO
var is_ascending: bool = false

var body_mesh: MeshInstance3D
var status_label: Label

func _ready() -> void:
	_build_didine_visual()
	_build_mobile_hud()

func _build_didine_visual() -> void:
	body_mesh = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.1, 0.12)
	cap.material = mat
	body_mesh.mesh = cap
	add_child(body_mesh)

func _build_mobile_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	status_label = Label.new()
	status_label.position = Vector2(24, 20)
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.text = "Didine Canon 16 | الجزائر العاصمة | مشي"
	canvas.add_child(status_label)

	# أزرار الحركة باللمس (يسار الشاشة)
	_make_btn(canvas, "▲", Vector2(110, 470), Vector2(80, 80), func(): move_vec.y = -1.0, func(): move_vec.y = 0.0)
	_make_btn(canvas, "▼", Vector2(110, 610), Vector2(80, 80), func(): move_vec.y = 1.0, func(): move_vec.y = 0.0)
	_make_btn(canvas, "◄", Vector2(30, 540), Vector2(80, 80), func(): move_vec.x = -1.0, func(): move_vec.x = 0.0)
	_make_btn(canvas, "►", Vector2(190, 540), Vector2(80, 80), func(): move_vec.x = 1.0, func(): move_vec.x = 0.0)

	# أزرار الأوضاع والميكروفون (يمين الشاشة)
	_make_btn(canvas, "مشي / سيارة / فضاء", Vector2(960, 460), Vector2(280, 75), _cycle_mode, func(): pass)
	_make_btn(canvas, "صعود / قفز", Vector2(960, 545), Vector2(280, 75), func(): is_ascending = true, func(): is_ascending = false)
	_make_btn(canvas, "🎤 تحدث (ميكروفون)", Vector2(960, 630), Vector2(280, 75), _trigger_mic, func(): pass)

func _make_btn(parent: Node, title: String, pos: Vector2, sz: Vector2, on_down: Callable, on_up: Callable) -> void:
	var btn := Button.new()
	btn.text = title
	btn.position = pos
	btn.size = sz
	btn.add_theme_font_size_override("font_size", 20)
	btn.button_down.connect(on_down)
	btn.button_up.connect(on_up)
	parent.add_child(btn)

func _cycle_mode() -> void:
	if current_mode == MoveMode.ON_FOOT:
		current_mode = MoveMode.DRIVING_CAR
		status_label.text = "Didine | وضع القيادة (سيارة رياضية)"
	elif current_mode == MoveMode.DRIVING_CAR:
		current_mode = MoveMode.SPACE_FLIGHT
		status_label.text = "Didine | مركبة فضائية (طيران حر)"
	else:
		current_mode = MoveMode.ON_FOOT
		status_label.text = "Didine | وضع المشي في شوارع الجزائر"

func _trigger_mic() -> void:
	VoiceBridge.start_listening("ar-DZ")
	var res: Dictionary = VoiceBridge.evaluate_npc_command("مواطن جزائري", "وين راهي أقرب محطة بنزين؟")
	status_label.text = "NPC: " + res.get("reply", "")

func _physics_process(delta: float) -> void:
	var kb_dir: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var input_dir: Vector2 = move_vec if move_vec.length() > 0.0 else kb_dir
	var forward_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	match current_mode:
		MoveMode.ON_FOOT:
			if not is_on_floor():
				velocity.y -= 18.0 * delta
			elif is_ascending:
				velocity.y = 8.0
			velocity.x = forward_dir.x * run_speed
			velocity.z = forward_dir.z * run_speed

		MoveMode.DRIVING_CAR:
			if not is_on_floor():
				velocity.y -= 22.0 * delta
			velocity.x = lerpf(velocity.x, forward_dir.x * car_max_speed, 2.5 * delta)
			velocity.z = lerpf(velocity.z, forward_dir.z * car_max_speed, 2.5 * delta)

		MoveMode.SPACE_FLIGHT:
			var up_val: float = 1.0 if is_ascending else 0.0
			var target_vel: Vector3 = (forward_dir + Vector3.UP * up_val).normalized() * space_thrust
			velocity = velocity.lerp(target_vel, 2.0 * delta)

	move_and_slide()
	FloatingOrigin.update_player_position(self)
