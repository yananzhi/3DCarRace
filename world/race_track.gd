class_name RaceTrack
extends Node3D
## Race distance and lateral offsets use the horizontal centerline. Surface poses include its elevation.

const SAMPLE_STEP := 1.45
const GRID_SIZE := 32.0
const REFILL_LANES := [-3.2, 0.0, 3.2]

var length: float
var points := PackedVector3Array()
var checkpoints := PackedFloat32Array()
# A mandatory refill is a checkpoint, private to each racer. It never despawns.
var nitro_gates := PackedFloat32Array()
var has_elevation := false
var tire_contact_enabled := false
# Low flight remains constrained to the road. Air routes have their own gates
# and rejoin the main road before the next shared checkpoint.
var flight_zones: Array[Vector2] = []
var flight_ceiling := 0.0
var flight_seconds := 0.0
var air_routes: Array = []
var free_flight := false
var flight_bounds := Rect2()

func flight_left(station: float) -> float:
	for zone in flight_zones:
		if station >= zone.x and station < zone.y:
			return zone.y - station
	return 0.0

func has_takeoff_room(station: float, speed: float) -> bool:
	# Leave a short climb plus the 1.6 s descent before a low obstacle.
	return flight_left(station) >= maxf(50.0, speed) * 2.6

func air_route_at(station: float, next_gate: int) -> int:
	for i in air_routes.size():
		var along: float = station - air_routes[i].entry
		if along >= 0.0 and along < 45.0 and next_gate == air_routes[i].checkpoint + 1:
			return i
	return -1

func approaching_air_route(station: float) -> int:
	for i in air_routes.size():
		var remaining: float = air_routes[i].entry - station
		if remaining >= 0.0 and remaining <= 270.0:
			return i
	return -1

func flight_obstructed(_at: Vector3, _span: float) -> bool:
	return false

# The ordinary road projection can fall back to scanning the entire circuit.
# During free flight we only need a landing surface beside the vehicle.
func landing_surface(at: Vector3) -> Vector2:
	var cell := _cell_for(at)
	var closest := 16.0 * 16.0
	var result := Vector2(-1, 0)
	for x in range(-1, 2):
		for z in range(-1, 2):
			var key := cell + Vector2i(x, z)
			if not _grid.has(key):
				continue
			for index in _grid[key]:
				var floor_point := Vector3(at.x, points[index].y, at.z)
				var projection := _project_segment(floor_point, index)
				if projection.y < closest:
					closest = projection.y
					result = _projection_result(floor_point, index, projection.x)
	return result

var _step: float
var _hint_step_scale := 1.0
var _tangents := PackedVector3Array()
var _surface_tangents := PackedVector3Array()
var _segment_vectors := PackedVector3Array()
var _segment_lengths_squared := PackedFloat32Array()
var _grid: Dictionary = {}
var _scenery_built := false


func _bake_centerline(control_points: Array, map_scale: float = 1.0) -> void:
	var knots := PackedVector3Array()
	has_elevation = control_points[0] is Vector3
	for point: Variant in control_points:
		knots.append(point if has_elevation else Vector3(point.x, 0.0, point.y))
	var dense := PackedVector3Array()
	var arc := PackedFloat32Array()
	var previous := map_scale * knots[0]
	var arc_length := 0.0
	dense.append(previous)
	arc.append(arc_length)

	var control_count := knots.size()
	for segment in control_count:
		var a := knots[posmod(segment - 1, control_count)]
		var b := knots[segment]
		var c := knots[(segment + 1) % control_count]
		var d := knots[(segment + 2) % control_count]
		for sample in range(1, 49):
			var t := float(sample) / 48.0
			var curve := 0.5 * ((2.0 * b) + (-a + c) * t
				+ (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
				+ (-a + 3.0 * b - 3.0 * c + d) * t * t * t)
			var point := map_scale * curve
			arc_length += Vector2(point.x - previous.x, point.z - previous.z).length()
			dense.append(point)
			arc.append(arc_length)
			previous = point

	_bake_sampled_centerline(dense, arc, arc_length)


func _bake_sampled_centerline(dense: PackedVector3Array, arc: PackedFloat32Array,
		total_length: float, maximum_step := SAMPLE_STEP) -> void:
	length = total_length
	points.clear()
	_tangents.clear()
	_surface_tangents.clear()
	_segment_vectors.clear()
	_segment_lengths_squared.clear()
	_grid.clear()
	var count := ceili(length / maximum_step)
	_step = length / float(count)
	_hint_step_scale = SAMPLE_STEP / _step if maximum_step < SAMPLE_STEP else 1.0
	var bracket := 1
	for index in count:
		var distance := float(index) * _step
		while arc[bracket] < distance:
			bracket += 1
		var fraction := inverse_lerp(arc[bracket - 1], arc[bracket], distance)
		points.append(dense[bracket - 1].lerp(dense[bracket], fraction))

	for index in count:
		var segment_vector := points[(index + 1) % count] - points[index]
		_segment_vectors.append(segment_vector)
		_segment_lengths_squared.append(Vector2(segment_vector.x, segment_vector.z).length_squared())
		var tangent := points[(index + 1) % count] - points[posmod(index - 1, count)]
		_tangents.append(Vector3(tangent.x, 0.0, tangent.z).normalized())
		_surface_tangents.append(tangent.normalized())
		var key := _cell_for(points[index])
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var cell: PackedInt32Array = _grid[key]
		cell.append(index)
		_grid[key] = cell


func position_at(distance: float) -> Vector3:
	var scaled := fposmod(distance, length) / _step
	var index := floori(scaled) % points.size()
	return points[index].lerp(points[(index + 1) % points.size()], scaled - floorf(scaled))


func forward_at(distance: float) -> Vector3:
	var scaled := fposmod(distance, length) / _step
	var index := floori(scaled) % points.size()
	return _tangents[index].lerp(_tangents[(index + 1) % points.size()], scaled - floorf(scaled)).normalized()


func surface_forward_at(distance: float) -> Vector3:
	var scaled := fposmod(distance, length) / _step
	var index := floori(scaled) % points.size()
	return _surface_tangents[index].lerp(_surface_tangents[(index + 1) % points.size()], scaled - floorf(scaled)).normalized()


func surface_basis_at(distance: float, yaw: float) -> Basis:
	var tangent := surface_forward_at(distance)
	var up := tangent.cross(Vector3.UP).cross(tangent).normalized()
	var facing := Vector3(-sin(yaw), 0.0, -cos(yaw))
	facing.y = -facing.dot(up) / up.y
	facing = facing.normalized()
	return Basis(facing.cross(up), up, -facing)


func half_width_at(_distance: float) -> float:
	return 9.5


func shoulder_width_at(_distance: float) -> float:
	return 4.0


func shoulder_width_at_side(distance: float, _side: float) -> float:
	return shoulder_width_at(distance)


func grid_position(slot: int) -> Vector2:
	var column := slot % 3
	var row := floori(float(slot) / 3.0)
	var distance := -6.2 - float(row) * 7.7 - float(column) * 1.25
	var lateral := float(column - 1) * half_width_at(distance) * 0.4
	return Vector2(distance, lateral)


func project(where: Vector3, hint: float = -1.0, search_steps: int = 18) -> Vector2:
	var target := where if has_elevation else Vector3(where.x, 0.0, where.z)
	var count := points.size()
	var best_sq := INF
	var best_index := 0
	var best_fraction := 0.0

	if hint >= 0.0:
		# Keep existing callers' search distances when a track uses denser geometry.
		var window := ceili(float(search_steps) * _hint_step_scale)
		var center := floori(fposmod(hint, length) / _step)
		for delta in range(-window, window + 1):
			var index := posmod(center + delta, count)
			var projection := _project_segment(target, index)
			if projection.y < best_sq:
				best_sq = projection.y
				best_index = index
				best_fraction = projection.x
		# A close solution in the middle of the hint window belongs to the same road.
		var offset := mini(posmod(best_index - center, count), posmod(center - best_index, count))
		# Include the wider shoulder in the local search envelope.
		var reach := half_width_at(hint) + shoulder_width_at(hint) + 1.5
		if best_sq < reach * reach and offset < window - 1:
			return _projection_result(target, best_index, best_fraction)

	var key := _cell_for(target)
	for z in range(-1, 2):
		for x in range(-1, 2):
			var neighbor := key + Vector2i(x, z)
			if not _grid.has(neighbor):
				continue
			var entries: PackedInt32Array = _grid[neighbor]
			for index in entries:
				var projection := _project_segment(target, index)
				if projection.y < best_sq:
					best_sq = projection.y
					best_index = index
					best_fraction = projection.x

	# Remote points may have no nearby cell, or be nearer to a segment just beyond it.
	if best_sq >= (GRID_SIZE - SAMPLE_STEP) * (GRID_SIZE - SAMPLE_STEP):
		for index in count:
			var projection := _project_segment(target, index)
			if projection.y < best_sq:
				best_sq = projection.y
				best_index = index
				best_fraction = projection.x

	return _projection_result(target, best_index, best_fraction)


func project_near(where: Vector3, station: float, reach: float) -> Vector2:
	# A tire belongs to the same stretch of road as its car, even beside a return arm.
	var target := where if has_elevation else Vector3(where.x, 0.0, where.z)
	var count := points.size()
	var center := floori(fposmod(station, length) / _step)
	var window := ceili(reach / _step)
	var best_index := center
	var best := Vector2(0.0, INF)
	for delta in range(-window, window + 1):
		var index := posmod(center + delta, count)
		var part := _project_segment(target, index)
		if part.y < best.y:
			best = part
			best_index = index
	return _projection_result(target, best_index, best.x)


func _project_segment(target: Vector3, index: int) -> Vector2:
	var offset := target - points[index]
	var edge := _segment_vectors[index]
	var fraction := clampf((offset.x * edge.x + offset.z * edge.z) / _segment_lengths_squared[index], 0.0, 1.0)
	return Vector2(fraction, (offset - edge * fraction).length_squared())


func _projection_result(target: Vector3, index: int, fraction: float) -> Vector2:
	var distance := fposmod((float(index) + fraction) * _step, length)
	var right := forward_at(distance).cross(Vector3.UP)
	var closest := points[index] + _segment_vectors[index] * fraction
	return Vector2(distance, (target - closest).dot(right))


func _cell_for(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / GRID_SIZE), floori(point.z / GRID_SIZE))


func build_visuals(quality: int) -> void:
	if _scenery_built:
		return
	_scenery_built = true
	_build_visuals(quality)


func _build_visuals(quality: int) -> void:
	DuskLighting.environment(self, false, quality)
