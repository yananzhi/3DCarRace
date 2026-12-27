extends SceneTree
## Run headless for wiring/layout checks, or with GL Compatibility for frozen
## frame checks and screenshots in builds/Temp/. Uses an isolated replay store.

const Editor := preload("res://ui/practice_segment.gd")
var _failures := 0
var _checks := 0
var _graphics := false

class TestSettings extends ReplaySettings:
	func save_local() -> void:
		pass

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("SEGMENT UI: " + reason)

func _settle() -> void:
	for frame in 4:
		await process_frame
	if _graphics:
		await RenderingServer.frame_post_draw

func _capture(name: String) -> void:
	if not _graphics:
		return
	DirAccess.make_dir_recursive_absolute("res://builds/Temp")
	root.get_texture().get_image().save_png("res://builds/Temp/" + name + ".png")

func _run() -> void:
	_graphics = DisplayServer.get_name() != "headless"
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	var spec := TrackCatalog.TRACKS[0]
	var track := spec.course.instantiate() as RaceTrack
	root.add_child(track)
	if _graphics:
		track.build_visuals(0)
	var editor := Editor.new()
	root.add_child(editor)
	editor.setup(track, spec, 0, 100.0, 350.0, 3.0, false)
	await _settle()
	_expect(editor._preview._viewport.find_world_3d() == track.get_world_3d(), "practice preview reuses the live world")
	_expect(editor._start.get_global_rect().end.y <= root.size.y, "practice start button fits 16:9")
	_capture("practice-segment-wide")
	var first_pixels := PackedByteArray()
	if _graphics:
		first_pixels = editor._preview._viewport.get_texture().get_image().get_data()
	editor._set_gate("b", 700.0)
	await _settle()
	var selected_position := editor._preview._camera.position
	if _graphics:
		var moved_pixels := editor._preview._viewport.get_texture().get_image().get_data()
		_expect(first_pixels != moved_pixels, "dragging B renders a different road frame")
		await _settle()
		_expect(moved_pixels == editor._preview._viewport.get_texture().get_image().get_data(), "idle practice preview holds its exact rendered frame")
	_expect(editor._preview._camera.position == selected_position, "idle preview camera does not advance")
	root.size = Vector2i(1024, 768)
	await _settle()
	_expect(editor._start.get_global_rect().end.y <= root.size.y \
		and editor._preview.get_global_rect().end.x <= root.size.x, "practice controls fit 4:3")
	_capture("practice-segment-4by3")
	editor.queue_free()
	await process_frame
	# Build a real trajectory on the current route for the analysis preview.
	ReplayStore.root_override = "user://segment_ui_verify_%d" % OS.get_process_id()
	var store := ReplayStore.new()
	store.set_root_for_test(ReplayStore.root_override)
	var session := RecordingSession.new(store, {"mode": "practice", "practice_id": "segment_ui",
		"track_id": spec.id, "layout_revision": spec.layout_revision, "track_length_m": track.length,
		"car_id": "luce_spider", "rules": {}, "time_base": "local"}, 10.0)
	session.begin()
	var sim := RacerSim.new(track, 0)
	var car := sim.spawn(CarCatalog.CARS[0], 0)
	for tick in 601:
		var station := 100.0 + float(tick)
		sim._place(car, station, 0.0)
		car.velocity = track.forward_at(station) * 60.0
		session.on_physics_sample(RecordingSession.make_frame(car, RacerSim.neutral(), track, float(tick) / 60.0))
	var anchor := {"tick": 600.0, "t_us": 10000000, "pos": car.position, "speed_kph": 216.0}
	session.end_practice_section(anchor, 0)
	var analysis := DrivingAnalysis.new()
	root.add_child(analysis)
	analysis.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var profile := DriverProfile.new()
	profile.quality = 0
	analysis.open_with(profile, store, ReplaySettings.new())
	analysis._show_tab("segment")
	await _settle()
	var page := analysis._segment_page
	_expect(page._preview_track != null and not page._scene_preview._pose.is_empty(), "analysis uses the same scene-preview widget")
	_expect(page._timeline.get_global_rect().end.y <= root.size.y, "analysis timeline fits 4:3")
	_capture("analysis-segment-4by3")
	root.size = Vector2i(1280, 720)
	await _settle()
	_expect(page._timeline.get_global_rect().end.y <= root.size.y, "analysis timeline fits 16:9")
	_capture("analysis-segment-wide")
	var time := page._range_min + (page._range_max - page._range_min) / 2
	page._timeline.preview_set_point("a", time)
	await _settle()
	_expect(page._scene_preview._pose.get("pos") == page._preview_track.pose_at(time).get("pos"), "analysis A drag seeks the scene immediately")
	var held := page._scene_preview._camera.position
	await _settle()
	_expect(page._scene_preview._camera.position == held and not page._playing_preview, "analysis scrub remains frozen after release")
	analysis._show_tab("library")
	_expect(page._scene_preview._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "hidden preview stops rendering")
	analysis.queue_free()
	track.queue_free()
	await process_frame
	await process_frame
	await _race_ui_check(store, spec, profile)
	print("SEGMENT UI checks: %d checked, %d failure(s)" % [_checks, _failures])
	quit(1 if _failures else 0)

func _race_ui_check(store: ReplayStore, spec: TrackSpec, profile: DriverProfile) -> void:
	profile.show_lap_rank = false
	profile.music_enabled = false
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var race := RoadRace.new()
	race.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(race)
	await race.setup({1: {"slot": 0, "name": "UI check", "car": "luce_spider"}},
		null, profile, layer, spec, false, false, "", store, false, TestSettings.new())
	race.stage = RoadRace.Stage.RUNNING
	race.toggle_pause()
	race._hud_action("ab_edit")
	var editor := race.hud.overlay as Editor
	_expect(editor != null and race.paused_menu, "live race opens the selector from its pause menu")
	if _graphics:
		_expect(root.get_camera_3d() == race.camera, "small preview preserves the live racing camera")
	editor._set_gate("a", 100.0)
	editor._set_gate("b", 200.0)
	editor.start_requested.emit(100.0, 200.0, 2.0)
	await _settle()
	_capture("practice-segment-countdown")
	var position: Vector3 = race.cars[1].position
	for tick in 120:
		race._physics_process(RacerSim.STEP)
	_expect(race._ab_ready_in == 0.0 and race.cars[1].position == position, "full live countdown holds the car at A")
	race._process(0.1)
	_expect(race.hud.overlay == null, "countdown releases the screen when preparation ends")
	race.toggle_pause()
	race._hud_action("ab_end")
	_expect(race.paused_menu and race._ab_snapshot.is_empty(), "live pause-menu end action removes the loop")
	race.queue_free()
	layer.queue_free()
	await process_frame
	await process_frame
	# Let the dummy audio driver retire the race's looping sample playbacks.
	if _graphics:
		await create_timer(0.15).timeout
