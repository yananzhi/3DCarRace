extends RefCounted

const STATION := preload("res://world/tracks/twilight_ridge/assets/fuel/dry_lake.glb")
const DISTANCE := 26.0


static func build(s: RefCounted, detailed: bool) -> void:
	var track: RaceTrack = s._track
	var edge := track.half_width_at(DISTANCE) + track.shoulder_width_at(DISTANCE)
	var station := STATION.instantiate() as Node3D
	station.transform = Transform3D(s._road_basis(DISTANCE), s._at(DISTANCE, edge + 14.3, -0.08))
	var building := station.get_node("DryLakeFuel") as MeshInstance3D
	building.visibility_range_end = 335.0 if detailed else 275.0
	building.visibility_range_end_margin = 18.0
	if not detailed:
		building.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Small hoses, vents and paving joints are invisible beyond the forecourt.
	var trim := station.get_node("PumpDetails") as MeshInstance3D
	trim.visibility_range_end = 74.0 if detailed else 42.0
	trim.visibility_range_end_margin = 5.0
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	track.add_child(station)
