class_name RaceMap
extends Control

var route := PackedVector2Array()
var markers: Array = []
var origin := Vector2.ZERO
var extent := Vector2.ONE
var start := Vector2.ZERO
var air_legs: Array[PackedVector2Array] = []

func set_route(track: RaceTrack) -> void:
	route.clear()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for distance in range(0, ceili(track.length), 8):
		var p := track.position_at(distance)
		var point := Vector2(p.x, p.z)
		route.append(point)
		low = low.min(point)
		high = high.max(point)
	route.append(route[0])
	origin = low
	extent = (high - low).max(Vector2.ONE)
	start = route[0]
	air_legs.clear()
	for lane in track.air_routes:
		var leg := PackedVector2Array([Vector2(lane.origin.x, lane.origin.z)])
		for gate: Vector3 in lane.gates:
			leg.append(Vector2(gate.x, gate.z))
		var end: Vector3 = lane.point(lane.length)
		leg.append(Vector2(end.x, end.z))
		air_legs.append(leg)

func _draw() -> void:
	if route.is_empty():
		return
	var fit := minf((size.x - 19.0) / extent.x, (size.y - 14.0) / extent.y)
	var top_left := (size - extent * fit) * 0.5
	var points := PackedVector2Array()
	for p: Vector2 in route:
		points.append(top_left + (p - origin) * fit)
	draw_polyline(points, Color("#22202a"), 8.0, true)
	draw_polyline(points, Color("#c8aeb8"), 3.0, true)
	for leg in air_legs:
		for i in range(1, leg.size()):
			draw_dashed_line(top_left + (leg[i-1] - origin) * fit, top_left + (leg[i] - origin) * fit, RaceUI.ICE, 1.6, 3.0)
	var line := top_left + (start - origin) * fit
	draw_rect(Rect2(line - Vector2(4, 3), Vector2(8, 6)), RaceUI.AMBER)
	for marker: Array in markers:
		var pos: Vector3 = marker[0]
		var point := top_left + (Vector2(pos.x, pos.z) - origin) * fit
		if marker.size() > 3 and bool(marker[3]):
			# Shadow ghost: cool-colored ring so it stays distinct from real cars.
			draw_circle(point, 5.0, RaceUI.INK)
			draw_circle(point, 3.6, marker[1])
			draw_circle(point, 1.7, RaceUI.INK)
		else:
			draw_circle(point, 5.3 if marker[2] else 4.6, RaceUI.INK)
			draw_circle(point, 3.8 if marker[2] else 3.2, marker[1])
