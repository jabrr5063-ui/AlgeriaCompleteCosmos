class_name FloatingOriginSystem
extends Node

# إحداثيات البداية: الجزائر العاصمة (36.7538° N, 3.0588° E)
var origin_lat: float = 36.7538
var origin_lon: float = 3.0588
var origin_alt: float = 0.0

const METERS_PER_DEG_LAT: float = 111132.92
const SHIFT_THRESHOLD: float = 1000.0

signal origin_shifted(delta_offset: Vector3)

func gps_to_local(lat: float, lon: float, alt: float = 0.0) -> Vector3:
	var meters_per_deg_lon: float = 111412.84 * cos(deg_to_rad(origin_lat))
	var dx: float = (lon - origin_lon) * meters_per_deg_lon
	var dz: float = -(lat - origin_lat) * METERS_PER_DEG_LAT
	var dy: float = alt - origin_alt
	return Vector3(dx, dy, dz)

func local_to_gps(pos: Vector3) -> Vector3:
	var meters_per_deg_lon: float = 111412.84 * cos(deg_to_rad(origin_lat))
	var lat: float = origin_lat - (pos.z / METERS_PER_DEG_LAT)
	var lon: float = origin_lon + (pos.x / meters_per_deg_lon)
	var alt: float = origin_alt + pos.y
	return Vector3(lat, lon, alt)

func update_player_position(player_node: Node3D) -> void:
	if player_node == null:
		return
	var pos: Vector3 = player_node.global_position
	if Vector2(pos.x, pos.z).length() > SHIFT_THRESHOLD:
		var gps: Vector3 = local_to_gps(pos)
		origin_lat = gps.x
		origin_lon = gps.y
		var shift: Vector3 = Vector3(pos.x, 0.0, pos.z)
		player_node.global_position -= shift
		origin_shifted.emit(shift)
