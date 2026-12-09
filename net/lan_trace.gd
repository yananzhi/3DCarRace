extends RefCounted

const DIRECTORY := "user://lan_traces"
const CAPACITY := 2048
const FLUSH_US := 1_000_000
const HEADER := "event,race_id,local_peer,tick,sim_s,phase,send_us,recv_us,frame_us,car_peer,x,y,z,ack,send_error,dropped_rows,sample_us,duration_us,station_m,detail"

var _pending: Array[Array] = []
var _draining: Array[Array] = []
var _count := 0
var _dropped := 0
var _next_flush_us := 0
var _flush_requested := false
var _stopping := false
var _mutex := Mutex.new()
var _wake := Semaphore.new()
var _thread := Thread.new()

func start() -> bool:
	_pending.resize(CAPACITY)
	_draining.resize(CAPACITY)
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := "%s/%s-%d.csv" % [DIRECTORY, stamp, OS.get_process_id()]
	var error := _thread.start(_write_log.bind(path))
	if error != OK:
		push_warning("LAN trace writer could not start: " + error_string(error))
	return error == OK

func record_snapshot(event: String, race_id: String, local_peer: int, state: Dictionary,
		recv_us: int, frame_us: int, send_error: int = OK) -> void:
	var cars: Dictionary = state.get("cars", {})
	var acknowledgments: Dictionary = state.get("ack", {})
	_mutex.lock()
	if not _stopping:
		for peer: int in cars:
			if _count == CAPACITY:
				_dropped += 1
				continue
			var car: Array = cars[peer]
			# RacerSim.Car.serialize() puts the world position at index 0.
			var pos: Vector3 = car[0]
			_pending[_count] = [event, race_id, local_peer, state.get("tick", ""),
				state.get("time", ""), state.get("phase", ""), state.get("trace_send_us", ""),
				recv_us if event == "rx" else "", frame_us, peer, pos.x, pos.y, pos.z,
				acknowledgments.get(peer, ""), send_error if event == "tx" else "", "", "", "", "", ""]
			_count += 1
	_mutex.unlock()

func record_timing(event: String, race_id: String, local_peer: int, tick: int, sim_s: float,
		phase: int, start_us: int, duration_us: int, station: Variant, detail: String) -> void:
	_mutex.lock()
	if not _stopping:
		if _count == CAPACITY:
			_dropped += 1
		else:
			_pending[_count] = [event, race_id, local_peer, tick, sim_s, phase, "", "", "",
				"", "", "", "", "", "", "", start_us, duration_us, station, detail]
			_count += 1
	_mutex.unlock()

func flush_periodically(now_us: int) -> void:
	if now_us >= _next_flush_us:
		_next_flush_us = now_us + FLUSH_US
		request_flush()

func request_flush() -> void:
	_mutex.lock()
	var should_wake := not _stopping and not _flush_requested and (_count > 0 or _dropped > 0)
	if should_wake:
		_flush_requested = true
	_mutex.unlock()
	if should_wake:
		_wake.post()

func stop() -> void:
	if not _thread.is_started():
		return
	_mutex.lock()
	_stopping = true
	_mutex.unlock()
	_wake.post()
	_thread.wait_to_finish()

func _write_log(path: String) -> void:
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY))
	if error != OK:
		_write_failed(path, error)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		_write_failed(path, FileAccess.get_open_error())
		return
	file.store_line(HEADER)
	print("LAN trace: ", ProjectSettings.globalize_path(path))
	while true:
		_wake.wait()
		_mutex.lock()
		# The producer can fill the other buffer while this batch is written.
		var batch := _pending
		_pending = _draining
		_draining = batch
		var count := _count
		var dropped := _dropped
		var stopping := _stopping
		_count = 0
		_dropped = 0
		_flush_requested = false
		_mutex.unlock()
		for i in count:
			file.store_csv_line(PackedStringArray(batch[i]))
			batch[i] = []
		if dropped > 0:
			file.store_csv_line(PackedStringArray(["overflow", "", "", "", "", "", "",
				"", "", "", "", "", "", "", "", str(dropped), "", "", "", ""]))
		file.flush()
		if file.get_error() != OK:
			_write_failed(path, file.get_error())
			return
		if stopping:
			return

func _write_failed(path: String, error: int) -> void:
	_mutex.lock()
	_stopping = true
	_mutex.unlock()
	push_warning("LAN trace could not write %s: %s" % [path, error_string(error)])
