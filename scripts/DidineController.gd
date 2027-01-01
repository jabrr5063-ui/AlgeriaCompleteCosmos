class_name DidinePlayerController
extends CharacterBody3D

enum MoveMode { ON_FOOT, DRIVING_CAR, SPACE_FLIGHT }

@export var run_speed: float = 16.0
@export var car_max_speed: float = 85.0
@export var space_thrust: float = 380.0

var current_mode: MoveMode = MoveMode.ON_FOOT
var move_vec: Vector2 = Vector2.ZERO
var turn_dir: float = 0.0
var is_ascending: bool = false
var wilaya_idx: int = 0

var didine_rig: Node3D
var car_rig: Node3D
var ship_rig: Node3D
var status_label: Label

const WILAYAS: Array = [
	{"name": "16 - الجزائر العاصمة", "lat": 36.7538, "lon": 3.0588},
	{"name": "31 - وهران", "lat": 35.6971, "lon": -0.6308},
	{"name": "25 - قسنطينة", "lat": 36.3650, "lon": 6.6147},
	{"name": "23 - عنابة", "lat": 36.9000, "lon": 7.7667},
	{"name": "19 - سطيف", "lat": 36.1911, "lon": 5.4137},
	{"name": "11 - تمنراست (الصحراء)", "lat": 22.7850, "lon": 5.5228},
	{"name": "47 - غرداية", "lat": 32.4909, "lon": 3.6735},
	{"name": "15 - تيزي وزو", "lat": 36.7118, "lon": 4.0459}
]

func _ready() -> void:
	_build_3d_models()
	_update_active_model()
	_build_responsive_hud()

func _build_3d_models() -> void:
	# 1. مجسم البطل ديدين كانون 16 (رأس، نظارات شمسية، سترة ستريت وير)
	didine_rig = Node3D.new()
	var torso := _make_box_part(Vector3(0.55, 0.75, 0.3), Vector3(0, 0.1, 0), Color(0.08, 0.08, 0.10))
	var legs := _make_box_part(Vector3(0.48, 0.75, 0.26), Vector3(0, -0.65, 0), Color(0.12, 0.18, 0.35))
	var head := _make_box_part(Vector3(0.32, 0.34, 0.32), Vector3(0, 0.68, 0), Color(0.78, 0.58, 0.44))
	var hair := _make_box_part(Vector3(0.34, 0.12, 0.34), Vector3(0, 0.86, 0), Color(0.05, 0.05, 0.05))
	var glasses := _make_box_part(Vector3(0.30, 0.08, 0.06), Vector3(0, 0.70, -0.17), Color(0.02, 0.02, 0.02))
	didine_rig.add_child(torso)
	didine_rig.add_child(legs)
	didine_rig.add_child(head)
	didine_rig.add_child(hair)
	didine_rig.add_child(glasses)
	add_child(didine_rig)

	# 2. مجسم السيارة الرياضية (Forza Style)
	car_rig = Node3D.new()
	var chassis := _make_box_part(Vector3(2.0, 0.65, 4.4), Vector3(0, -0.35, 0), Color(0.85, 0.12, 0.15))
	var cabin := _make_box_part(Vector3(1.65, 0.55, 2.1), Vector3(0, 0.22, 0.2), Color(0.08, 0.08, 0.1))
	car_rig.add_child(chassis)
	car_rig.add_child(cabin)
	add_child(car_rig)

	# 3. مجسم المركبة الفضائية (Cosmos Shuttle)
	ship_rig = Node3D.new()
	var hull := _make_box_part(Vector3(1.8, 0.8, 5.5), Vector3(0, 0, 0), Color(0.92, 0.94, 0.98))
	var wings := _make_box_part(Vector3(6.2, 0.15, 2.2), Vector3(0, -0.1, 0.6), Color(0.15, 0.35, 0.75))
	ship_rig.add_child(hull)
	ship_rig.add_child(wings)
	add_child(ship_rig)

func _make_box_part(sz: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	b.material = mat
	m.mesh = b
	m.position = pos
	return m

func _update_active_model() -> void:
	didine_rig.visible = (current_mode == MoveMode.ON_FOOT)
	car_rig.visible = (current_mode == MoveMode.DRIVING_CAR)
	ship_rig.visible = (current_mode == MoveMode.SPACE_FLIGHT)

func _build_responsive_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(root)

	status_label = Label.new()
	status_label.position = Vector2(20, 16)
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.text = "Didine Canon 16 | 16 - الجزائر العاصمة | مشي"
	root.add_child(status_label)

	# أزرار الحركة (أسفل يسار الشاشة)
	var left_pad := Control.new()
	left_pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	left_pad.position = Vector2(20, -250)
	root.add_child(left_pad)

	_add_btn(left_pad, "▲", Vector2(85, 0), Vector2(75, 75), func(): move_vec.y = -1.0, func(): move_vec.y = 0.0)
	_add_btn(left_pad, "▼", Vector2(85, 155), Vector2(75, 75), func(): move_vec.y = 1.0, func(): move_vec.y = 0.0)
	_add_btn(left_pad, "◄", Vector2(5, 78), Vector2(75, 75), func(): move_vec.x = -1.0, func(): move_vec.x = 0.0)
	_add_btn(left_pad, "►", Vector2(165, 78), Vector2(75, 75), func(): move_vec.x = 1.0, func(): move_vec.x = 0.0)

	# أزرار التحكم والكاميرا والميكروفون (أسفل يمين الشاشة)
	var right_pad := Control.new()
	right_pad.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_pad.position = Vector2(-310, -330)
	root.add_child(right_pad)

	_add_btn(right_pad, "↺ نظر يسار", Vector2(0, 0), Vector2(140, 65), func(): turn_dir = 1.0, func(): turn_dir = 0.0)
	_add_btn(right_pad, "نظر يمين ↻", Vector2(150, 0), Vector2(140, 65), func(): turn_dir = -1.0, func(): turn_dir = 0.0)
	_add_btn(right_pad, "🚗 مشي / سيارة / فضاء", Vector2(0, 75), Vector2(290, 65), _cycle_mode, func(): pass)
	_add_btn(right_pad, "🗺️ تغيير الولاية (58 ولاية)", Vector2(0, 150), Vector2(290, 65), _next_wilaya, func(): pass)
	_add_btn(right_pad, "⬆️ صعود / قفز / دخول", Vector2(0, 225), Vector2(140, 70), func(): is_ascending = true, func(): is_ascending = false)
	_add_btn(right_pad, "🎤 ميكروفون", Vector2(150, 225), Vector2(140, 70), _trigger_mic, func(): pass)

func _add_btn(parent: Node, title: String, pos: Vector2, sz: Vector2, on_down: Callable, on_up: Callable) -> void:
	var btn := Button.new()
	btn.text = title
	btn.position = pos
	btn.size = sz
	btn.add_theme_font_size_override("font_size", 18)
	btn.button_down.connect(on_down)
	btn.button_up.connect(on_up)
	parent.add_child(btn)

func _cycle_mode() -> void:
	if current_mode == MoveMode.ON_FOOT:
		current_mode = MoveMode.DRIVING_CAR
		status_label.text = "Didine | سيارة رياضية (Forza Physics)"
	elif current_mode == MoveMode.DRIVING_CAR:
		current_mode = MoveMode.SPACE_FLIGHT
		status_label.text = "Didine | مركبة فضائية (انطلق نحو الكواكب!)"
	else:
		current_mode = MoveMode.ON_FOOT
		status_label.text = "Didine | مشي حر في الشوارع"
	_update_active_model()

func _next_wilaya() -> void:
	wilaya_idx = (wilaya_idx + 1) % WILAYAS.size()
	var w: Dictionary = WILAYAS[wilaya_idx]
	var streamer := get_parent().get_node_or_null("WorldStreamer") as WorldStreamer
	if streamer != null:
		streamer.force_clear_and_reload(w["lat"], w["lon"])
	status_label.text = "تم الانتقال إلى: " + w["name"]

func _trigger_mic() -> void:
	VoiceBridge.start_listening("ar-DZ")
	var res: Dictionary = VoiceBridge.evaluate_npc_command("مواطن جزائري", "وين راهي أقرب محطة بنزين؟")
	status_label.text = "🎤 رد المواطن: " + res.get("reply", "")

func _physics_process(delta: float) -> void:
	if turn_dir != 0.0:
		rotate_y(turn_dir * 2.2 * delta)

	var kb_dir: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var input_dir: Vector2 = move_vec if move_vec.length() > 0.0 else kb_dir
	var forward_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	match current_mode:
		MoveMode.ON_FOOT:
			if not is_on_floor():
				velocity.y -= 18.0 * delta
			elif is_ascending:
				velocity.y = 9.0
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
