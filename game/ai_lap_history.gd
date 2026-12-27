extends RefCounted

const MAX_RECORDS := 50
const RANKED_RECORDS := 25
const CATCH_UP_LIMIT := 1.10

var stations := PackedFloat32Array()
var _records: Array[Dictionary] = []
var _path: String

func _init(track: RaceTrack, track_id: String) -> void:
	_path = "user://ai_laps_v1_%s.bin" % track_id.uri_encode()
	var spacing := 100.0 if track.length >= 5000.0 else 50.0
	var segments := ceili(track.length / spacing)
	for i in range(segments + 1):
		stations.append(track.length * float(i) / segments)
	var file := FileAccess.open(_path, FileAccess.READ)
	if not file:
		return
	var saved: Variant = file.get_var()
	if saved is Array:
		for row: Variant in saved:
			if _valid_record(row):
				add_record(row)

func _valid_record(row: Variant) -> bool:
	if not row is Dictionary or not row.get("ms") is PackedInt32Array \
			or not row.get("lane") is PackedFloat32Array:
		return false
	var times: PackedInt32Array = row["ms"]
	var lanes: PackedFloat32Array = row["lane"]
	if times.size() != stations.size() or lanes.size() != stations.size() or times[0] != 0:
		return false
	for i in times.size():
		if not is_finite(lanes[i]) or (i > 0 and times[i] <= times[i - 1]):
			return false
	return true

func add_record(row: Dictionary) -> void:
	var index := _records.size()
	for i in _records.size():
		if row["ms"][-1] < _records[i]["ms"][-1]:
			index = i
			break
	_records.insert(index, row)
	if _records.size() > MAX_RECORDS:
		_records.remove_at(randi_range(1, _records.size() - 2))

func save() -> void:
	var temporary := "%s.%d.tmp" % [_path, OS.get_process_id()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file:
		push_warning("Could not open AI lap history for writing: %s" % _path)
		return
	file.store_var(_records)
	file.close()
	if DirAccess.rename_absolute(temporary, _path) != OK:
		push_warning("Could not replace AI lap history: %s" % _path)

func select_by_level(level_count: int) -> Dictionary:
	var selected := {}
	var count := mini(RANKED_RECORDS, _records.size())
	var groups := mini(level_count, count)
	for group in groups:
		var first := floori(float(group * count) / groups)
		var last := floori(float((group + 1) * count) / groups) - 1
		var level := level_count - 1 - roundi(float(group * (level_count - 1)) / maxi(1, groups - 1))
		selected[level] = _records[0 if group == 0 else randi_range(first, last)]
	return selected

class Recorder:
	var _track: RaceTrack
	var _stations: PackedFloat32Array
	var _times := PackedInt32Array()
	var _lanes := PackedFloat32Array()
	var _lap_start := 0.0
	var _lap := 0
	var _valid := false
	var _reset_until := 0.0
	var _last_distance := 0.0
	var _last_time := 0.0
	var _last_lane := 0.0

	func _init(track: RaceTrack, stations: PackedFloat32Array) -> void:
		_track = track
		_stations = stations

	func observe(car: RacerSim.Car, elapsed: float) -> Dictionary:
		var completed := {}
		if car.wrecked() or car.reset_until != _reset_until or car.flying() or car.lap_incomplete:
			_valid = false
		_reset_until = car.reset_until
		if car.started_lap and car.lap_started_at != _lap_start:
			var crossing := clampf(inverse_lerp(_last_time, elapsed, car.lap_started_at), 0.0, 1.0)
			var lane := lerpf(_last_lane, car.lateral, crossing)
			if _valid and car.laps == _lap + 1 and car.last_lap > 0.0:
				_sample_until(_stations[-1], car.lap_started_at, lane)
				if _times.size() == _stations.size():
					completed = {"ms": _times, "lane": _lanes}
			_lap_start = car.lap_started_at
			_lap = car.laps
			_times = PackedInt32Array([0])
			_lanes = PackedFloat32Array([lane])
			_valid = not car.wrecked() and not car.flying() and not car.lap_incomplete
			_last_distance = 0.0
			_last_time = _lap_start
			_last_lane = lane
		if car.started_lap:
			var distance := car.progress - float(car.laps) * _track.length
			if _valid:
				_sample_until(distance, elapsed, car.lateral)
			_last_distance = distance
		_last_time = elapsed
		_last_lane = car.lateral
		return completed

	func _sample_until(distance: float, at: float, lane: float) -> void:
		while _times.size() < _stations.size() and _stations[_times.size()] <= distance:
			var fraction := inverse_lerp(_last_distance, distance, _stations[_times.size()])
			var milliseconds := roundi((lerpf(_last_time, at, fraction) - _lap_start) * 1000.0)
			_times.append(maxi(_times[-1] + 1, milliseconds))
			_lanes.append(lerpf(_last_lane, lane, fraction))

class Playback:
	var _stations: PackedFloat32Array
	var _times: PackedInt32Array
	var _lanes: PackedFloat32Array
	var _segment := -1
	var _lap_start := -1.0
	var _target := 0.0

	func _init(stations: PackedFloat32Array, record: Dictionary) -> void:
		_stations = stations
		_times = record["ms"]
		_lanes = record["lane"]

	func speed_at(distance: float, elapsed: float, lap_start: float) -> float:
		var segment := _segment_at(distance)
		if segment != _segment or lap_start != _lap_start:
			_segment = segment
			_lap_start = lap_start
			var end := _stations[segment + 1]
			var reference_time := (_times[segment + 1] - _times[segment]) * 0.001
			var reference_speed := (end - _stations[segment]) / reference_time
			var remaining_time := _times[segment + 1] * 0.001 - (elapsed - lap_start)
			var cap := reference_speed * CATCH_UP_LIMIT
			_target = cap
			if remaining_time > 0.0:
				_target = clampf((end - distance) / remaining_time, 0.0, cap)
		return _target

	func lane_at(distance: float) -> float:
		var station := fposmod(distance, _stations[-1])
		var segment := _segment_at(station)
		var fraction := inverse_lerp(_stations[segment], _stations[segment + 1], station)
		return lerpf(_lanes[segment], _lanes[segment + 1], fraction)

	func _segment_at(distance: float) -> int:
		return clampi(_stations.bsearch(distance, false) - 1, 0, _stations.size() - 2)
