extends RefCounted
## The island road and every aircraft route share the same three headlands.
## Keep the spans in the outside of the bends, clear of the flying line.

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Palms := preload("res://world/tracks/solana_strait/strait_palms.gd")
const Trees := preload("res://world/tracks/solana_strait/strait_woodland.gd")
const Airfield := preload("res://world/tracks/cloud_isles/scenery_airfield.gd")
const SUN := Vector3(1.0, 0.124, -0.102)
const INK := Color("#394454")
const RED := Color("#cf5237")
const LIGHT := Color("#ffdf95")
const CREAM := Color("#efe7cf")
const PIER := Color("#aba7a0")
const EDGE := 9.25
const RAIL := 9.38

# X, Z, two radii, relief. Keep the spaces between the air gates open.
const LAND := [
	[-1750,1240,182,173,108], [-1720,920,97,160,67], [-1030,1460,144,96,24],
	[-795,1324,89,66,26], [-352,1650,91,118,83], [26,2008,443,271,290],
	[254,1778,113,107,37], [505,1412,116,121,19], [875,1472,217,238,155],
	[1538,1195,204,181,221], [1793,881,272,170,245], [1904,670,97,82,104],
	[2054,121,219,410,354], [1721,-659,169,299,216], [1926,-938,145,100,162],
	[1498,-1297,133,132,92], [1326,-1447,218,191,163], [777,-1567,240,129,82],
	[377,-1850,208,132,156], [-404,-1911,407,214,222], [-778,-1626,113,81,57],
	[-1106,-1461,224,215,203], [-1725,-1055,174,270,165], [-1944,-729,112,86,96],
	[-1816,-408,110,94,61], [-1877,341,224,348,193], [-1672,548,78,90,67],
	[-976,-549,197,244,78], [-767,-780,126,90,91], [-1103,-217,77,71,46],
	[-851,650,193,206,142], [-534,712,117,83,50], [-302,633,192,139,132],
	[155,754,53,77,28], [619,741,183,205,46], [950,652,146,106,153],
	[1085,392,119,122,108], [1029,-520,196,173,157], [614,-758,163,160,121],
	[-43,-637,265,240,168], [113,-240,170,148,210], [520,164,240,357,286],
	[-371,99,260,215,265], [-951,44,125,96,80],
]

var _kit: Kit
var _track: RaceTrack
var _grain: Texture2D
var _reefs := Image.create_empty(800, 800, false, Image.FORMAT_RG8)
var _palms := Palms.new()
var _trees := Trees.new()
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _high: bool

func build(track: RaceTrack, quality: int) -> void:
	_track = track
	_high = quality > 0
	_rng.seed = 618103
	_noise.seed = 27191
	_noise.frequency = 0.016
	_noise.fractal_octaves = 3
	_kit = Kit.new(track)
	_grain = Kit.tiled_texture(preload("res://world/tracks/solana_strait/surface_detail.png"))
	_sunset()
	_materials()
	_road()
	Airfield.new().build(_kit)
	_islands()
	_sea()
	# Keep the repeated canopy meshes out of distant airborne and mirror passes.
	var groves := Node3D.new()
	groves.name = "CloudIslesGroves"
	track.add_child(groves)
	_palms.flush(groves)
	_trees.flush(groves)
	for grove: MultiMeshInstance3D in groves.get_children():
		grove.visibility_range_end = 640.0 if _high else 385.0
		grove.visibility_range_end_margin = 40.0
	_kit.flush()

func _sunset() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://world/tracks/cloud_isles/sky.gdshader")
	sky_mat.set_shader_parameter("clouds", preload("res://world/tracks/solana_strait/trade_clouds.png"))
	sky_mat.set_shader_parameter("sun_dir", SUN.normalized())
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c2c7ed")
	env.ambient_light_energy = 0.64
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_density = 0.00067
	env.fog_light_color = Color("#c598a6")
	env.fog_sun_scatter = 0.13
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	_track.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-Vector3(SUN.x, 0.275, SUN.z).normalized(), Vector3.UP)
	sun.light_color = Color("#ffcf95")
	sun.light_energy = 1.15
	sun.shadow_enabled = _high
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 220
	sun.directional_shadow_split_1 = 0.15
	sun.directional_shadow_blend_splits = true
	_track.add_child(sun)

func _materials() -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://world/tracks/cloud_isles/scenery_road.gdshader")
	asphalt.set_shader_parameter("grain", _grain)
	_kit.materials["road"] = asphalt
	var shore := ShaderMaterial.new()
	shore.shader = preload("res://world/tracks/solana_strait/islet_shore.gdshader")
	shore.set_shader_parameter("grain", Kit.tiled_texture(preload("res://world/tracks/solana_strait/coast_grain.png")))
	shore.set_shader_parameter("rock_face", Kit.tiled_texture(preload("res://world/tracks/solana_strait/cliff_face.jpg")))
	_kit.materials["shore"] = shore

func _sea() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/tracks/cloud_isles/sea.gdshader")
	material.set_shader_parameter("sun_dir", SUN.normalized())
	material.set_shader_parameter("noise_map", _grain)
	material.set_shader_parameter("reefs", ImageTexture.create_from_image(_reefs))
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(13200, 13200)
	surface.mesh = plane
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.name = "Lagoon"
	_track.add_child(surface)

func _stamp(point: Vector3, radius: float, shade := false) -> void:
	var center := Vector2(point.x, point.z) * 0.125 + Vector2(400, 400)
	var r := radius * 0.125
	for y in range(maxi(0, floori(center.y-r)), mini(800, ceili(center.y+r))):
		for x in range(maxi(0, floori(center.x-r)), mini(800, ceili(center.x+r))):
			var weight := 1.0 - smoothstep(0.15, 1, center.distance_to(Vector2(x+0.5,y+0.5)) / r)
			var cell := _reefs.get_pixel(x,y)
			if shade:
				cell.g = maxf(cell.g, weight)
			else:
				cell.r = maxf(cell.r, weight)
			_reefs.set_pixel(x,y,cell)

func _road() -> void:
	var count := ceili(_track.length / 4.3)
	var step := _track.length / count
	var last_left := PackedVector3Array()
	var last_right := PackedVector3Array()
	for i in count:
		var a := step * i
		var b := (i + 1) * step
		var frame := _kit.frame(a)
		var center := _track.position_at(a)
		var edge := frame.x * EDGE
		var next_center := _track.position_at(b)
		var next_edge := _kit.frame(b).x * EDGE
		_kit.quad("road", center-edge, center+edge, next_center+next_edge, next_center-next_edge,
			Color.WHITE, Vector3.UP, Vector2(-EDGE,a), Vector2(EDGE,b))
		var slab := Vector3.DOWN * 1.48
		_kit.quad("stone", center-edge+slab, center+edge+slab, next_center+next_edge+slab,
			next_center-next_edge+slab, INK, Vector3.DOWN)
		for side: float in [-1.0,1.0]:
			var x := frame.x * side
			var c := center + edge * side
			var d := next_center + next_edge * side
			_kit.quad("stone", c, d, d+slab, c+slab, PIER, x)
			var foot := c + x * (RAIL-EDGE)
			var end := d + (next_edge / EDGE) * side * (RAIL-EDGE)
			_kit.beam(foot + Vector3.UP * 0.16, end + Vector3.UP * 0.16, 0.35, 0.42, PIER, x)
			_kit.beam(foot + Vector3.UP * 0.91, end + Vector3.UP * 0.91, 0.15, 0.16, CREAM, x)
			_kit.box(foot + Vector3.UP * 0.59, Vector3(0.13,0.78,0.17), INK, frame, "metal")
			if i % 3 == 0:
				_kit.box(foot + Vector3.UP * 0.72 - x * 0.08, Vector3(0.08,0.23,0.16), LIGHT, frame, "lamp")
			if i % 4 == 0 and a > 360:
				var bend := frame.x.dot(_track.forward_at(a+19.0) - _track.forward_at(a-19.0))
				if bend * side < -0.19:
					_chevron(c + x * 1.2, frame, side)
		if i % 10 == 0:
			_pier(center, frame)
		if i % 3 == 0:
			_stamp(center - SUN * (center.y / 0.275), 26.0, true)
			var left := _bank_section(a, -1.0)
			var right := _bank_section(a, 1.0)
			if i > 0:
				_join_bank(last_left, left)
				_join_bank(last_right, right)
			last_left = left
			last_right = right
	_join_bank(last_left, _bank_section(0.0, -1.0))
	_join_bank(last_right, _bank_section(0.0, 1.0))
	for index in [0, 2]:
		var route = _track.air_routes[index]
		for t: float in [0.37, 0.63]:
			_cable_mast(lerpf(route.entry, route.exit_s, t))

func _chevron(foot: Vector3, frame: Basis, side: float) -> void:
	_kit.box(foot+Vector3.UP, Vector3(0.12,2.0,0.12), INK, frame)
	var plate := foot + Vector3.UP * 2.23
	_kit.box(plate, Vector3(1.75,1.78,0.15), INK, frame)
	var point := plate - frame.x * side * 0.44 + frame.z * 0.13
	for y: float in [-1.0,1.0]:
		_kit.beam(point, point + frame.x * side * 0.83 + Vector3.UP * y * 0.63, 0.12, 0.29, LIGHT, frame.z, "lamp")

func _pier(center: Vector3, frame: Basis) -> void:
	_kit.box(center + Vector3.DOWN * 2.05, Vector3(18.8, 1.35, 2.3), INK, frame)
	_kit.box(center + Vector3.DOWN * (center.y * 0.5 + 1.0), Vector3(4.4,center.y,3.1), PIER, frame)
	for side: float in [-1.0,1.0]:
		_kit.beam(center + Vector3.DOWN * 7.5, center + Vector3.DOWN * 2.3 + frame.x * side * 7.5, 2.5, 1.45, PIER, frame.z)

func _cable_mast(s: float) -> void:
	var frame := _kit.frame(s)
	for side: float in [-1.0,1.0]:
		var foot := _kit.point(s,side*11.5)
		var top := foot + frame.x * side * 6.0 + Vector3.UP * 48.0
		_kit.beam(foot - Vector3.UP * (foot.y+1.0), foot + Vector3.UP * 1.7, 4.55,6.2,PIER,frame.x)
		_kit.box(foot, Vector3(6.8,1.7,8), PIER, frame)
		_kit.beam(foot,top,2.15,3.2,RED,frame.x)
		_kit.box(top, Vector3(2.22,0.44,3.3),LIGHT,frame,"lamp")
		for i in 8:
			for direction: float in [-1.0,1.0]:
				var high := top.lerp(foot,0.065 + 0.074*i)
				var anchor := _kit.point(s+direction*(84.0-8.2*i),side*9.97,0.24)
				_kit.beam(high,anchor,0.14,0.14,CREAM,frame.x)
				_kit.box(anchor,Vector3(1.3,1.4,2.45),RED,_kit.frame(s))

# Interpolate the coast below the water at each bridge landing. This keeps
# the road itself continuous through beach, shelf and open-water sections.
func _bank_section(s: float, side: float) -> PackedVector3Array:
	var p := _track.position_at(s)
	var land := 1.0
	var clear := false
	for route in _track.air_routes:
		if (s > route.entry - 280.0 and s < route.entry + 156.0) or absf(s - route.exit_s) < 145.0:
			clear = true
		if route.kind != 1 and s > route.entry and s < route.exit_s:
			land = 1.0 - smoothstep(35.0, 165.0, minf(s-route.entry, route.exit_s-s))
	if p.x < -1100.0:
		land = minf(land, smoothstep(168.0, 337.0, absf(p.z+267.0)))
	var across := _track.forward_at(s).cross(Vector3.UP) * side
	var noise := _noise.get_noise_2d(p.x+side*800,p.z)
	var hill := smoothstep(32.0, 82.0, p.y) if side > 0 else 0.0
	var apron := p.x > -1220.0 and p.x < -592.0 and absf(p.z-1100.0) < 60.0
	var height := lerpf(-4.0, p.y, land)
	var width := 36 + 9 * sin(s*0.047) + 18 * noise
	p.y = height
	var ridge := 3.0 + 7.0 * noise + (21.0+21.0*noise)*hill if land > 0.8 else 0.0
	if clear:
		ridge = minf(0.2, ridge)
	var points := PackedVector3Array([p+across*7.8-Vector3.UP*0.85,
		p+across*10.5-Vector3.UP*0.31, p+across*16-Vector3.UP*0.74])
	if apron:
		width = 107.0 + 8.0 * noise
		ridge = -1.3
	points.append(p+across*maxf(width*0.67,19.0)+Vector3.UP*ridge)
	points.append(p+across*maxf(width,23.0)-Vector3.UP*4.0)
	var shore := p + across * (maxf(24,width)+10+height*0.34)
	shore.y = minf(1.3, height)
	points.append(shore)
	points.append(shore+across*(12.0+noise*7.0)+Vector3.DOWN*4)
	if land > 0.85:
		_stamp(shore, 55)
		if not clear and not apron and _rng.randf() < (0.66 if _high else 0.32):
			var foot := points[2] - Vector3.UP * 0.50
			if p.y < 28 and _rng.randf() < 0.58:
				_palms.plant(foot, _rng.randf_range(5.2,9.8), s)
			else:
				_trees.plant(foot, _rng.randf_range(4.1,8.4), s)
			if _high:
				_trees.plant(points[3]-Vector3.UP*0.85, _rng.randf_range(5,12), s)
	return points

func _join_bank(a: PackedVector3Array, b: PackedVector3Array) -> void:
	if maxf(a[0].y,b[0].y) < 0.0:
		return
	for j in a.size()-1:
		var tint := Color("#628464") if j > 1 else Color("#93a35c")
		_kit.quad("shore",a[j],a[j+1],b[j+1],b[j],tint)

func _islands() -> void:
	for island in LAND:
		var center := Vector3(island[0],0,island[1])
		var radii := Vector2(island[2],island[3])
		_island(center, radii, island[4])

func _island(center: Vector3, radii: Vector2, height: float) -> void:
	var count := 50 if _high else 26
	var rings := 14 if _high else 9
	var last := PackedVector3Array()
	var offset := _rng.randf_range(0,TAU)
	for j in rings+1:
		var row := PackedVector3Array()
		var t := float(j) / rings
		for i in count:
			var a := float(i) * TAU / count
			var radius := t * (1.0 + 0.105*sin(3*a+offset) + 0.054*cos(7*a-offset))
			var point := center + Vector3(radii.x*cos(a),0,radii.y*sin(a)) * radius
			var grain := _noise.get_noise_2d(point.x, point.z)
			var relief := 0.87 + 0.24 * grain + 0.16 * t * sin(4*a + offset)
			var crest := 0.20 + 0.15 * cos(offset)
			var base := height * (1.0 - smoothstep(crest,0.91,t))
			point.y = base * relief + (1.1 if j < rings else -6.0)
			row.append(point)
			if j == rings - 1 and i%2 == 0:
				_stamp(point,minf(111.0,radii.x * 0.46 + 31))
			if j == rings - 2 and i%5 == 0 and height < 110 and _high:
				_palms.plant(point-Vector3.UP, _rng.randf_range(6,11), a)
		if j > 0:
			for i in count:
				var next := (i + 1) % count
				var tint := Color("#57816d").lerp(Color("#889c5c"),0.5+0.42*sin(i+offset))
				_kit.quad("shore", last[i], row[i], row[next], last[next], tint)
		last = row
