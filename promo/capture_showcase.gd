extends SceneTree

const StudioScript := preload("res://promo/promo_studio.gd")

class ShowcaseDirector extends Node:
	var studio
	var car
	var duration := 8.0
	var fps := 30.0
	var start_yaw := 172.0
	var popup_lights := false
	var _tick := 0
	var _total := 0

	func begin(studio_node, car_node, seconds: float, yaw: float, popup: bool) -> void:
		studio = studio_node
		car = car_node
		duration = seconds
		start_yaw = yaw
		popup_lights = popup
		_total = int(round(duration * fps))
		print("CAPTURE_START ", Engine.get_frames_drawn(), " total=", _total)

	func _process(_delta: float) -> void:
		if _tick > _total:
			get_tree().quit()
			return
		var t := float(_tick) / fps
		var u := clampf(t / duration, 0.0, 1.0)
		studio.set_turntable_yaw(start_yaw + 360.0 * u)
		studio._place_camera(sin(u * PI) * 0.040)
		if popup_lights and _tick == int(_total * 0.48):
			car.apply_lights(true, false)
		_tick += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4:
		push_error("usage: <car_id> <paint_id> <seconds> <start_yaw> [popup]")
		quit(1)
		return
	var car_id := args[0]
	var paint_id := args[1]
	var seconds := float(args[2])
	var yaw := float(args[3])
	var popup := args.size() > 4 and args[4] == "popup"
	var spec := CarCatalog.get_car(car_id)
	var studio := StudioScript.new()
	root.add_child(studio)
	studio.setup(spec, paint_id, 1)
	studio.set_turntable_yaw(yaw)
	studio.car.apply_lights(not popup, false, true)
	for frame in 16:
		await RenderingServer.frame_post_draw
		await process_frame
	var director := ShowcaseDirector.new()
	root.add_child(director)
	director.begin(studio, studio.car, seconds, yaw, popup)
