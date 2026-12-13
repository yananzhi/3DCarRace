extends RefCounted
## The Reiz window decals and B6 glazing have opaque faces behind them.
## Cut the faces inside their existing frames once per exterior mesh / LOD.

static var _cache := {}
static var _glass: StandardMaterial3D


static func prepare(model: Node3D, car: String, car_frame: Transform3D) -> void:
	if car not in ["luce_spider", "nissan_gtr_nismo", "toyota_reiz", "bastion_apc", "yangwang_u9x"]:
		return
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if str(node.name) not in ["Cockpit", "Exterior", "Coachwork", "Reiz Body",
				"Bastion plated hull", "Cabin and competition seats"]:
			continue
		var source := node.mesh as ArrayMesh
		if not source:
			continue
		if not _cache.has(source):
			var to_car := car_frame.affine_inverse() * node.global_transform
			_cache[source] = _adapt(source, to_car, car)
		node.mesh = _cache[source]


static func _adapt(source: ArrayMesh, to_car: Transform3D, car: String) -> ArrayMesh:
	# Start with the imported surfaces, including their original LOD index buffers.
	var surfaces: Array = source.get("_surfaces")
	var panes := _windows(car)
	var changed := false
	for i in source.get_surface_count():
		var mat := source.surface_get_material(i) as StandardMaterial3D
		var material_name := mat.resource_name
		if material_name.begins_with("Privacy Glass") or material_name == "Deep Blue Gray Glazing":
			var tinted := mat.duplicate() as StandardMaterial3D
			tinted.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tinted.albedo_color = Color(0.19, 0.28, 0.32, 0.26)
			surfaces[i] = surfaces[i].duplicate()
			surfaces[i]["material"] = tinted
			changed = true
		if car == "toyota_reiz" and material_name != "Reiz Bodycoat":
			continue
		var arrays := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var body_points := to_car * vertices
		if car == "yangwang_u9x":
			if not _recess_floor(arrays, body_points, to_car, material_name):
				continue
		elif car in ["luce_spider", "nissan_gtr_nismo"]:
			if not _move_controls(arrays, body_points, to_car, car, material_name):
				continue
		elif not _cut_panes(arrays, body_points, panes):
			continue
		var patch := ArrayMesh.new()
		patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var surface: Dictionary = patch.get("_surfaces")[0]
		surface["material"] = surfaces[i]["material"]
		surface["name"] = source.surface_get_name(i)
		# Moved controls and footwells retain their original LOD topology.
		if panes.is_empty() and surfaces[i].has("lods"):
			surface["lods"] = surfaces[i]["lods"]
		surfaces[i] = surface
		changed = true
	if not changed:
		return source
	var result := ArrayMesh.new()
	result.set("_surfaces", surfaces)
	if car == "bastion_apc":
		_add_glass(result, to_car.affine_inverse(), panes)
	elif car == "yangwang_u9x":
		_add_seat_bases(result, to_car.affine_inverse())
	return result


static func _recess_floor(arrays: Array, points: PackedVector3Array, to_car: Transform3D,
		material_name: String) -> bool:
	# The U9X exterior uses one raised slab for the footwells and both seats.
	# Only the slab reaches both bulkheads. Recess the armrests at either door.
	if material_name == "Graphite hide":
		for i in points.size():
			if absf(points[i].z) > 1.33:
				points[i].y = 0.194 if points[i].y > 0.46 else 0.161
			elif absf(absf(points[i].x) - 0.6345) < 0.001:
				points[i].x = signf(points[i].x) * 0.69
	elif material_name in ["Alcantara", "Carmine thread"]:
		# Seat piping wraps around the shoulders and joins the side bolsters.
		for i in points.size():
			points[i].z += 0.066
			points[i].y -= maxf(0.75 - points[i].y, 0.0) * 0.38
	elif material_name == "Satin carbon":
		# Lower the broad armrest clear of the elbow and inner knee.
		for i in points.size():
			points[i].y -= 0.224
			points[i].x *= 0.76
	else:
		return false
	arrays[Mesh.ARRAY_VERTEX] = to_car.affine_inverse() * points
	return true


static func _add_seat_bases(mesh: ArrayMesh, to_mesh: Transform3D) -> void:
	# Support the original bucket backrests with individual sculpted squabs.
	var pad := SphereMesh.new()
	pad.radial_segments = 20
	pad.rings = 10
	var bases := SurfaceTool.new()
	bases.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var centre := Vector3(side * 0.364, 0.308, 0.137)
		var seat := Transform3D(Basis.from_scale(Vector3(0.492, 0.241, 0.589)), centre)
		bases.append_from(pad, 0, to_mesh * seat)
		for bolster: float in [-1.0, 1.0]:
			var edge := centre + Vector3(bolster * 0.214, 0.064, 0.063)
			var roll := Transform3D(Basis.from_scale(Vector3(0.074, 0.168, 0.478)), edge)
			bases.append_from(pad, 0, to_mesh * roll)
	bases.set_material(mesh.surface_get_material(0))
	bases.commit(mesh)


static func _move_controls(arrays: Array, body_points: PackedVector3Array, to_car: Transform3D,
		car: String, material_name: String) -> bool:
	# The original Spider and R35 exteriors have their controls on the opposite
	# seat to their cockpit. Move the small, detached wheel / binnacle islands.
	var luce := car == "luce_spider"
	var centre := Vector3(0.345, 0.759, -0.188) if luce else Vector3(0.347, 0.81, -0.352)
	var size := Vector3(0.354, 0.324, 0.292) if luce else Vector3(0.399, 0.365, 0.39)
	if not luce and material_name not in ["EPDM and Panel Gaps", "Grille and Ceramic Black", "Graphite Forging"]:
		return false
	if luce and material_name.get_slice(" ", 0) not in ["02", "03", "04", "05", "07", "12", "14", "15"]:
		return false
	var bounds := AABB(centre - size * 0.5, size)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var offset := to_car.basis.inverse() * Vector3.LEFT * (centre.x * 2.0)
	var changed := false
	# Reject components that cross the box: the continuous dashboard and the
	# surround of the passenger instruments must not stretch across the cabin.
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var available := PackedByteArray()
	available.resize(positions.size())
	for i in positions.size():
		available[i] = int(bounds.has_point(body_points[i]))
	var rejected := {}
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if available[a] + available[b] + available[c] in [1, 2]:
			for j: int in [a,b,c]:
				if available[j]:
					rejected[j] = true
	if not rejected.is_empty():
		var touched := true
		while touched:
			touched = false
			for i in range(0, indices.size(), 3):
				if not (rejected.has(indices[i]) or rejected.has(indices[i+1]) or rejected.has(indices[i+2])):
					continue
				for k in 3:
					var j := indices[i+k]
					if available[j] and not rejected.has(j):
						rejected[j] = true
						touched = true
	for i in positions.size():
		if available[i] and not rejected.has(i):
			positions[i] += offset
			changed = true
	arrays[Mesh.ARRAY_VERTEX] = positions
	return changed


static func _window(center: Vector3, across: Vector3, up: Vector3, contour: PackedVector2Array,
		depth: float) -> Dictionary:
	var normal := across.cross(up).normalized()
	var planes: Array[Plane] = [Plane(normal, normal.dot(center) + depth), Plane(-normal, -normal.dot(center) + depth)]
	var corners := PackedVector3Array()
	for i in contour.size():
		var p := center + across * contour[i].x + up * contour[i].y
		var next := contour[(i+1)%contour.size()]
		var edge := center + across * next.x + up * next.y - p
		var outward := edge.cross(normal).normalized()
		planes.append(Plane(outward, outward.dot(p)))
		corners.append(p)
	return {"planes": planes, "rim": corners}


static func _rounded(half: Vector2, r: float) -> PackedVector2Array:
	var w := half.x
	var h := half.y
	return PackedVector2Array([Vector2(-w+r,-h),Vector2(w-r,-h),Vector2(w,-h+r),Vector2(w,h-r),
			Vector2(w-r,h),Vector2(-w+r,h),Vector2(-w,h-r),Vector2(-w,-h+r)])


static func _windows(car: String) -> Array:
	var panes := []
	for s: float in [-1.0, 1.0]:
		if car == "bastion_apc":
			var up := Vector3(0, 0.497, 0.558).normalized()
			var n := Vector3(0, up.z, -up.y)
			panes.append(_window(Vector3(s * 0.533, 1.849, -1.594) + n * 0.030, Vector3.RIGHT, up,
				_rounded(Vector2(0.386, 0.184), 0.042), 0.050))
			panes.append(_window(Vector3(s * 1.138, 1.845, -0.95), Vector3.BACK,
				Vector3(-s*0.316,1,0).normalized(), _rounded(Vector2(0.258, 0.086), 0.028), 0.092))
		elif car == "toyota_reiz":
			# Profiles in the door's (longitudinal, vertical) plane, just inside the seals.
			var door := PackedVector2Array([Vector2(-0.77,1.004),Vector2(-0.092,1.014),Vector2(-0.104,1.357),
				Vector2(-0.230,1.350),Vector2(-0.347,1.303),Vector2(-0.635,1.110)])
			var quarter := PackedVector2Array([Vector2(0.050,1.015),Vector2(1.00,1.010),Vector2(0.94,1.106),
				Vector2(0.757,1.225),Vector2(0.565,1.313),Vector2(0.363,1.361),Vector2(0.053,1.369)])
			for outline in [door, quarter]:
				panes.append(_window(Vector3(s*0.663,0,0), Vector3.BACK, Vector3.UP, outline, 0.15))
	if car == "toyota_reiz":
		# The original opaque greenhouse sits on a painted lid at belt height.
		panes.append(_window(Vector3(0, 0.92, 0.16), Vector3.RIGHT, Vector3.BACK,
			_rounded(Vector2(0.695, 0.93), 0.065), 0.090))
	for pane: Dictionary in panes:
		var rim: PackedVector3Array = pane.rim
		var box := AABB(rim[0], Vector3.ZERO)
		for corner in rim:
			box = box.expand(corner)
		pane.bounds = box.grow(0.16)
	return panes


static func _cut_panes(arrays: Array, points: PackedVector3Array, panes: Array) -> bool:
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var result := PackedInt32Array()
	var changed := false
	for k in range(0, indices.size(), 3):
		var a := indices[k]
		var b := indices[k+1]
		var c := indices[k+2]
		var tri := PackedVector3Array([points[a],points[b],points[c]])
		var bounds := AABB(tri[0],Vector3.ZERO).expand(tri[1]).expand(tri[2]).grow(0.00001)
		var pieces: Array = [tri]
		var cut := false
		for pane: Dictionary in panes:
			if not bounds.intersects(pane.bounds):
				continue
			var next := []
			for piece: PackedVector3Array in pieces:
				var inside := piece
				var outside := []
				for plane: Plane in pane.planes:
					var part := Geometry3D.clip_polygon(inside, -plane)
					if part.size() >= 3:
						outside.append(part)
					inside = Geometry3D.clip_polygon(inside, plane)
					if inside.size() < 3:
						break
				if inside.size() >= 3:
					next.append_array(outside)
					cut = true
				else:
					next.append(piece)
			pieces = next
		if not cut:
			result.append(a)
			result.append(b)
			result.append(c)
			continue
		changed = true
		for piece: PackedVector3Array in pieces:
			var polygon := PackedInt32Array()
			for p in piece:
				var u := Geometry3D.get_triangle_barycentric_coords(p, tri[0], tri[1], tri[2])
				if not u.is_finite():
					continue
				polygon.append(_interpolate(arrays,a,b,c,u))
			for i in range(1, polygon.size()-1):
				result.append(polygon[0])
				result.append(polygon[i])
				result.append(polygon[i+1])
	if changed:
		arrays[Mesh.ARRAY_INDEX] = result
	return changed


static func _interpolate(arrays: Array, a: int, b: int, c: int, u: Vector3) -> int:
	var id: int = arrays[Mesh.ARRAY_VERTEX].size()
	for key: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if arrays[key] != null:
			var value: Variant = arrays[key][a]*u.x + arrays[key][b]*u.y + arrays[key][c]*u.z
			arrays[key].append(value.normalized() if key == Mesh.ARRAY_NORMAL else value)
	if arrays[Mesh.ARRAY_TANGENT] != null:
		for j in 4:
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			arrays[Mesh.ARRAY_TANGENT].append(tangents[a*4+j]*u.x + tangents[b*4+j]*u.y + tangents[c*4+j]*u.z)
	return id


static func _add_glass(mesh: ArrayMesh, to_mesh: Transform3D, panes: Array) -> void:
	if not _glass:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.albedo_color = Color(0.15,0.25,0.27,0.32)
		_glass.roughness = 0.19
	var panel := SurfaceTool.new()
	panel.begin(Mesh.PRIMITIVE_TRIANGLES)
	panel.set_material(_glass)
	for pane: Dictionary in panes:
		var rim: PackedVector3Array = to_mesh * (pane.rim as PackedVector3Array)
		for i in range(1, rim.size()-1):
			for j: int in [0,i+1,i]:
				panel.add_vertex(rim[j])
	panel.generate_normals()
	panel.commit(mesh)
