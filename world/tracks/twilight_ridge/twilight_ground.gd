extends RefCounted
## Reuse the shoulder's exact stations and continue its edge down to the alluvial fan.

const TOE_Y := -0.105
const OUTER_Y := -0.32
const APRON_WIDTH := 12.0


static func build(s: RefCounted, detailed: bool) -> void:
	var track: RaceTrack = s._track
	var bed: SurfaceTool = s._batch("GradedRoadbed")
	var step := track.length / float(track.points.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 879615
	for side: float in [-1.0, 1.0]:
		var last_edge: Vector3
		var last_toe: Vector3
		var last_outer: Vector3
		for i in range(track.points.size() + 1):
			var station := step * i
			var shoulder := track.shoulder_width_at(station)
			var span := APRON_WIDTH - shoulder
			var outward := track.forward_at(station).cross(Vector3.UP) * side
			var edge: Vector3 = s._at(station, (track.half_width_at(station) + shoulder) * side, -0.028)
			# A scalloped lip closes the old 77 mm step. Past the lip the slope
			# follows the planting height used by twilight_flora.gd.
			var reach := 0.57 + 0.21 * sin(edge.x * 0.43 + edge.z * 0.29) + 0.10 * sin(edge.z - edge.x * 1.21)
			var toe := edge + outward * reach
			toe.y = lerpf(TOE_Y, OUTER_Y, reach / span)
			var outer := edge + outward * span
			outer.y = OUTER_Y
			if i > 0:
				var desert: float = s._desert_weight(station - step * 0.5)
				var dust: Color = s.TOWN_DIRT.lerp(s.ROAD_DUST, desert)
				var earth := Color("#7c6162").lerp(Color("#9f7060"), desert)
				var silt := earth.darkened(0.09)
				_band(s, bed, last_edge, edge, last_toe, toe, dust, silt, side)
				_band(s, bed, last_toe, toe, last_outer, outer, silt, earth, side)
			last_edge = edge
			last_toe = toe
			last_outer = outer
			if station < 153.0 or station > 1440.0:
				continue
			var canyon := station > 398.0 and station < 723.0
			if rng.randf() < (0.125 if canyon else 0.042):
				_gravel(s, bed, rng, edge, outward, span, detailed)


static func _band(s: RefCounted, bed: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		inner: Color, outer: Color, side: float) -> void:
	# Both verges face up, including the left verge on the inside of the turn.
	if side > 0.0:
		s._tri_colored(bed, a, b, c, inner, inner, outer)
		s._tri_colored(bed, c, b, d, outer, inner, outer)
	else:
		s._tri_colored(bed, a, c, b, inner, outer, inner)
		s._tri_colored(bed, c, d, b, outer, outer, inner)


static func _gravel(s: RefCounted, bed: SurfaceTool, rng: RandomNumberGenerator, edge: Vector3,
		outward: Vector3, span: float, detailed: bool) -> void:
	var bank := rng.randf_range(1.6, 3.9)
	var along := outward.cross(Vector3.UP)
	for i in rng.randi_range(3, 6):
		var gap := bank + rng.randf_range(-0.4, 0.4)
		var base := edge + outward * gap + along * rng.randf_range(-1.3, 1.3)
		base.y = lerpf(TOE_Y, OUTER_Y, gap / span) - 0.035
		var radius := rng.randf_range(0.19, 0.37) if i == 0 else rng.randf_range(0.08, 0.19)
		var color := Color("#86584a").lerp(Color("#c49b7b"), rng.randf())
		var axis := outward.rotated(Vector3.UP, rng.randf() * TAU) * radius
		var tip := base + axis * 0.24 + Vector3.UP * radius * rng.randf_range(0.62, 0.94)
		if not detailed and i > 0:
			continue
		var rim := axis.cross(Vector3.UP) * 0.73
		var foot := color.darkened(0.28)
		s._tri_colored(bed, base + axis, base + rim, tip, foot, foot, color)
		s._tri_colored(bed, base + rim, base - axis, tip, foot, foot, color)
		s._tri_colored(bed, base - axis, base - rim, tip, foot, foot, color)
		s._tri_colored(bed, base - rim, base + axis, tip, foot, foot, color)
