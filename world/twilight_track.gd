class_name TwilightTrack
extends Node3D
## The public arc-length coordinates describe the same flat surface used by the race simulation.

const CONTROL_POINTS := [
	Vector2(0, 0), Vector2(118, 0), Vector2(205, -14), Vector2(272, -63),
	Vector2(305, -140), Vector2(315, -226), Vector2(286, -286), Vector2(254, -288),
	Vector2(232, -258), Vector2(231, -204), Vector2(207, -174), Vector2(158, -161),
	Vector2(115, -176), Vector2(75, -222), Vector2(23, -247), Vector2(-34, -227),
	Vector2(-82, -176), Vector2(-145, -160), Vector2(-213, -174), Vector2(-269, -143),
	Vector2(-286, -87), Vector2(-260, -29), Vector2(-203, -6), Vector2(-119, 0),
]
const MAP_SCALE := 1.1
const SAMPLE_STEP := 1.45
const GRID_SIZE := 32.0
const Scenery = preload("res://world/twilight_scenery.gd")

var length: float
var points := PackedVector3Array()
var checkpoints := PackedFloat32Array()

var _step: float
var _tangents := PackedVector3Array()
var _segment_vectors := PackedVector3Array()
var _segment_lengths_squared := PackedFloat32Array()
var _grid: Dictionary = {}
var _scenery_built := false


func _init() -> void:
	_bake_centerline()


func _bake_centerline() -> void:
	var dense := PackedVector3Array()
	var arc := PackedFloat32Array()
	var previous := Vector3.ZERO
	var arc_length := 0.0
	dense.append(previous)
	arc.append(arc_length)

	var control_count := CONTROL_POINTS.size()
	for segment in control_count:
		var a: Vector2 = CONTROL_POINTS[posmod(segment - 1, control_count)]
		var b: Vector2 = CONTROL_POINTS[segment]
		var c: Vector2 = CONTROL_POINTS[(segment + 1) % control_count]
		var d: Vector2 = CONTROL_POINTS[(segment + 2) % control_count]
		for sample in range(1, 49):
			var t := float(sample) / 48.0
			var curve := 0.5 * ((2.0 * b) + (-a + c) * t
				+ (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
				+ (-a + 3.0 * b - 3.0 * c + d) * t * t * t)
			var point := MAP_SCALE * Vector3(curve.x, 0.0, curve.y)
			arc_length += point.distance_to(previous)
			dense.append(point)
			arc.append(arc_length)
			previous = point

	length = arc_length
	var count := ceili(length / SAMPLE_STEP)
	_step = length / float(count)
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
		_segment_lengths_squared.append(segment_vector.length_squared())
		_tangents.append((points[(index + 1) % count] - points[posmod(index - 1, count)]).normalized())
		var key := _cell_for(points[index])
		if not _grid.has(key):
			_grid[key] = PackedInt32Array()
		var cell: PackedInt32Array = _grid[key]
		cell.append(index)
		_grid[key] = cell

	checkpoints = PackedFloat32Array([152.0, 368.0, 582.0, 795.0, 994.0, 1227.0, 1452.0, 1638.0])


func position_at(distance: float) -> Vector3:
	var scaled := fposmod(distance, length) / _step
	var index := floori(scaled) % points.size()
	return points[index].lerp(points[(index + 1) % points.size()], scaled - floorf(scaled))


func forward_at(distance: float) -> Vector3:
	var scaled := fposmod(distance, length) / _step
	var index := floori(scaled) % points.size()
	return _tangents[index].lerp(_tangents[(index + 1) % points.size()], scaled - floorf(scaled)).normalized()


func canyon_taper_at(distance: float) -> float:
	var distance_in_lap := fposmod(distance, length)
	return smoothstep(399.0, 481.0, distance_in_lap) * (1.0 - smoothstep(638.0, 714.0, distance_in_lap))


func half_width_at(distance: float) -> float:
	return lerpf(9.5, 7.7, canyon_taper_at(distance))


func shoulder_width_at(distance: float) -> float:
	var distance_in_lap := fposmod(distance, length)
	var open_country := smoothstep(82.0, 181.0, distance_in_lap) \
		* (1.0 - smoothstep(1440.0, 1559.0, distance_in_lap))
	return lerpf(4.0, 4.7, open_country)


func grid_position(slot: int) -> Vector2:
	var column := slot % 3
	var row := floori(float(slot) / 3.0)
	var distance := -6.2 - float(row) * 7.7 - float(column) * 1.25
	var lateral := float(column - 1) * half_width_at(distance) * 0.4
	return Vector2(distance, lateral)


func project(where: Vector3, hint: float = -1.0, search_steps: int = 18) -> Vector2:
	var target := Vector3(where.x, 0.0, where.z)
	var count := points.size()
	var best_sq := INF
	var best_index := 0
	var best_fraction := 0.0

	if hint >= 0.0:
		var center := floori(fposmod(hint, length) / _step)
		for delta in range(-search_steps, search_steps + 1):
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
		if best_sq < reach * reach and offset < search_steps - 1:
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


func _project_segment(target: Vector3, index: int) -> Vector2:
	var offset := target - points[index]
	var edge := _segment_vectors[index]
	var fraction := clampf(offset.dot(edge) / _segment_lengths_squared[index], 0.0, 1.0)
	return Vector2(fraction, (offset - edge * fraction).length_squared())


func _projection_result(target: Vector3, index: int, fraction: float) -> Vector2:
	var distance := fposmod((float(index) + fraction) * _step, length)
	var right := forward_at(distance).cross(Vector3.UP)
	var closest := points[index] + _segment_vectors[index] * fraction
	return Vector2(distance, (target - closest).dot(right))


func _cell_for(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / GRID_SIZE), floori(point.z / GRID_SIZE))


func build_visuals() -> void:
	if _scenery_built:
		return
	_scenery_built = true
	Scenery.new().build(self)
