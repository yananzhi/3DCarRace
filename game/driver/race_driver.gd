extends Node3D
## Driver coordinates are relative to the seated eyes. Both views use the
## same glove bind point at the centre of the rim's cross-section.

const MODEL := preload("res://game/driver/ridge_driver.glb")
const GRIP_RAKE := 0.53
const WRIST := Vector3(0.013, -0.074, 0.082)
const WHEEL_GAIN := 2.65

# Exterior carpet height above the road, knee spacing and forward reach.
const FOOTWELLS := {
	"yangwang_u9x": {"height": 0.194, "width": 0.88, "reach": 0.91},
	"ford_mustang_boss_429": {"height": 0.264, "width": 1.0, "reach": 0.90},
}

# The exterior and the camera-mounted interiors are separately authored.
# Eye in the exterior seat, exterior column centre, rim radius, column pitch.
const SEATS := {
	"luce_spider": [Vector3(-0.345, 1.075, 0.245), Vector3(-0.345, 0.769, -0.132), 0.148, -23.0],
	"nissan_gtr_nismo": [Vector3(-0.347, 1.155, 0.19), Vector3(-0.347, 0.798, -0.265), 0.155, -18.0],
	"toyota_reiz": [Vector3(-0.39, 1.089, -0.135), Vector3(-0.39, 0.748, -0.610), 0.176, -16.0],
	"toyota_ae86": [Vector3(0.353, 1.113, 0.16), Vector3(0.353, 0.715, -0.304), 0.161, -14.0],
	"bastion_apc": [Vector3(-0.51, 1.818, -0.785), Vector3(-0.51, 1.455, -1.273), 0.178, -15.0],
	"lamborghini_countach": [Vector3(-0.35, 0.914, 0.176), Vector3(-0.335, 0.628, -0.34), 0.143, -17.0],
	"porsche_911": [Vector3(-0.366, 1.132, 0.18), Vector3(-0.375, 0.845, -0.305), 0.170, -18.0],
}
var _upper: Array[MeshInstance3D] = []
var _lower: Array[MeshInstance3D] = []
var _hands: Array[MeshInstance3D] = []
var _seat_centre := Vector3.ZERO
var _wheel_radius := 0.165
var _column := Transform3D.IDENTITY
var _moving_wheel: Node3D
var _moving_rest: Basis
var _angle := 0.0


func _load_parts(cabin: bool, fittings: bool, layers: int, shadows: bool) -> void:
	var model := MODEL.instantiate()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var key := str(part.name)
		if (key == "SeatedDriver" and cabin) or (key in ["CabWheel", "CabSeat"] and not fittings):
			continue
		part.owner = null
		part.reparent(self, false)
		part.transform = Transform3D.IDENTITY
		part.layers = layers
		if not shadows:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not cabin:
			part.visibility_range_end = 75.0
	model.free()
	for suffix in ["L", "R"]:
		_upper.append(get_node("UpperSleeve_" + suffix))
		_lower.append(get_node("LowerSleeve_" + suffix))
		_hands.append(get_node("Glove_" + suffix))


func fit_cockpit(wheel: Node3D, cabin_layer: int) -> void:
	_load_parts(true, false, cabin_layer, false)
	_column = _relative_pose(wheel, get_parent())
	# Measure the authored rim in its own frame (the hub is sometimes a separate mesh).
	var rim := wheel.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var bounds := _relative_pose(rim, wheel) * rim.get_aabb()
	_wheel_radius = bounds.size.x * 0.5 - 0.016
	# The cockpit artist offsets the column for composition. Keep the shoulders
	# behind that column even in the right-hand-drive cockpit.
	_seat_centre = Vector3(_column.origin.x, 0, minf(0.055, _column.origin.z + 0.55))
	# Fit the bent knees just beyond the rim. The camera-space dashboards
	# have their own depth and offset, independent of the exterior seat.
	var knees := get_node("RacingLegs") as MeshInstance3D
	var reach := -_column.origin.z + 0.08
	knees.scale.x = 0.70
	knees.position = Vector3(_column.origin.x, 0.505 - reach * 0.60, 0.378 - reach)
	pose_hands(0.0)


func _relative_pose(node: Node3D, ancestor: Node) -> Transform3D:
	# Cockpit setup runs before its camera enters the scene tree.
	var pose := node.transform
	var parent := node.get_parent() as Node3D
	while parent != null and parent != ancestor:
		pose = parent.transform * pose
		parent = parent.get_parent() as Node3D
	return pose


func fit_exterior(spec: CarSpec, car_frame: Transform3D, model: Node3D, shadows: bool) -> void:
	var fit: Array = SEATS.get(spec.id, [spec.driver_eye, spec.driver_eye + Vector3(0, -0.33, -0.48), 0.165, -15.0])
	var eye: Vector3 = fit[0]
	global_transform = car_frame.translated_local(eye)
	var fittings := spec.id in ["toyota_reiz", "bastion_apc"] or (spec.id == "nissan_gtr_nismo" and model.scene_file_path.ends_with("body_race.glb"))
	_load_parts(false, fittings, 1, shadows)
	if FOOTWELLS.has(spec.id):
		var well: Dictionary = FOOTWELLS[spec.id]
		var legs := get_node("RacingLegs") as MeshInstance3D
		legs.position.y = well.height - eye.y - legs.get_aabb().position.y
		legs.scale = Vector3(well.width, 1.0, well.reach)
	_column = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(fit[3])), fit[1] - eye)
	_wheel_radius = fit[2]
	_moving_wheel = model.find_child("SteeringWheel", true, false) as Node3D
	if not _moving_wheel:
		_moving_wheel = model.find_child("Cabin Wheel", true, false) as Node3D
	if fittings:
		_moving_wheel = get_node("CabWheel")
		_moving_wheel.transform = _column.scaled_local(Vector3.ONE * _wheel_radius / 0.165)
		if spec.id in ["toyota_reiz", "bastion_apc"]:
			var passenger := get_node("CabSeat").duplicate() as MeshInstance3D
			passenger.name = "PassengerSeat"
			passenger.position.x = -2.0 * eye.x
			add_child(passenger)
			_add_cab_lining(eye, spec.id == "bastion_apc", shadows)
	if _moving_wheel:
		_moving_rest = _moving_wheel.basis
	pose_hands(0.0)


func _add_cab_lining(eye: Vector3, utility: bool, shadows: bool) -> void:
	# Inside the newly opened windows, close the headliner, dash and rear
	# bulkhead. The original cars used their opaque glazing as the interior.
	var width := 1.0 if utility else 0.69
	var top := 2.071 if utility else 1.271
	var sill := 1.62 if utility else 0.838
	var front := -1.65 if utility else -0.82
	var rear := -0.19 if utility else 1.115
	var console := front + (0.32 if utility else 0.28)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#303b40")
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(mat)
	# Taper the Reiz headliner under the curved roof and clear the helmet at y = 1.249.
	var inside_top := top - 0.08 if utility else 1.255
	var front_half_width := width * 0.84 if utility else 0.43
	var rear_top := rear if utility else 0.68
	var top_front := -1.28 if utility else -0.10
	for ring: Array in [
		[Vector3(-width,sill,front), Vector3(width,sill,front), Vector3(width,sill-0.045,console), Vector3(-width,sill-0.045,console)],
		[Vector3(-width,sill-0.045,console), Vector3(width,sill-0.045,console), Vector3(width,sill-0.21,console), Vector3(-width,sill-0.21,console)],
		[Vector3(-width,sill-0.42,rear), Vector3(width,sill-0.42,rear), Vector3(width,inside_top if utility else sill,rear), Vector3(-width,inside_top if utility else sill,rear)],
		[Vector3(-front_half_width,inside_top,top_front), Vector3(front_half_width,inside_top,top_front), Vector3(width*0.84,top,rear_top), Vector3(-width*0.84,top,rear_top)],
	]:
		for j: int in [0,1,2,0,2,3]:
			surface.add_vertex(ring[j] - eye)
	surface.generate_normals()
	var lining := MeshInstance3D.new()
	lining.name = "CabinLining"
	lining.mesh = surface.commit()
	lining.visibility_range_end = 75.0
	if not shadows:
		lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lining)


func steer(turn: float, delta: float) -> void:
	var next := lerpf(_angle, -turn * WHEEL_GAIN, 1.0 - exp(-delta * 12.0))
	if absf(next - _angle) < 0.00001:
		return
	_angle = next
	if _moving_wheel:
		_moving_wheel.basis = _moving_rest * Basis(Vector3.BACK, _angle)
	pose_hands(_angle)


func pose_hands(wheel_angle: float) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var orientation := _column.basis * Basis(Vector3.BACK, wheel_angle + side * GRIP_RAKE)
		var grip := _column.origin + orientation.x * (side * _wheel_radius)
		_hands[i].transform = Transform3D(orientation, grip)
		var wrist := grip + orientation * Vector3(side * WRIST.x, WRIST.y, WRIST.z)
		var shoulder := _seat_centre + Vector3(side * 0.177, -0.220, 0.073)
		var reach := wrist - shoulder
		var along := reach.normalized()
		var pole := Vector3(side * 0.51, -1.0, 0.45)
		var bend := (pole - along * pole.dot(along)).normalized()
		# Equal-length upper and lower links bend outward and down from the shoulder.
		var half_reach := reach.length() * 0.5
		var depth := sqrt(maxf(0.0012, 0.298 * 0.298 - half_reach * half_reach))
		var elbow := shoulder + reach * 0.5 + bend * depth
		_upper[i].transform = _segment(shoulder, elbow, 0.263)
		_lower[i].transform = _segment(elbow, wrist, 0.273)


func _segment(start: Vector3, end: Vector3, rest_length: float) -> Transform3D:
	var axis := end - start
	var up := axis.normalized()
	var right := (Vector3.RIGHT - up * up.x).normalized()
	return Transform3D(Basis(right, axis / rest_length, right.cross(up)), start)
