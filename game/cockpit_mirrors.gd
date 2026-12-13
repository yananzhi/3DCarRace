extends Node

const CABIN_LAYER := 1 << 1
const LOCAL_BODY_LAYER := 1 << 2
const NAMES := [&"MirrorCenter", &"MirrorLeft", &"MirrorRight"]
const VIEW_SIZES := [Vector2i(264, 72), Vector2i(192, 92), Vector2i(192, 92)]
const VIEW_ANGLES := [52.0, 56.0, 57.0]
const REFRESH_INTERVAL := 1.0 / 48.0
const MIRROR_GLASS := preload("res://game/cockpit_mirror.gdshader")

var _glass: Array[MeshInstance3D] = []
var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _active := false
var _next := 0
var _refresh_time := 0.0
var _last_refresh_frame := -1


func setup(model: Node, car_id: String, view_distance := 280.0) -> bool:
	for glass_name in NAMES:
		var glass := model.find_child(glass_name, true, false) as MeshInstance3D
		if glass == null or glass.mesh == null:
			push_error("Cockpit for %s needs the %s mirror mesh" % [car_id, glass_name])
			return false
		_glass.append(glass)
	for index in _glass.size():
		var viewport := SubViewport.new()
		viewport.name = str(NAMES[index]) + "View"
		viewport.size = VIEW_SIZES[index]
		viewport.mesh_lod_threshold = 4.0
		viewport.positional_shadow_atlas_size = 0
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		var camera := Camera3D.new()
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.fov = VIEW_ANGLES[index]
		camera.near = 0.22
		camera.far = view_distance
		# A door mirror used to redraw the player's entire showroom model
		# just to show the edge of a rear fender at a few pixels across.
		camera.cull_mask &= ~(CABIN_LAYER | LOCAL_BODY_LAYER)
		viewport.add_child(camera)
		camera.current = true
		var finish := ShaderMaterial.new()
		finish.shader = MIRROR_GLASS
		finish.set_shader_parameter("rear_view", viewport.get_texture())
		_glass[index].material_override = finish
		_views.append(viewport)
		_cameras.append(camera)
	return true


func set_active(active: bool) -> void:
	_active = active
	_refresh_time = REFRESH_INTERVAL
	_next = 0
	if not active:
		for viewport in _views:
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func update_views(eye: Vector3, delta: float) -> void:
	if not _active:
		return
	# Refresh immediately on entry, then render at most one mirror per frame.
	_refresh_time += delta
	var frame := Engine.get_frames_drawn()
	if _refresh_time < REFRESH_INTERVAL or frame == _last_refresh_frame:
		return
	_refresh_time = fmod(_refresh_time, REFRESH_INTERVAL)
	_last_refresh_frame = frame
	_refresh(_next, eye)
	_next = (_next + 1) % _views.size()


func _refresh(index: int, eye: Vector3) -> void:
	var glass := _glass[index]
	var position := glass.global_position
	var from_eye := (position - eye).normalized()
	var rearward := from_eye.bounce(glass.global_basis.z.normalized())
	_cameras[index].look_at_from_position(position, position + rearward, Vector3.UP)
	_views[index].render_target_update_mode = SubViewport.UPDATE_ONCE
