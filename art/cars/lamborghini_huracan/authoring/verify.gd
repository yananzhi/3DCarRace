extends SceneTree

const SPEC: CarSpec = preload("res://art/cars/lamborghini_huracan/car.tres")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for close: bool in [true, false]:
		var rig := RoadCarVisual.new()
		root.add_child(rig)
		rig.configure(SPEC, SPEC.default_paint, close, true, true, "factory", true)
		assert(rig.shell != null and rig.wheels.size() == 4 and rig.steering.size() == 2)
		assert(rig.head.size() and rig.tail.size() and rig._paint_materials.size())
		for key in ["FL","FR","RL","RR"]:
			var steer := rig.model.find_child("Steer_" + key, true, false) as Node3D
			assert(steer.get_node("Wheel_" + key) in rig.wheels)
			assert(is_equal_approx(absf(steer.position.z), SPEC.wheelbase / 2))
			assert(is_equal_approx(steer.position.y, SPEC.wheel_radius))
		for key in CarCatalog.GARAGE_PAINTS:
			var paint := CarCatalog.paint_color(SPEC, key)
			rig.set_paint(paint, key)
			for finish in rig._paint_materials:
				assert(finish.albedo_color.is_equal_approx(paint))
		rig.apply_lights(false, false)
		assert(rig.head[0].emission_energy_multiplier < 0.1)
		var car := RacerSim.Car.new()
		car.spec = SPEC
		car.wheel_speed = 29.0
		car.turn = 0.22
		car.brake = true
		car.lamps = true
		rig.animate_drive(.1, car)
		assert(rig.head[0].emission_energy_multiplier > 2 and rig.tail[0].emission_energy_multiplier > 3)
		assert(absf(rig.shell.rotation.z) > .01 and absf(rig.shell.rotation.x) > .01)
		for hub in rig.steering:
			assert(absf(hub.rotation.y) > .01)
		for wheel in rig.wheels:
			assert(absf(wheel.rotation.x) > .01)
		rig.set_jets(true)
		assert(rig.jets.size() == 2 and rig.jets[1].visible)
		print("Exterior OK close=", close, " paint surfaces=", rig._paint_materials.size(), " jets=", rig.jets[1].position)
		rig.free()
	var cabin := RaceCockpit.new()
	root.add_child(cabin)
	var color := CarCatalog.paint_color(SPEC, "electric_cyan")
	assert(cabin.setup(SPEC, color, "electric_cyan"))
	cabin.set_active(true)
	cabin.update_instruments(186.4, .36, .15, .75)
	assert(cabin._speed.text == "186" and absf(cabin._wheel_angle) > .1 and absf(cabin._tach_angle) > .1)
	var painted := false
	for part in cabin.find_children("*","MeshInstance3D",true,false):
		for i in part.get_surface_override_material_count():
			var mat := part.get_surface_override_material(i) as StandardMaterial3D
			if mat and mat.albedo_color.is_equal_approx(color):
				painted = true
	assert(painted)
	for i in 3:
		var pane := cabin._mirrors._glass[i]
		var rays := pane.global_position.normalized().bounce(pane.global_basis.z.normalized())
		var uv: PackedVector2Array = pane.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var area := Rect2(uv[0], Vector2.ZERO)
		for p in uv:
			area = area.expand(p)
		assert(area.size.is_equal_approx(Vector2.ONE))
		assert(rays.z > .8 and rays.y < 0 and absf(rays.x - [0,-.43,.43][i]) < .04)
		print(pane.name, " direction=", rays, " UV=", area.size)
	cabin.free()
	for item in [SPEC, CarCatalog.CARS[0], CarCatalog.get_car("lamborghini_countach"), CarCatalog.get_car("tesla_roadster_rocket")]:
		print(item.id, " kg=", item.mass_kg, " 0-100=", RacerSim.bench_acceleration(item))
	var course := TrackCatalog.find_track("solana_strait").course.instantiate() as RaceTrack
	var sim := RacerSim.new(course, 1)
	var driver := RaceAI.new(RaceAI.Level.EXPERT)
	var test_car := sim.spawn(SPEC, 0)
	var field := {1: test_car}
	var peak_speed := 0.0
	var peak_impact := 0.0
	for tick in range(1, ceili(320.0 / RacerSim.STEP)):
		var elapsed := tick * RacerSim.STEP
		sim.step(test_car, driver.command(course, test_car, field, elapsed), elapsed)
		peak_speed = maxf(peak_speed, test_car.velocity.length() * 3.6)
		peak_impact = maxf(peak_impact, test_car.impact_strength)
		if test_car.finished_at > 0.0:
			break
	print("Solana expert: laps=", test_car.laps, " time=", test_car.finished_at,
			" peak_kph=", peak_speed, " health=", test_car.health, " impact=", peak_impact)
	assert(test_car.laps == 1)
	course.free()
	print("HURACAN_ASSETS_OK")
	quit()
