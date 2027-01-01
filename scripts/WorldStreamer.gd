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

@onready var player: Node3D = get_parent().get_node_or_null("DidinePlayer")

func _ready() -> void:
	_init_materials()
	_spawn_base_ground()
	_load_spatial_index()
	update_streaming(Vector3(FloatingOrigin.origin_lat, FloatingOrigin.origin_lon, 0.0))

func _process(_delta: float) -> void:
	if player != null:
		var gps: Vector3 = FloatingOrigin.local_to_gps(player.global_position)
		update_streaming(gps)

func _init_materials() -> void:
	road_material = StandardMaterial3D.new()
	road_material.albedo_color = Color(0.14, 0.14, 0.16)
	
	building_material = StandardMaterial3D.new()
	building_material.albedo_color = Color(0.94, 0.92, 0.88)
	
	ground_material = StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.28, 0.36, 0.24)

func _spawn_base_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "AlgeriaBaseGround"
	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20000.0, 20000.0)
	mesh_inst.mesh = plane
	mesh_inst.material_override = ground_material
	var col := CollisionShape3D.new()
	var shape := WorldBoundaryShape3D.new()
	col.shape = shape
	ground.add_child(mesh_inst)
	ground.add_child(col)
	add_child(ground)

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

	while db_file.get_position() < end_pos:
		var rec_type: int = db_file.get_8()
		if rec_type == 1:
			var road_class: int = db_file.get_8()
			var count: int = db_file.get_16()
			var width: float = 12.0 if road_class == 2 else 7.0
			var pts: PackedVector3Array = []
			for p in range(count):
				var lat: float = db_file.get_float()
				var lon: float = db_file.get_float()
				pts.append(FloatingOrigin.gps_to_local(lat, lon, 0.08))
			if pts.size() >= 2:
				_append_road_ribbon(st_roads, pts, width)
				has_roads = true
		elif rec_type == 2:
			var levels: int = db_file.get_8()
			var count: int = db_file.get_16()
			var name_len: int = db_file.get_8()
			var _bname: String = db_file.get_buffer(name_len).get_string_from_utf8()
			var pts: PackedVector3Array = []
			for p in range(count):
				var lat: float = db_file.get_float()
				var lon: float = db_file.get_float()
				pts.append(FloatingOrigin.gps_to_local(lat, lon, 0.0))
			_spawn_building_box(container, pts, float(levels) * 3.5)
		elif rec_type == 3:
			var _lat: float = db_file.get_float()
			var _lon: float = db_file.get_float()
			var slen: int = db_file.get_8()
			var _tag: String = db_file.get_buffer(slen).get_string_from_utf8()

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

func _spawn_building_box(parent: Node3D, pts: PackedVector3Array, height: float) -> void:
	if pts.is_empty():
		return
	var min_v: Vector3 = pts[0]
	var max_v: Vector3 = pts[0]
	for p in pts:
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	var size := Vector3(max(5.0, max_v.x - min_v.x), height, max(5.0, max_v.z - min_v.z))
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
	parent.add_child(body)
