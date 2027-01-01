class_name WorldStreamer
extends Node3D

const CHUNK_SIZE_DEG: float = 0.01
const VIEW_RADIUS_CHUNKS: int = 2  # ~2.5 كم مدى الرؤية حول اللاعب
const DB_PATH: String = "res://data/algeria_national_tiles.bin"

var chunk_index: Dictionary = {}
var loaded_chunks: Dictionary = {}
var db_file: FileAccess = null

var road_material: StandardMaterial3D
var building_material: StandardMaterial3D

func _ready() -> void:
	_init_materials()
	_load_spatial_index()

func _init_materials() -> void:
	road_material = StandardMaterial3D.new()
	road_material.albedo_color = Color(0.15, 0.15, 0.17)
	
	building_material = StandardMaterial3D.new()
	building_material.albedo_color = Color(0.92, 0.90, 0.85) # طلاء أبيض جزائري تقليدي

func _load_spatial_index() -> void:
	if not FileAccess.file_exists(DB_PATH):
		push_warning("Algeria spatial DB not found yet at: " + DB_PATH)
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

	# تفريغ الخلايا البعيدة للحفاظ على 60-120 FPS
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

	while db_file.get_position() < end_pos:
		var rec_type: int = db_file.get_8()
		if rec_type == 1: # طريق
			var road_class: int = db_file.get_8()
			var count: int = db_file.get_16()
			var width: float = 12.0 if road_class == 2 else 7.0
			var pts: PackedVector3Array = []
			for p in range(count):
				var lat: float = db_file.get_float()
				var lon: float = db_file.get_float()
				pts.append(FloatingOrigin.gps_to_local(lat, lon, 0.05))
			_append_road_ribbon(st_roads, pts, width)
		elif rec_type == 2: # مبنى
			var levels: int = db_file.get_8()
			var count: int = db_file.get_16()
			var name_len: int = db_file.get_8()
			var _bname: String = db_file.get_buffer(name_len).get_string_from_utf8()
			var pts: PackedVector3Array = []
			for p in range(count):
				var lat: float = db_file.get_float()
				var lon: float = db_file.get_float()
				pts.append(FloatingOrigin.gps_to_local(lat, lon, 0.0))
			_spawn_building_box(container, pts, float(levels) * 3.2)
		elif rec_type == 3: # نقطة اهتمام (محطة وقود / مقهى)
			var _lat: float = db_file.get_float()
			var _lon: float = db_file.get_float()
			var slen: int = db_file.get_8()
			var _tag: String = db_file.get_buffer(slen).get_string_from_utf8()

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
	var size := Vector3(max(4.0, max_v.x - min_v.x), height, max(4.0, max_v.z - min_v.z))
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
