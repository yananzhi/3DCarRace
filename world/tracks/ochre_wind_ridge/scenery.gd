extends "res://world/drylands/uplands.gd"

const SUN := Vector3(0.8, 1.64, -0.6)
const SURFACE := preload("res://world/tracks/ochre_wind_ridge/pasture.gdshader")
const RIDGES := [
	[Vector2(133, 409), Vector2(133, 322), 114.0, 0.08],
	[Vector2(146, 720), Vector2(168, 179), 73.0, -0.22],
	[Vector2(-303, 583), Vector2(230, 330), 147.0, 0.35],
	[Vector2(-547, 231), Vector2(244, 121), 113.0, -0.49],
	[Vector2(-740, 879), Vector2(333, 203), 164.0, 0.12],
	[Vector2(-907, 476), Vector2(309, 279), 127.0, 0.42],
	[Vector2(592, 524), Vector2(230, 440), 128.0, -0.24],
	[Vector2(436, -108), Vector2(192, 240), 75.0, 0.49],
]


static func build(track: FourLaneTrack, quality: int) -> void:
	var scenery := new()
	scenery._track = track
	scenery._landscape = Node3D.new()
	scenery._landscape.name = "RidgeLandscape"
	track.add_child(scenery._landscape)
	scenery._build(quality)


func _build(quality: int) -> void:
	const Daylight := preload("res://world/drylands/daylight.gd")
	const Sky := preload("res://world/tracks/ochre_wind_ridge/horizon.jpg")
	Daylight.light(_track, Sky, SUN, Color("#ffebc7"), 0.93, Color("#bbd2ed"), Color("#a3bec9"), 0.00128)
	_index_road()
	var grassland := Geology.material(SURFACE, quality, Geology.GRANITE, Geology.SHALE)
	grassland.set_shader_parameter(&"turf", Kit.tiled_texture(preload("res://world/drylands/aerial_grass_rock.jpg")))
	var step := 5.0 if quality > 0 else 8.0
	_ground(grassland, Vector2(-1250.0, -350.0), ceili(2200.0 / step), ceili(1570.0 / step), step)
	const Scrub := preload("res://world/drylands/scrub.gd")
	Scrub.new().build(_track, _landscape, _ground_at, _gap, grassland, quality, true)
	_weather_stations()
	_wind_farm()


func _natural_height(at: Vector2) -> float:
	var land := -25.5 + 5.0 * sin(at.x * .014 - at.y * .033) + 6.0 * sin(at.y * .012 + at.x * .004)
	var height := 0.0
	for ridge: Array in RIDGES:
		var center: Vector2 = ridge[0]
		var radii: Vector2 = ridge[1]
		var delta := (at - center).rotated(ridge[3])
		if absf(delta.x) > radii.x * 1.25 or absf(delta.y) > radii.y * 1.25:
			continue
		var profile := (delta / radii).length()
		profile += .048 * sin(delta.y*.054 + delta.x*.021) + .086 * sin(delta.y*.016 - delta.x*.019)
		var rounded := 1.0 - smoothstep(0.19, 1.16, profile)
		var crest := rounded * 0.86 + 0.14 * (1.0 - smoothstep(0.65, 0.86, profile))
		height = maxf(height, float(ridge[2]) * crest)
	var folds := _field.get_noise_2dv(at * Vector2(0.56, 0.84))
	var crags := _field.get_noise_2dv(at * 1.65)
	return land + height + folds * (5.2 + height * 0.070) + crags * (1.4 + height * 0.016)


func _weather_stations() -> void:
	var framework := DuskLighting.material(Color("#28354a"), .39, .64)
	var white := DuskLighting.material(Color("#ddd9cf"), .04, .72)
	var red := DuskLighting.material(Color("#d44d31"), .07, .57)
	var roof := DuskLighting.material(Color("#416270"), .19, .67)
	for marker: Vector3 in [Vector3(958.0, 49.0, 29.0), Vector3(750.0, 55.0, 21.0), Vector3(1667, 51.0, 22.0)]:
		var candidate := _track.road_at(marker.x, marker.y)
		var at := Vector2(candidate.x, candidate.z)
		if _road_clearance(at).x < 22.0:
			continue
		var height := marker.z
		var base := Vector3(at.x, _ground_at(at) - .10, at.y)
		var station := Node3D.new()
		station.name = "WindSurvey"
		station.position = base
		_landscape.add_child(station)
		var feet := [Vector3(-2.4, -2.4, 1.1), Vector3(2.4, -2.4, 1.1), Vector3(0.0, -2.4, -2.0)]
		var top := [Vector3(-.56, height, .32), Vector3(.56, height, .32), Vector3(0.0, height, -.56)]
		for i in 3:
			_beam(station, feet[i], top[i], .24, framework)
		for level in 7:
			var a := float(level) / 7.0
			var b := float(level + 1) / 7.0
			for i in 3:
				var next := (i + 1) % 3
				var from: Vector3 = feet[i].lerp(top[i], a)
				var across: Vector3 = feet[next].lerp(top[next], a)
				var to: Vector3 = feet[next].lerp(top[next], b)
				_beam(station, from, across, .14, red if level >= 5 else white)
				_beam(station, from, to, .13, framework)
		DuskLighting.box(station, Vector3(4.3, .15, .19), Vector3(0, height + .4, 0), white)
		DuskLighting.box(station, Vector3(.10, 1.8, .10), Vector3(1.5, height + 1.35, 0), framework)
		DuskLighting.box(station, Vector3(2.45, .36, .075), Vector3(2.65, height + 2.05, 0), red)
		if height > 26.0:
			var hut := Vector3(-6.4, 1.27, 2.0)
			DuskLighting.box(station, Vector3(5.0, 3.7, 3.9), hut, white)
			DuskLighting.box(station, Vector3(5.6, .39, 4.4), hut + Vector3.UP * 1.85, roof)
			DuskLighting.box(station, Vector3(3.0, .51, .04), hut + Vector3(0, .55, 1.96), framework)


static func _beam(parent: Node3D, a: Vector3, b: Vector3, thickness: float, material: Material) -> void:
	var axis := b - a
	var up := Vector3.UP if absf(axis.normalized().y) < .97 else Vector3.RIGHT
	var beam := DuskLighting.box(parent, Vector3(thickness, thickness, axis.length()), (a + b) * 0.5, material)
	beam.basis = Basis.looking_at(axis.normalized(), up)


func _wind_farm() -> void:
	const WindFarm := preload("res://world/tracks/dawn_coast/wind_farm.gd")
	const SITES := [
		Vector3(217, -123, 0.92), Vector3(368, -186, 0.95), Vector3(555, -157, 1.06),
		Vector3(921, -99, 0.96), Vector3(1150, -156, 0.89), Vector3(1430, -210, 1.08),
		Vector3(2236, -106, 0.90), Vector3(2470, -220, 0.88), Vector3(2690, -135, 1.1),
		Vector3(2993, -94, 1.0), Vector3(3244, -212, 1.03),
	]
	var farm := WindFarm.new()
	farm.name = "WindFarm"
	_landscape.add_child(farm)
	var kit := Kit.new(_track)
	var grade := func(x: float, z: float) -> float: return _ground_at(Vector2(x, z)) - 0.5
	farm.build(kit, grade, SITES, false)
	kit.flush()
