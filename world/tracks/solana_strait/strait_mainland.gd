extends RefCounted
## A continuous mainland shelf. The inlet enters from the south over the immersed tube.

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Layout := preload("res://world/tracks/solana_strait/strait_layout.gd")
const Palms := preload("res://world/tracks/solana_strait/strait_palms.gd")
const Woodland := preload("res://world/tracks/solana_strait/strait_woodland.gd")
const CELL := 56.0
const INFLUENCE := 48.0
const COAST := [
	Vector2(-3450,-1800), Vector2(-1830,-1600), Vector2(-1400,-1030), Vector2(-1230,-901),
	Vector2(-1090,-845), Vector2(-1030,-681), Vector2(-930,-535), Vector2(-985,-410),
	Vector2(-910,-296), Vector2(-750,-222), Vector2(-675,-150), Vector2(-619,-100),
	Vector2(-574,-64), Vector2(-548,-30), Vector2(-550,-2), Vector2(-571,29),
	Vector2(-610,46), Vector2(-660,65), Vector2(-706,78), Vector2(-750,88),
	Vector2(-783,85), Vector2(-806,70), Vector2(-817,49), Vector2(-845,28),
	Vector2(-871,24), Vector2(-891,39), Vector2(-898,71), Vector2(-906,107),
	Vector2(-918,137), Vector2(-943,164), Vector2(-979,187), Vector2(-1017,213),
	Vector2(-1007,249), Vector2(-1031,282),
	Vector2(-1098,303), Vector2(-1143,342), Vector2(-1214,332), Vector2(-1294,362),
	Vector2(-1368,463), Vector2(-1440,561), Vector2(-1523,597), Vector2(-1612,692),
	Vector2(-1726,800), Vector2(-1820,1050), Vector2(-2570,1410), Vector2(-3450,1570),
]

var _kit: MeshKit
var _shore := PackedVector2Array(COAST)
var _road_cells := {}
var _road_edges: Array[PackedVector3Array] = []
var _grid_x := PackedFloat32Array()
var _grid_z := PackedFloat32Array()
var _vertices := PackedVector3Array()
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func build(kit: MeshKit, portals: Vector2, outbound: Vector2, inbound: Vector2, quality: int,
		palms: Palms, woods: Woodland, bungalow: Callable, stamp: Callable) -> void:
	_kit = kit
	_rng.seed = 78126
	_noise.seed = 628071
	_noise.frequency = 0.009
	_noise.fractal_octaves = 3
	_index_road(inbound.y - 12, kit.track.length + outbound.x + 12)
	_terrain(quality)
	_cover_bore(portals)
	_verges(inbound.y, kit.track.length + portals.x)
	_verges(portals.y, outbound.x)
	_plant_and_settle(portals, outbound, inbound, quality, palms, woods, bungalow)
	for i in range(6, _shore.size() - 4):
		var a := _shore[i]
		var b := _shore[i+1]
		var count := maxi(1, ceili(a.distance_to(b) / 17))
		for j in count:
			var p := a.lerp(b, float(j) / count)
			stamp.call(Vector3(p.x, 0, p.y), 40.0)


func _index_road(start: float, end: float) -> void:
	var cuts := ceili((end - start) / 4.0)
	for i in cuts:
		var a := _kit.point(lerpf(start, end, float(i) / cuts))
		var b := _kit.point(lerpf(start, end, float(i + 1) / cuts))
		var lo := Vector2(a.x, a.z).min(Vector2(b.x,b.z)) - Vector2.ONE * INFLUENCE
		var hi := Vector2(a.x, a.z).max(Vector2(b.x,b.z)) + Vector2.ONE * INFLUENCE
		var idx := _road_edges.size()
		_road_edges.append(PackedVector3Array([a,b]))
		for z in range(floori(lo.y/CELL), floori(hi.y/CELL)+1):
			for x in range(floori(lo.x/CELL), floori(hi.x/CELL)+1):
				var key := Vector2i(x,z)
				if not _road_cells.has(key):
					_road_cells[key] = []
				_road_cells[key].append(idx)


func _road_at(p: Vector2) -> Vector2:
	var key := Vector2i(floori(p.x/CELL), floori(p.y/CELL))
	var best := INFLUENCE * INFLUENCE
	var elevation := 0.0
	if _road_cells.has(key):
		for idx: int in _road_cells[key]:
			var edge := _road_edges[idx]
			var a := edge[0]
			var b := edge[1]
			var offset := p - Vector2(a.x,a.z)
			var along := Vector2(b.x-a.x,b.z-a.z)
			var t := clampf(offset.dot(along) / along.length_squared(), 0, 1)
			var sq := (offset - along*t).length_squared()
			if sq < best:
				best = sq
				elevation = lerpf(a.y,b.y,t)
	return Vector2(sqrt(best),elevation)


func _natural_height(p: Vector2) -> float:
	var coast_sq := INF
	for i in _shore.size():
		var closest := Geometry2D.get_closest_point_to_segment(p, _shore[i], _shore[(i+1) % _shore.size()])
		coast_sq = minf(coast_sq, p.distance_squared_to(closest))
	var inland := sqrt(coast_sq) * (1 if Geometry2D.is_point_in_polygon(p,_shore) else -1)
	var undulation := _noise.get_noise_2dv(p)
	inland += undulation * 8
	if inland <= 0:
		return maxf(-16, inland * 0.29)
	var ridge := 74 * exp(-pow((p.x + 1465)/180, 2) - pow((p.y - 165)/285, 2))
	ridge += 91 * exp(-pow((p.x + 1130)/215, 2) - pow((p.y + 434)/155, 2))
	var shelf := 0.19 * minf(inland, 48)
	return shelf + smoothstep(12,185,inland) * (14 + ridge + undulation * 22)


func _height(p: Vector2) -> float:
	var natural := _natural_height(p)
	var road := _road_at(p)
	# A cut under the bore also keeps gridded triangles out of the descending carriageway.
	return lerpf(road.y - 1.05, natural, smoothstep(14.0, INFLUENCE, road.x))


func _terrain(quality: int) -> void:
	var xs := _grid_axis(-3392, -1376, -544, -512, quality)
	var zs := _grid_axis(-1600, -184, 246, 1450, quality)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var nx := xs.size()
	for z in zs:
		for x in xs:
			var p := Vector2(x,z)
			var y := _height(p)
			var patch := _noise.get_noise_2dv(p * 0.59)
			var meadow := Color("#4c7449").lerp(Color("#8b995e"),clampf(0.48 + patch * 0.70,0,1))
			var beach := Color("#a3aa95").lerp(Color("#d5c398"),smoothstep(-1,2,y))
			verts.append(Vector3(x,y,z))
			colors.append(beach.lerp(meadow,smoothstep(1.2,4.8,y)))
	for j in zs.size():
		for i in nx:
			var v := j*nx+i
			var across := verts[j*nx+mini(nx-1,i+1)] - verts[j*nx+maxi(0,i-1)]
			var down := verts[mini(zs.size()-1,j+1)*nx+i] - verts[maxi(0,j-1)*nx+i]
			normals.append(down.cross(across).normalized())
			if j < zs.size()-1 and i < nx-1:
				indices.append_array(PackedInt32Array([v,v+1,v+nx, v+1,v+nx+1,v+nx]))
	_grid_x = xs
	_grid_z = zs
	_vertices = verts
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var ground := MeshInstance3D.new()
	ground.name = "MainlandShelf"
	ground.mesh = mesh
	ground.material_override = _kit.materials["coast"]
	_kit.track.add_child(ground)


func _mesh_height(p: Vector2) -> float:
	# Use the same triangle as the visible ground, also where the inland grid becomes coarser.
	var ix := clampi(_grid_x.bsearch(p.x) - 1, 0, _grid_x.size() - 2)
	var iz := clampi(_grid_z.bsearch(p.y) - 1, 0, _grid_z.size() - 2)
	var u := inverse_lerp(_grid_x[ix], _grid_x[ix + 1], p.x)
	var v := inverse_lerp(_grid_z[iz], _grid_z[iz + 1], p.y)
	var row := _grid_x.size()
	var i := iz * row + ix
	if u + v <= 1.0:
		return _vertices[i].y * (1.0 - u - v) + _vertices[i + 1].y * u + _vertices[i + row].y * v
	return _vertices[i + row + 1].y * (u + v - 1.0) + _vertices[i + row].y * (1.0 - u) + _vertices[i + 1].y * (1.0 - v)


func _grid_axis(start: float, near_start: float, near_end: float, end: float, quality: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for segment: Vector3 in [Vector3(start,near_start,34), Vector3(near_start,near_end,6 if quality > 0 else 8), Vector3(near_end,end,32)]:
		var count := ceili((segment.y - segment.x) / segment.z)
		for i in count:
			result.append(lerpf(segment.x, segment.y, float(i) / count))
	result.append(end)
	return result


func _cover_bore(portals: Vector2) -> void:
	var count := ceili((portals.y - portals.x) / 4.0)
	var previous := PackedVector3Array()
	for i in range(count+1):
		var s := lerpf(portals.x,portals.y,float(i)/count)
		var row := PackedVector3Array()
		var deck := _kit.point(s)
		var top := maxf(deck.y + Layout.TUNNEL_COVER_HEIGHT, _natural_height(Vector2(deck.x,deck.z)))
		for lateral: float in [-34,-25,-17,-10,0,10,17,25,34]:
			var v := _kit.point(s,lateral)
			var xy := Vector2(v.x, v.z)
			var distance := absf(lateral)
			v.y = lerpf(top, _natural_height(xy), smoothstep(10,25,distance))
			v.y = lerpf(v.y, _mesh_height(xy) - 0.28, smoothstep(24,34,distance))
			row.append(v)
		if i > 0:
			for j in row.size()-1:
				var height := (row[j].y + row[j + 1].y + previous[j].y + previous[j + 1].y) * 0.25
				var soil := Color("#b7b79c").lerp(Color("#748456"), smoothstep(1.0,4.0,height))
				_kit.quad("coast",previous[j],previous[j+1],row[j+1],row[j],soil)
		if i == 0 or i == count:
			# The retaining walls start outside the mouth; the central opening stays clear.
			var outward := _kit.track.forward_at(s) * (-1 if i == 0 else 1)
			_kit.quad("stone", _kit.point(s,-10,9.48), _kit.point(s,10,9.48),
				row[5], row[3], Color("#a3aaa0"), outward)
			for j in [0,1,2,5,6,7]:
				var a := row[j]
				var b := row[j+1]
				_kit.quad("stone",a,b,Vector3(b.x,deck.y-1.4,b.z),Vector3(a.x,deck.y-1.4,a.z),Color("#a3aaa0"),outward)
		previous = row


func _verges(start: float, end: float) -> void:
	var count := ceili((end - start)/4.0)
	for side: float in [-1,1]:
		var previous := PackedVector3Array()
		for i in range(count+1):
			var s := lerpf(start,end,float(i)/count)
			var row := PackedVector3Array()
			for d: float in [Layout.ROAD_HALF+Layout.SHOULDER-0.08,10.1,17.8]:
				var v := _kit.point(s,d*side,-0.17)
				if d > 10.5:
					v.y = _mesh_height(Vector2(v.x,v.z))-0.25
				row.append(v)
			if i > 0:
				for j in 2:
					_kit.quad("coast",previous[j],previous[j+1],row[j+1],row[j],Color("#768953"))
			previous = row


func _plant_and_settle(portals: Vector2, outbound: Vector2, inbound: Vector2, quality: int,
		palms: Palms, woods: Woodland, bungalow: Callable) -> void:
	var lap := _kit.track.length
	for interval: Vector2 in [Vector2(inbound.y+76,lap+portals.x-24),Vector2(portals.y+13,outbound.x-20)]:
		var s := interval.x
		while s < interval.y:
			var side := -1 if _rng.randf() < 0.5 else 1
			var p := _kit.point(s,side*_rng.randf_range(15.0,23.0))
			var xy := Vector2(p.x, p.z)
			p.y = _mesh_height(xy)
			if p.y > 1.3:
				var height := _rng.randf_range(8, 13)
				var yaw := _rng.randf() * TAU
				# A verge on one carriageway can lie inside the other near the bridge.
				if _road_at(xy).x > Layout.ROAD_HALF + Layout.SHOULDER + 5.0:
					palms.plant(p - Vector3.UP * 0.35, height, yaw)
			s += _rng.randf_range(13,24)
	for s: float in [lap-370,lap-289,lap-243,lap-163,lap-112,lap+19]:
		var p := _kit.point(s,29)
		var frame := _kit.frame(s)
		var size := _rng.randf_range(0.91,1.16)
		var lowest := INF
		var highest := -INF
		for x: float in [-3.33,3.33]:
			for z: float in [-2.31,2.31]:
				var corner := p + frame * Vector3(x,0,z) * size
				var h := _mesh_height(Vector2(corner.x,corner.z))
				lowest = minf(lowest,h)
				highest = maxf(highest,h)
		if lowest > 0.8:
			var base := lowest - 0.5
			p.y = highest + 0.06
			_kit.box(Vector3(p.x,(p.y+base)*0.5,p.z),Vector3(6.66*size,p.y-base,4.62*size),Color("#838b7e"),frame)
			bungalow.call(p,frame,size)
	for i in (690 if quality > 0 else 350):
		var xy := Vector2(_rng.randf_range(-1900,-590),_rng.randf_range(-558,525))
		var y := _mesh_height(xy)
		if y < 4.1 or _road_at(xy).x < 26 or _noise.get_noise_2dv(xy*0.63) < -0.05:
			continue
		woods.plant(Vector3(xy.x,y-0.65,xy.y),_rng.randf_range(6.2,14.1),_rng.randf()*TAU)
