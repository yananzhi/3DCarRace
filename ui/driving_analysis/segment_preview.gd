extends VBoxContainer
## An on-demand road camera. UPDATE_ONCE holds the last rendered frame while
## the user is not scrubbing; it never takes over the game's main camera.

var _viewport: SubViewport
var _camera: Camera3D
var _scene: Node3D
var _caption: Label
var _image: TextureRect
var _spec: TrackSpec
var _quality := 0
var _shared_world: World3D
var _layout_revision := -1
var _pose: Dictionary = {}
var preview_height := 160.0

func _ready() -> void:
	add_theme_constant_override("separation", 5)
	_caption = RaceUI.label("场景预览 · 拖动 A/B 查看位置", 15, RaceUI.SUBTLE)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_caption)
	var frame := RaceUI.surface(RaceUI.INK, 0)
	add_child(frame)
	_image = TextureRect.new()
	_image.custom_minimum_size.y = preview_height
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_image)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(640, 360)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	_viewport.gui_disable_input = true
	add_child(_viewport)
	_image.texture = _viewport.get_texture()
	_camera = Camera3D.new()
	_camera.fov = 65.0
	_camera.near = 0.12
	_camera.far = 1800.0
	_camera.cull_mask &= ~(RaceCockpit.Mirrors.CABIN_LAYER | RaceCockpit.Mirrors.LOCAL_BODY_LAYER)
	_viewport.add_child(_camera)
	_camera.make_current()
	visibility_changed.connect(_on_visibility_changed)

func configure(spec: TrackSpec, quality: int, shared_world: World3D = null,
		layout_revision := -1) -> void:
	if _spec == spec and _quality == quality and _shared_world == shared_world \
			and _layout_revision == layout_revision:
		return
	_spec = spec
	_quality = quality
	_shared_world = shared_world
	_layout_revision = layout_revision
	_pose = {}
	if _scene:
		_viewport.remove_child(_scene)
		_scene.queue_free()
		_scene = null
	_viewport.own_world_3d = shared_world == null
	_viewport.world_3d = shared_world
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_image.hide()

func show_pose(pose: Dictionary, caption := "场景预览") -> void:
	_pose = pose
	_caption.text = caption + " · 停止拖动后定格"
	if not bool(pose.get("ok", false)):
		unavailable("该位置缺少录制画面，请拖回有记录的位置。")
		return
	_render_pose()

func unavailable(message: String) -> void:
	_pose = {}
	_caption.text = message
	_image.hide()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _render_pose() -> void:
	if _pose.is_empty() or not is_visible_in_tree():
		return
	if _spec == null or (_layout_revision >= 0 and _layout_revision != _spec.layout_revision):
		unavailable("该记录的赛道布局已变化，无法预览原场景。")
		return
	if DisplayServer.get_name() != "headless" and _shared_world == null and _scene == null:
		_scene = _spec.course.instantiate() as Node3D
		_viewport.add_child(_scene)
		_scene.call("build_visuals", _quality)
		_scene.process_mode = Node.PROCESS_MODE_DISABLED
	var pos: Vector3 = _pose["pos"]
	var basis: Basis = _pose.get("basis", Basis.IDENTITY)
	var forward := -basis.z.normalized()
	_camera.position = pos + basis.y * 1.5
	_camera.look_at(pos + forward * 35.0 + basis.y, basis.y)
	_image.show()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_render_pose()
	elif _viewport:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
