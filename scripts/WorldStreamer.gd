class_name WorldStreamer
extends Node3D

const CHUNK_SIZE_DEG: float = 0.01
const VIEW_RADIUS_CHUNKS: int = 2
const DB_PATH: String = "res://data/algeria_national_tiles.bin"

var chunk_index: Dictionary = {}
var loaded_chunks: Dictionary = {}
var db_file: FileAccess = null

var road_material: StandardMaterial3D
var building_material: StandardMaterial3D
var ground_material: StandardMaterial3D
var door_material: StandardMaterial3D
var npc_material: StandardMaterial3D

@onready var player: Node3D = get_parent().get_node_or_null("DidinePlayer")
@onready var world_env: WorldEnvironment = get_parent().get_node_or_null("WorldEnvironment")

func _ready() -> void:
	_init_materials()
	_spawn_base_ground()
	_spawn_cosmos_planets()
	_load_spatial_index()
	update_streaming(Vector3(FloatingOrigin.origin_lat, FloatingOrigin.origin_lon, 0.0))

func _process(_delta: float) -> void:
	if player != null:
		var gps: Vector3 = FloatingOrigin.local_to_gps(player.global_position)
		update_streaming(gps)
		_update_atmosphere_by_altitude(player.global_position.y)

func _update_atmosphere_by_altitude(alt: float) -> void:
	if world_env == null or world_env.environment == null:
		return
	var sky_mat := world_env.environment.sky.sky_material as ProceduralSkyMaterial
	if sky_mat == null:
		return
	var space_factor: float = clampf((alt - 300.0) / 1500.0, 0.0, 1.0)
	sky_mat.sky_top_color = Color(0.18, 0.45, 0.85).lerp(Color(0.01, 0.01, 0.03), space_factor)
	sky_mat.sky_horizon_color = Color(0.65, 0.78, 0.92).lerp(Color(0.03, 0.04, 0.10), space_factor)

func _init_materials() -> void:
	road_material = StandardMaterial3D.new()
	road_material.albedo_color = Color(0.10, 0.10, 0.12)

	building_material = StandardMaterial3D.new()
	building_material.albedo_color = Color(0.93, 0.91, 0.87)

	ground_material = StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.26, 0.33, 0.22)

	door_material = StandardMaterial3D.new()
	door_material.albedo_color = Color(0.12, 0.35, 0.65) # أبواب زرقاء جزائرية قابلة للدخول

	npc_material = StandardMaterial3D.new()
	npc_material.albedo_color = Color(0.85, 0.25, 0.20)

func _spawn_base_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "AlgeriaBaseGround"
	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40000.0, 40000.0)
	mesh_inst.mesh = plane
	mesh_inst.material_override = ground_material
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(mesh_inst)
	ground.add_child(col)
	add_child(ground)

func _spawn_cosmos_planets() -> void:
	var planets: Array = [
		{"pos": Vector3(0, 3500, -4000), "rad": 600.0, "col": Color(0.85, 0.45, 0.25)},
		{"pos": Vector3(4500, 5000, -6000), "rad": 900.0, "col": Color(0.25, 0.65, 0.90)},
		{"pos": Vector3(-5000, 6500, -5000), "rad": 1100.0, "col": Color(0.75, 0.30, 0.85)}
	]
	for p_info in planets:
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = p_info["rad"]
		s.height = p_info["rad"] * 2.0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = p_info["col"]
		mat.emission_enabled = true
		mat.emission = p_info["col"] * 0.3
		s.material = mat
		m.mesh = s
		m.position = p_info["pos"]
		add_child(m)

func _load_spatial_index() -> void:
	if not FileAccess.file_exists(DB_PATH):
		return
	db_file = FileAccess.open(DB_PATH, FileAccess.READ)
	var magic: String = db_file.get_buffer(8).get_string_from_ascii()
	if magic != "DZCOSMOS":
		return
	var _version: int = db_file.get_32()
	var num_chunks: int = db_file.get_32()
	for i in range(num_chunks):
		var gx: int = db_file.get_32()
		var gy: int = db_file.get_32()
		var offset: int = db_file.get_64()
		var size: int = db_file.get_32()
		chunk_index[Vector2i(gx, gy)] = [offset, size]

func force_clear_and_reload(new_lat: float, new_lon: float) -> void:
	for key in loaded_chunks.keys():
		loaded_chunks[key].queue_free()
	loaded_chunks.clear()
	FloatingOrigin.origin_lat = new_lat
	FloatingOrigin.origin_lon = new_lon
	if player != null:
		player.global_position = Vector3(0.0, 2.5, 0.0)
	update_streaming(Vector3(new_lat, new_lon, 0.0))

func update_streaming(player_gps: Vector3) -> void:
	var center_gx: int = int(floor(player_gps.y / CHUNK_SIZE_DEG))
	var center_gy: int = int(floor(player_gps.x / CHUNK_SIZE_DEG))
	var needed: Dictionary = {}

	for dx in range(-VIEW_RADIUS_CHUNKS, VIEW_RADIUS_CHUNKS + 1):
		for dy in range(-VIEW_RADIUS_CHUNKS, VIEW_RADIUS_CHUNKS + 1):
			var key := Vector2i(center_gx + dx, center_gy + dy)
			needed[key] = true
			if not loaded_chunks.has(key) and chunk_index.has(key):
				_spawn_chunk(key)

	for key in loaded_chunks.keys():
		if not needed.has(key):
			loaded_chunks[key].queue_free()
			loaded_chunks.erase(key)

func _spawn_chunk(key: Vector2i) -> void:
	var container := Node3D.new()
	container.name = "Chunk_%d_%d" % [key.x, key.y]
	add_child(container)
	loaded_chunks[key] = container

	if db_file == null:
		return
	var info: Array = chunk_index[key]
	db_file.seek(info[0])
	var end_pos: int = info[0] + info[1]

	var st_roads := SurfaceTool.new()
	st_roads.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_roads: bool = false
	var npc_spawned: int = 0

	while db_file.get_position() < end_pos:
		var rec_type: int = db_file.get_8()
		if rec_type == 1:
			var road_class: int = db_file.get_8()
			var count: int = db_file.get_16()
			var width: float = 14.0 if road_class == 2 else 8.0
			var pts: PackedVector3Array = []
			for p in range(count):
				var lat: float = db_file.get_float()
				var lon: float = db_file.get_float()
				pts.append(FloatingOrigin.gps_to_local(lat, lon, 0.12))
			if pts.size() >= 2:
				_append_road_ribbon(st_roads, pts, width)
				has_roads = true
				if npc_spawned < 4:
					_spawn_street_npc(container, pts[0] + Vector3(3.0, 0.9, 0.0))
					npc_spawned += 1
		elif rec_type == 2:
			var levels: int = db_file.get_8()
			var count: int = db_file.get_16()
			var name_len: int = db_file.get_8()
			var bname: String = db_file.get_buffer(name_len).get_string_from_utf8()
			var pts: PackedVector3Array = []
			for p in range(count):
				var lat: float = db_file.get_float()
				var lon: float = db_file.get_float()
				pts.append(FloatingOrigin.gps_to_local(lat, lon, 0.0))
			_spawn_building_with_door(container, pts, float(levels) * 3.5, bname)
		elif rec_type == 3:
			var lat: float = db_file.get_float()
			var lon: float = db_file.get_float()
			var slen: int = db_file.get_8()
			var tag: String = db_file.get_buffer(slen).get_string_from_utf8()
			_spawn_poi_sign(container, FloatingOrigin.gps_to_local(lat, lon, 3.0), tag)

	if has_roads:
		st_roads.generate_normals()
		var road_mesh := MeshInstance3D.new()
		road_mesh.mesh = st_roads.commit()
		road_mesh.material_override = road_material
		container.add_child(road_mesh)

func _append_road_ribbon(st: SurfaceTool, pts: PackedVector3Array, width: float) -> void:
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var dir: Vector3 = (b - a).normalized()
		var side: Vector3 = Vector3(-dir.z, 0.0, dir.x) * (width * 0.5)
		st.add_vertex(a - side)
		st.add_vertex(a + side)
		st.add_vertex(b + side)
		st.add_vertex(a - side)
		st.add_vertex(b + side)
		st.add_vertex(b - side)

func _spawn_building_with_door(parent: Node3D, pts: PackedVector3Array, height: float, bname: String) -> void:
	if pts.is_empty():
		return
	var min_v: Vector3 = pts[0]
	var max_v: Vector3 = pts[0]
	for p in pts:
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	var size := Vector3(max(6.0, max_v.x - min_v.x), height, max(6.0, max_v.z - min_v.z))
	var center := Vector3((min_v.x + max_v.x) * 0.5, height * 0.5, (min_v.z + max_v.z) * 0.5)

	var body := StaticBody3D.new()
	body.position = center
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = building_material
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(mesh_inst)
	body.add_child(col)

	# باب قابل للدخول في واجهة المبنى
	var door := MeshInstance3D.new()
	var dbox := BoxMesh.new()
	dbox.size = Vector3(1.4, 2.4, 0.3)
	dbox.material = door_material
	door.mesh = dbox
	door.position = Vector3(0.0, -height * 0.5 + 1.2, size.z * 0.5 + 0.1)
	body.add_child(door)

	if not bname.is_empty():
		var lbl := Label3D.new()
		lbl.text = bname
		lbl.font_size = 48
		lbl.position = Vector3(0.0, -height * 0.5 + 3.0, size.z * 0.5 + 0.3)
		body.add_child(lbl)

	parent.add_child(body)

func _spawn_poi_sign(parent: Node3D, pos: Vector3, tag: String) -> void:
	var lbl := Label3D.new()
	lbl.text = tag.replace("|", " - ")
	lbl.font_size = 56
	lbl.modulate = Color(1.0, 0.85, 0.2)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = pos
	parent.add_child(lbl)

func _spawn_street_npc(parent: Node3D, pos: Vector3) -> void:
	var npc := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.75
	cap.material = npc_material
	npc.mesh = cap
	npc.position = pos
	parent.add_child(npc)
