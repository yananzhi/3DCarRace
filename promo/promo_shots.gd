class_name PromoShots
extends RefCounted
## Cinematic camera presets used by the race replay. All positions are in
## world space and driven only by the replayed car state, so a shot can be
## rendered from any starting frame deterministically.


static func anchor(race: RoadRace, snapshot: Array, peers: Array, shot: Dictionary) -> Dictionary:
	var kind := str(shot.get("type", "trackside"))
	if kind != "trackside" and kind != "lowfront":
		return {}
	var focus := clampi(int(shot.get("focus", 0)), 0, peers.size() - 1)
	var state: Array = snapshot[focus]
	var station: float = state[7]
	var velocity: Vector3 = state[1]
	var speed := velocity.length()
	var pass_time := float(shot.get("pass", 1.6))
	var look_ahead := float(shot.get("ahead", 12.0))
	var place := station + speed * pass_time + look_ahead
	var forward := race.track.forward_at(place)
	var right := forward.cross(Vector3.UP).normalized()
	var side := float(shot.get("side", 12.0))
	var height := float(shot.get("height", 2.2))
	var position := race.track.position_at(place) + right * side + Vector3.UP * height
	return {"position": position, "station": place}


static func pose(race: RoadRace, cars: Dictionary, peers: Array, shot: Dictionary,
		t: float, start_snapshot: Array) -> Dictionary:
	var kind := str(shot.get("type", "chase"))
	var focus := clampi(int(shot.get("focus", 0)), 0, peers.size() - 1)
	var peer: int = peers[focus]
	var rig: RoadCarVisual = race.visuals[peer]
	var car: RacerSim.Car = cars[peer]
	var p := rig.position
	var forward := -rig.basis.z
	var right := rig.basis.x
	var up := rig.basis.y
	var speed := car.velocity.length()
	var cam := p
	var target := p + up * 0.7
	var fov := float(shot.get("fov", 55.0))

	match kind:
		"orbit":
			var orbit_radius := float(shot.get("radius", 9.0))
			var orbit_height := float(shot.get("height", 2.6))
			var angle := float(shot.get("angle", 0.4)) + t * float(shot.get("rate", 0.28))
			cam = p + Vector3(cos(angle) * orbit_radius, orbit_height, sin(angle) * orbit_radius)
			target = p + Vector3.UP * 0.65
		"chase":
			var chase_dist := float(shot.get("dist", 7.0))
			var chase_side := float(shot.get("side", 0.0))
			var chase_height := float(shot.get("height", 1.75))
			cam = p - forward * chase_dist + right * chase_side + up * chase_height
			cam += right * sin(t * 0.9 + 0.6) * 0.22
			target = p + forward * (7.0 + speed * 0.09) + up * 0.8
		"side":
			var side_offset := float(shot.get("side", 7.4))
			var side_back := float(shot.get("back", 1.6))
			var side_height := float(shot.get("height", 1.35))
			cam = p + right * side_offset - forward * side_back + up * side_height
			target = p + up * 0.58
		"lead":
			var lead_ahead := float(shot.get("ahead", 5.6))
			var lead_side := float(shot.get("side", 4.2))
			var lead_height := float(shot.get("height", 1.25))
			cam = p + forward * lead_ahead + right * lead_side + up * lead_height
			target = p + up * 0.52
		"trackside", "lowfront":
			var fixed: Dictionary = anchor(race, start_snapshot, peers, shot)
			cam = fixed["position"]
			target = p + up * float(shot.get("aim_height", 0.55))
			fov = float(shot.get("fov", 38.0 if kind == "trackside" else 44.0))
		"drone":
			var drone_center := Vector3.ZERO
			var drone_weight := 0.0
			for i in peers.size():
				var other: RacerSim.Car = cars[peers[i]]
				var distance := other.position.distance_to(p)
				if distance > 95.0:
					continue
				var w := 1.0 - distance / 120.0
				drone_center += other.position * w
				drone_weight += w
			drone_center /= maxf(drone_weight, 0.001)
			var drone_side := float(shot.get("side", 8.0)) + sin(t * 0.33) * 1.2
			var drone_back := float(shot.get("back", 16.0))
			var drone_height := float(shot.get("height", 8.5)) + t * 0.22
			cam = drone_center - forward * drone_back + right * drone_side + Vector3.UP * drone_height
			target = drone_center + forward * (5.0 + speed * 0.03)
		"pack":
			var pack_center := Vector3.ZERO
			var pack_count := 0
			for i in peers.size():
				var other: RacerSim.Car = cars[peers[i]]
				if other.position.distance_to(p) < 90.0:
					pack_center += other.position
					pack_count += 1
			pack_center /= maxf(pack_count, 1)
			cam = pack_center - forward * float(shot.get("back", 9.0)) \
				+ right * float(shot.get("side", 9.0)) \
				+ Vector3.UP * float(shot.get("height", 2.4))
			target = pack_center + forward * 4.0 + Vector3.UP * 0.7
	return {"position": cam, "target": target, "fov": fov}
