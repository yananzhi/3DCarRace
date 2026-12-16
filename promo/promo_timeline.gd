class_name PromoTimeline
extends RefCounted
## Reads the deterministic race timeline written by sim_race.gd and applies
## individual frames to the live race rigs.

const MAGIC := 0x44525431


static func load_timeline(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("cannot open timeline: " + path)
		return {}
	if file.get_32() != MAGIC:
		push_error("bad timeline magic: " + path)
		return {}
	file.get_32()  # version
	var fps := float(file.get_32())
	var track_id := file.get_pascal_string()
	var peers: Array = []
	var cars := {}
	var names := {}
	var paints := {}
	var peer_count := file.get_32()
	for i in peer_count:
		var raw := file.get_32()
		var peer := raw if raw < 0x80000000 else raw - 0x100000000
		var car_id := file.get_pascal_string()
		var paint := file.get_pascal_string()
		var display := file.get_pascal_string()
		peers.append(peer)
		cars[peer] = car_id
		paints[peer] = paint
		names[peer] = display
	var frame_count := file.get_32()
	var frames: Array = []
	frames.resize(frame_count)
	for i in frame_count:
		var size := file.get_32()
		var payload := file.get_buffer(size)
		frames[i] = bytes_to_var(payload)
	file.close()
	return {
		"track": track_id, "fps": fps, "peers": peers, "cars": cars,
		"paints": paints, "names": names, "frames": frames,
	}


static func create_cars(race: RoadRace, peers: Array) -> Dictionary:
	var result := {}
	for peer: int in peers:
		var car := RacerSim.Car.new()
		car.spec = race.cars[peer].spec
		result[peer] = car
	return result


static func apply_frame(race: RoadRace, cars: Dictionary, peers: Array,
		snapshot: Array, delta: float, snap_lights := false) -> void:
	for i in peers.size():
		var peer: int = peers[i]
		var car: RacerSim.Car = cars[peer]
		car.apply_snapshot(snapshot[i])
		var rig: RoadCarVisual = race.visuals[peer]
		rig.visible = not car.retired
		if car.retired:
			continue
		var basis := race.track.surface_basis_at(car.track_s, car.yaw)
		rig.transform = Transform3D(basis, car.position)
		rig.animate_drive(delta, car)
		if snap_lights:
			rig.apply_lights(car.lamps, car.brake, true, car.boost and car.vortex_unlocked())
