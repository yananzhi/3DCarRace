extends SceneTree

const StudioScript := preload("res://promo/promo_studio.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0]
	root.size = Vector2i(1280, 720)
	root.mode = Window.MODE_WINDOWED
	var studio := StudioScript.new()
	root.add_child(studio)
	var entries := [
		["luce_spider", "factory", 172.0],
		["lamborghini_countach", "factory", 170.0],
		["porsche_911", "pearl_white", 172.0],
		["nissan_gtr_nismo", "factory", 172.0],
		["toyota_ae86", "factory", 170.0],
		["toyota_reiz", "factory", 172.0],
		["ford_mustang_boss_429", "factory", 171.0],
		["yangwang_u9x", "factory", 172.0],
		["bastion_apc", "factory", 172.0],
	]
	var first := true
	for entry: Array in entries:
		var spec := CarCatalog.get_car(str(entry[0]))
		if first:
			studio.setup(spec, str(entry[1]), 1)
			first = false
		else:
			studio._show_car(spec, str(entry[1]))
			studio._place_camera(0.0)
		studio.set_turntable_yaw(float(entry[2]))
		for frame in 12:
			await RenderingServer.frame_post_draw
			await process_frame
		var image := root.get_texture().get_image()
		var path := folder.path_join("%s.png" % spec.id)
		var err := image.save_png(path)
		print("PREVIEW ", spec.id, " ", err, " ", path)
	quit()
