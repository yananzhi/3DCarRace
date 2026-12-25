extends SceneTree
## Run with: Godot --headless --path . --script res://tools/verify_lap_rank.gd
## Covers recorded top-50 pools (first vs non-first), 100-bin split extraction,
## live comparison/window rules, row-swap animation, profile toggle persistence
## and the RoadRace wiring.

const LapRankHistory := preload("res://game/lap_rank_history.gd")
const LapRankReel := preload("res://ui/lap_rank_reel.gd")
const ROOT := "user://lap_rank_verify"
const PROFILE_PATH := "user://driver.cfg"
const SETTINGS_PATH := "user://driving/settings.json"
const TRACK_LEN := 1200.0

var _failures := 0
var _checked := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, reason: String) -> void:
	_checked += 1
	if not ok:
		_failures += 1
		push_error("LAP RANK CHECK FAILED: " + reason)

func _run() -> void:
	ReplayStore.root_override = ""
	_wipe_root()
	_loader_checks()
	_loader_tie_and_cancel_checks()
	_loader_unknown_and_race_checks()
	_compare_checks()
	await _reel_checks()
	_profile_checks()
	await _race_integration_checks()
	_wipe_root()
	print("LAP RANK checks: %d checked, %d failure(s)" % [_checked, _failures])
	ReplayStore.root_override = ""
	quit(1 if _failures else 0)

# ---------- fixtures ----------

func _wipe_root() -> void:
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT + "/" + name))
	for name in dir.get_directories():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT + "/" + name))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT))

func _frame(tick: int, prog_cm: int, x: float) -> Dictionary:
	return {"tick": tick, "pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(20, 0, 0), "prog_cm": prog_cm, "steer": 0.0, "thr": 1.0, "brk": 0.0,
		"status": 0, "rpm": 3000, "appear": 1}

func _seed_lap(store: ReplayStore, id: String, opts: Dictionary = {}) -> bool:
	var car := str(opts.get("car", "luce_spider"))
	var track := str(opts.get("track", "test_track"))
	var layout := int(opts.get("layout", 1))
	var lap_number := int(opts.get("lap_number", 0))
	var is_start := bool(opts.get("is_start", lap_number == 0))
	var length_m := float(opts.get("length", TRACK_LEN))
	var official_ms := int(opts.get("official_ms", 1700))
	var start_tick := int(opts.get("start_tick", lap_number * 101))
	var rec_id := "rec_" + id
	var lap_id := "lap_" + id
	var len_cm := roundi(length_m * 100.0)
	var base_cm := lap_number * len_cm
	var frames: Array = []
	var count := 101
	for i in count:
		var p := float(i) / float(count - 1)
		var prog := base_cm + roundi(float(len_cm) * p)
		if bool(opts.get("unknown_mid", false)) and i == 50:
			prog = ReplayChunkCodec.PROGRESS_UNKNOWN
		if bool(opts.get("bad_progress", false)):
			prog = base_cm + len_cm * 2 + i
		frames.append(_frame(start_tick + i, prog, p * length_m))
	var data := ReplayChunkCodec.encode(frames)
	if bool(opts.get("corrupt", false)):
		data = data.slice(0, 12)
	var start_us := roundi(float(start_tick) * 1000000.0 / 60.0)
	var end_us := roundi(float(start_tick + count - 1) * 1000000.0 / 60.0)
	var rec := {
		"recording_id": rec_id, "mode": str(opts.get("mode", "practice_lap")),
		"practice_id": "p_" + id, "race_id": str(opts.get("race_id", "")),
		"time_base": "local", "participant_slot": 0, "driver_name": "test",
		"driver_is_local": true, "origin": "local", "source_recording_id": "",
		"track_id": track, "layout_revision": layout, "track_length_m": length_m,
		"start_position": [0, 0, 0], "route_polyline": [[0, 0], [10, 0]],
		"car_id": car, "car_perf_revision": 1, "sim_revision": 1, "rules": {},
		"paint_id": "factory", "recorded_at_ms": int(opts.get("recorded_at", 1000)),
		"status": str(opts.get("rec_status", "complete")), "first_tick": start_tick,
		"last_tick": start_tick + count - 1, "first_lap_number": lap_number,
		"lap_count_planned": 1, "favorite": false, "name_local": "", "note_local": "",
		"content_rev": 0,
	}
	if bool(opts.get("rec_hidden", false)):
		rec["hidden"] = true
	var lap := {
		"lap_id": lap_id, "recording_id": rec_id, "lap_number": lap_number,
		"is_start_lap": is_start, "has_prefix": is_start, "lap_start_us": start_us,
		"lap_end_us": end_us, "raw_us": official_ms * 1000, "penalty_us": 0,
		"official_us": official_ms * 1000, "finished_at_us": 0,
		"status": str(opts.get("lap_status", "complete")),
		"trace_deleted": bool(opts.get("trace_deleted", false)),
		"hidden": bool(opts.get("hidden", false)), "favorite": false,
		"name_local": "", "note_local": "",
	}
	var chunks: Array = []
	if not bool(opts.get("no_chunks", false)):
		var meta := {
			"recording_id": rec_id, "chunk_no": 0, "first_tick": start_tick,
			"frame_count": count, "t0_us": start_us, "t1_us": end_us, "lap_id": lap_id,
			"gap_reason": "", "gap_before": false, "bbox_min": [0, 0, 0],
			"bbox_max": [length_m, 0, 0], "prog_min_cm": base_cm,
			"prog_max_cm": base_cm + len_cm, "crc": 0,
		}
		chunks.append({"meta": meta, "bytes": data})
	return store.commit_batch({"recording": rec, "laps": [lap], "chunks": chunks, "events": []})

func _seed_race_pair(store: ReplayStore) -> bool:
	var rec_id := "rec_race_pair"
	var len_m := 800.0
	var len_cm := 80000
	var rec := {
		"recording_id": rec_id, "mode": "race", "practice_id": "", "race_id": "race_1",
		"time_base": "local", "participant_slot": 0, "driver_name": "test",
		"driver_is_local": true, "origin": "local", "source_recording_id": "",
		"track_id": "race_track", "layout_revision": 1, "track_length_m": len_m,
		"start_position": [0, 0, 0], "route_polyline": [[0, 0], [10, 0]],
		"car_id": "lamborghini_countach", "car_perf_revision": 1, "sim_revision": 1,
		"rules": {}, "paint_id": "factory", "recorded_at_ms": 5000,
		"status": "complete", "first_tick": 0, "last_tick": 300,
		"first_lap_number": 0, "lap_count_planned": 2, "favorite": false,
		"name_local": "", "note_local": "", "content_rev": 0,
	}
	var laps: Array = []
	var chunks: Array = []
	for lap_index in 2:
		var lap_id := "lap_race_%d" % lap_index
		var start_tick := lap_index * 200
		var frames: Array = []
		for i in 101:
			var p := float(i) / 100.0
			frames.append(_frame(start_tick + i, lap_index * len_cm + roundi(float(len_cm) * p), p * len_m))
		var data := ReplayChunkCodec.encode(frames)
		var start_us := roundi(float(start_tick) * 1000000.0 / 60.0)
		var end_us := roundi(float(start_tick + 100) * 1000000.0 / 60.0)
		laps.append({
			"lap_id": lap_id, "recording_id": rec_id, "lap_number": lap_index,
			"is_start_lap": lap_index == 0, "has_prefix": lap_index == 0,
			"lap_start_us": start_us, "lap_end_us": end_us,
			"raw_us": 1700000 + lap_index * 20000, "penalty_us": 0,
			"official_us": 1700000 + lap_index * 20000, "finished_at_us": 0,
			"status": "complete", "trace_deleted": false, "hidden": false,
			"favorite": false, "name_local": "", "note_local": "",
		})
		chunks.append({
			"meta": {
				"recording_id": rec_id, "chunk_no": lap_index, "first_tick": start_tick,
				"frame_count": 101, "t0_us": start_us, "t1_us": end_us, "lap_id": lap_id,
				"gap_reason": "", "gap_before": false, "bbox_min": [0, 0, 0],
				"bbox_max": [len_m, 0, 0], "prog_min_cm": lap_index * len_cm,
				"prog_max_cm": (lap_index + 1) * len_cm, "crc": 0,
			},
			"bytes": data,
		})
	return store.commit_batch({"recording": rec, "laps": laps, "chunks": chunks, "events": []})

# ---------- loader checks ----------

func _loader_checks() -> void:
	_wipe_root()
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	var seeded := true
	seeded = seeded and _seed_lap(store, "f0", {"is_start": true, "lap_number": 0, "official_ms": 63100, "recorded_at": 1000})
	seeded = seeded and _seed_lap(store, "f1", {"is_start": true, "lap_number": 0, "official_ms": 63000, "recorded_at": 1001})
	seeded = seeded and _seed_lap(store, "f2", {"is_start": true, "lap_number": 0, "official_ms": 63200, "recorded_at": 1002})
	seeded = seeded and _seed_lap(store, "f3", {"is_start": true, "lap_number": 0, "official_ms": 63050, "recorded_at": 1003})
	for i in 55:
		seeded = seeded and _seed_lap(store, "n%02d" % i, {
			"lap_number": 1, "is_start": false, "official_ms": 60000 + i * 50, "recorded_at": 2000 + i})
	# Invalid / out-of-scope laps: all would outrank the valid pool if included.
	var bad := [
		["nhidden", {"lap_number": 1, "official_ms": 59000, "hidden": true}],
		["ntrace", {"lap_number": 1, "official_ms": 59010, "trace_deleted": true}],
		["nincomplete", {"lap_number": 1, "official_ms": 59020, "lap_status": "open"}],
		["nrechidden", {"lap_number": 1, "official_ms": 59030, "rec_hidden": true}],
		["nothercar", {"lap_number": 1, "official_ms": 59040, "car": "toyota_ae86"}],
		["nothertrack", {"lap_number": 1, "official_ms": 59050, "track": "other_track"}],
		["notherlayout", {"lap_number": 1, "official_ms": 59060, "layout": 2}],
		["nnochunks", {"lap_number": 1, "official_ms": 59070, "no_chunks": true}],
		["ncorrupt", {"lap_number": 1, "official_ms": 59080, "corrupt": true}],
		["nbadprog", {"lap_number": 1, "official_ms": 59090, "bad_progress": true}],
	]
	for row in bad:
		seeded = seeded and _seed_lap(store, str(row[0]), row[1] as Dictionary)
	_expect(seeded, "fixture commit succeeds")
	var result := LapRankHistory.load_from_root(ROOT, "test_track", 1, TRACK_LEN, "luce_spider")
	_expect(bool(result["ok"]), "pool load ok: " + str(result["error"]))
	var first: Array = result["first"]
	var nonfirst: Array = result["nonfirst"]
	_expect(first.size() == 4, "first-lap pool keeps all 4 first laps, got %d" % first.size())
	_expect(nonfirst.size() == 50, "non-first pool caps at 50, got %d" % nonfirst.size())
	_expect(int(result["skipped"]) == 2, "corrupt + bad-progress candidates are skipped, got %d" % int(result["skipped"]))
	_expect(first.map(func(p): return str(p["lap_id"])) == ["lap_f1", "lap_f3", "lap_f0", "lap_f2"],
		"first-lap pool sorted by official time: %s" % str(first.map(func(p): return str(p["lap_id"]))))
	_expect(str(nonfirst[0]["lap_id"]) == "lap_n00", "fastest valid non-first lap first")
	_expect(str(nonfirst[49]["lap_id"]) == "lap_n49", "50th valid non-first lap is n49")
	_expect(int(nonfirst[0]["final_ms"]) == 60000 and int(nonfirst[49]["final_ms"]) == 62450,
		"official final ms stored (60000..62450)")
	var excluded := true
	for p: Dictionary in nonfirst:
		var lid := str(p["lap_id"])
		if lid in ["lap_n50", "lap_n51", "lap_n52", "lap_n53", "lap_n54", "lap_ncorrupt", "lap_nhidden", "lap_nothercar"]:
			excluded = false
	_expect(excluded, "slow, corrupt, hidden or other-scope laps never enter the pool")
	var splits: PackedInt32Array = nonfirst[0]["splits"]
	_expect(splits.size() == 101, "101 split points per lap")
	_expect(splits[0] == 0 and splits[100] == 60000, "split endpoints 0 and official final time")
	var monotonic := true
	for k in range(1, 101):
		if splits[k] < splits[k - 1]:
			monotonic = false
	_expect(monotonic, "split times nondecreasing")
	# 100 frames of 1/60s cover the lap; halfway distance is crossed at ~50/60 s.
	_expect(abs(int(splits[50]) - 833) <= 2, "halfway split follows recorded tick timing, got %d" % int(splits[50]))
	_expect(abs(int(splits[99]) - 1650) <= 2, "99%% split follows recorded tick timing, got %d" % int(splits[99]))
	_expect(LapRankHistory.split_at_ms(splits, 0.5) == int(splits[50]), "split_at_ms exact bin")
	_expect(LapRankHistory.split_at_ms(splits, 1.0) == 60000, "split_at_ms finish returns official time")
	var mid := (int(splits[50]) + int(splits[51])) / 2
	_expect(abs(LapRankHistory.split_at_ms(splits, 0.505) - mid) <= 1, "split_at_ms interpolates between bins")

func _loader_tie_and_cancel_checks() -> void:
	_wipe_root()
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	_expect(_seed_lap(store, "tie_a", {"is_start": true, "official_ms": 20000, "recorded_at": 3000, "start_tick": 0}), "seed tie a")
	_expect(_seed_lap(store, "tie_b", {"is_start": true, "official_ms": 20000, "recorded_at": 2000, "start_tick": 150}), "seed tie b")
	var result := LapRankHistory.load_from_root(ROOT, "test_track", 1, TRACK_LEN, "luce_spider")
	var first: Array = result["first"]
	_expect(first.size() == 2, "tie pool loaded")
	_expect(str(first[0]["lap_id"]) == "lap_tie_b" and str(first[1]["lap_id"]) == "lap_tie_a",
		"equal official times sort by older recorded_at first")
	var cancelled := LapRankHistory.load_from_root(ROOT, "test_track", 1, TRACK_LEN, "luce_spider",
		{"cancelled": true})
	_expect(not bool(cancelled["ok"]) and str(cancelled["error"]) == "cancelled", "cancel token stops the loader")

func _loader_unknown_and_race_checks() -> void:
	_wipe_root()
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	_expect(_seed_lap(store, "unk", {"is_start": true, "track": "unknown_track", "official_ms": 1700, "unknown_mid": true}), "seed unknown-progress lap")
	var unknown := LapRankHistory.load_from_root(ROOT, "unknown_track", 1, TRACK_LEN, "luce_spider")
	_expect(bool(unknown["ok"]) and (unknown["first"] as Array).size() == 1,
		"unknown progress frames are skipped and interpolation still fills every bin")
	_expect(_seed_race_pair(store), "seed two-lap race recording")
	var race_res := LapRankHistory.load_from_root(ROOT, "race_track", 1, 800.0, "lamborghini_countach")
	_expect(bool(race_res["ok"]), "race pool load ok")
	var race_first: Array = race_res["first"]
	var race_other: Array = race_res["nonfirst"]
	_expect(race_first.size() == 1 and str(race_first[0]["lap_id"]) == "lap_race_0",
		"race lap 0 lands in first-lap pool")
	_expect(race_other.size() == 1 and str(race_other[0]["lap_id"]) == "lap_race_1",
		"race lap 1 lands in non-first pool")
	if race_other.size() == 1:
		var rs: PackedInt32Array = race_other[0]["splits"]
		_expect(int(race_other[0]["final_ms"]) == 1720, "race lap 1 official time kept")
		_expect(rs[0] == 0 and abs(int(rs[50]) - 833) <= 2 and rs[100] == 1720,
			"race lap 1 subtracts lap_number * length and lap_start tick, mid=%d" % int(rs[50]))

# ---------- live comparison checks ----------

func _linear_pool(count: int, base_ms: int, step_ms: int) -> Array:
	var pool: Array = []
	for i in count:
		var final_ms := base_ms + i * step_ms
		var splits := PackedInt32Array()
		splits.resize(101)
		for k in 101:
			splits[k] = roundi(float(final_ms) * float(k) / 100.0)
		splits[0] = 0
		splits[100] = final_ms
		pool.append({"lap_id": "p%03d" % i, "final_ms": final_ms, "splits": splits})
	return pool

func _compare_checks() -> void:
	var pool := _linear_pool(50, 60000, 200)
	# Empty pool.
	var v := LapRankHistory.compare_at([], 12340, 0.4, 5)
	_expect(bool(v["empty_pool"]) and int(v["rank"]) == 1 and int(v["total"]) == 1
		and (v["window"]["rows"] as Array).size() == 1 and str(v["gap_kind"]) == "empty",
		"empty pool yields the single current entry")
	_expect(not bool(v["out_of_top50"]), "empty pool is never out of top 50")

	# Top of the pool: rank 1 and rank 3.
	v = LapRankHistory.compare_at(pool, 29950, 0.5, 5)
	_expect(int(v["rank"]) == 1 and int(v["faster"]) == 0 and int(v["slower"]) == 50
		and str(v["gap_kind"]) == "leader" and int(v["gap_rank"]) == 2 and int(v["gap_ms"]) == 50,
		"leader gap to rank 2, got %s" % str(v["gap_kind"]))
	_expect(int((v["window"]["rows"] as Array)[0]["rank"]) == 1
		and bool((v["window"]["rows"] as Array)[0]["current"]), "leader sits at top of the reel")
	_expect(int(v["window"]["hidden_above"]) == 0 and int(v["window"]["hidden_below"]) == 46, "leader window fades below")

	v = LapRankHistory.compare_at(pool, 30150, 0.5, 5)
	_expect(int(v["rank"]) == 3 and int(v["faster"]) == 2 and int(v["slower"]) == 48,
		"mid-top rank 3, got rank %d" % int(v["rank"]))
	var rows: Array = v["window"]["rows"]
	_expect(rows.size() == 5 and int(v["window"]["start"]) == 0 and bool(rows[2]["current"]),
		"rank 3 is centered in a 5-row window clamped to top")
	_expect(int(rows[0]["rank"]) == 1 and int(rows[1]["rank"]) == 2 and int(rows[3]["rank"]) == 4
		and int(rows[4]["rank"]) == 5, "rows carry competition ranks 1,2,3,4,5")

	# Mid-field rank 34 in 50 + current.
	v = LapRankHistory.compare_at(pool, 33250, 0.5, 5)
	rows = v["window"]["rows"]
	_expect(int(v["rank"]) == 34 and int(v["total"]) == 51 and int(v["faster"]) == 33
		and int(v["slower"]) == 17, "rank 34 / 51 with 33 faster and 17 slower")
	_expect(int(v["window"]["start"]) == 31 and bool(rows[2]["current"])
		and str(rows[2]["key"]) == LapRankHistory.CURRENT_KEY and int(rows[2]["rank"]) == 34,
		"mid-field current row is centered")
	_expect(str(rows[0]["key"]) == "p031" and str(rows[4]["key"]) == "p034",
		"window shows the two faster and two slower neighbours")
	_expect(int(v["window"]["hidden_above"]) == 31 and int(v["window"]["hidden_below"]) == 15,
		"hidden counts around the mid-field window")
	_expect(str(v["gap_kind"]) == "trailing" and int(v["gap_rank"]) == 33 and int(v["gap_ms"]) == 50,
		"gap to the car directly ahead")

	# Almost tied / tied at the top.
	v = LapRankHistory.compare_at(pool, 30005, 0.5, 5)
	_expect(int(v["rank"]) == 2 and str(v["gap_kind"]) == "trailing_almost" and int(v["gap_ms"]) == 5,
		"sub-10ms gap classed as almost tied")
	v = LapRankHistory.compare_at(pool, 30000, 0.5, 5)
	rows = v["window"]["rows"]
	_expect(int(v["rank"]) == 1 and int(v["equal"]) == 1 and int(v["slower"]) == 49
		and bool(v["tied"]) and str(v["gap_kind"]) == "tie_leader" and int(v["gap_rank"]) == 1,
		"tie at the top shares rank 1")
	_expect(bool(rows[0]["current"]) and int(rows[0]["rank"]) == 1 and not bool(rows[1]["current"])
		and int(rows[1]["rank"]) == 1 and int(rows[2]["rank"]) == 3,
		"tied ranks read 01, 01, 03 with current first")

	# Rank 50, tie at the cut line, then out of the top 50.
	v = LapRankHistory.compare_at(pool, 34850, 0.5, 5)
	_expect(int(v["rank"]) == 50 and not bool(v["out_of_top50"]) and int(v["faster"]) == 49
		and int(v["slower"]) == 1 and int(v["window"]["start"]) == 46,
		"rank 50 sits inside the top 50, one slower entry remains")
	rows = v["window"]["rows"]
	_expect(bool(rows[3]["current"]) and int(rows[3]["rank"]) == 50 and int(rows[4]["rank"]) == 51,
		"rank 50 is second from bottom in the clamped window")
	v = LapRankHistory.compare_at(pool, 34900, 0.5, 5)
	_expect(int(v["rank"]) == 50 and not bool(v["out_of_top50"]) and int(v["equal"]) == 1
		and int(v["faster"]) == 49 and str(v["gap_kind"]) == "trailing",
		"tying the 50th time still counts as ranked")
	v = LapRankHistory.compare_at(pool, 34901, 0.5, 5)
	rows = v["window"]["rows"]
	_expect(bool(v["out_of_top50"]) and int(v["faster"]) == 50 and int(v["slower"]) == 0
		and int(v["rank"]) == 51 and str(v["gap_kind"]) == "out" and int(v["gap_rank"]) == 50
		and int(v["gap_ms"]) == 1, "slower than all 50 recorded laps is out of the top 50")
	_expect(rows.size() == 5 and bool(rows[4]["current"]) and int(rows[4]["rank"]) == 51
		and not bool(rows[3]["current"]) and int(rows[3]["rank"]) == 50 and int(v["window"]["start"]) == 46,
		"out-of-top-50 state pins the current entry below the four slowest threshold rows")
	v = LapRankHistory.compare_at(pool, 40000, 0.5, 5)
	_expect(str(v["gap_kind"]) == "out" and int(v["gap_ms"]) == 5100, "cut-line gap in ms")

	# 3-row (touch) window.
	v = LapRankHistory.compare_at(pool, 34901, 0.5, 3)
	rows = v["window"]["rows"]
	_expect(rows.size() == 3 and int(v["window"]["start"]) == 48 and bool(rows[2]["current"])
		and str(rows[0]["key"]) == "p048" and str(rows[1]["key"]) == "p049",
		"3-row window shows the two threshold rows and the current entry")
	v = LapRankHistory.compare_at(pool, 30150, 0.5, 3)
	rows = v["window"]["rows"]
	_expect(int(v["window"]["start"]) == 1 and bool(rows[1]["current"]) and rows.size() == 3,
		"3-row window centers its current entry")

	# Pool under 50: no unranked state; being slower than all is just N+1.
	var small := _linear_pool(10, 60000, 200)
	v = LapRankHistory.compare_at(small, 99999, 0.5, 5)
	_expect(not bool(v["out_of_top50"]) and int(v["rank"]) == 11 and int(v["total"]) == 11
		and int(v["faster"]) == 10 and int(v["slower"]) == 0, "10-record pool: slower than all = 11 / 11")
	rows = v["window"]["rows"]
	_expect(rows.size() == 5 and int(v["window"]["start"]) == 6 and bool(rows[4]["current"]),
		"under-50 pool pins the current entry at the bottom without the 50+ state")
	var three := _linear_pool(2, 60000, 200)
	v = LapRankHistory.compare_at(three, 99999, 0.5, 5)
	_expect(int(v["rank"]) == 3 and int(v["total"]) == 3 and (v["window"]["rows"] as Array).size() == 3
		and int(v["window"]["start"]) == 0 and int(v["window"]["hidden_above"]) == 0,
		"3-entry total shows only 3 rows")
	v = LapRankHistory.compare_at(three, 30050, 0.5, 5)
	_expect(int(v["rank"]) == 2 and int(v["faster"]) == 1 and int(v["slower"]) == 1,
		"2-record pool with current between them = rank 2 / 3")

	# Interpolation between 1% bins.
	var qs := PackedInt32Array()
	qs.resize(101)
	for k in 101:
		qs[k] = k * 1000
	qs[0] = 0
	qs[50] = 30000
	qs[51] = 31000
	qs[100] = 100000
	var one: Array = [{"lap_id": "q", "final_ms": 100000, "splits": qs}]
	v = LapRankHistory.compare_at(one, 30499, 0.505, 5)
	_expect(int(v["rank"]) == 1, "current 30499 beats the interpolated split 30500")
	v = LapRankHistory.compare_at(one, 30501, 0.505, 5)
	_expect(int(v["rank"]) == 2, "current 30501 loses to the interpolated split 30500")

# ---------- animated reel checks ----------

func _rows_by_key(reel) -> Dictionary:
	var out := {}
	for row: Dictionary in reel._rows:
		if not bool(row.get("leaving", false)):
			out[str(row["key"])] = row
	return out

func _expected_reel_height(rows: int) -> float:
	return 78.5 + float(rows) * 27.0 + 41.0

func _reel_checks() -> void:
	root.size = Vector2i(1280, 720)
	var host := Control.new()
	host.name = "ReelHost"
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var reel = LapRankReel.new()
	host.add_child(reel)
	reel.setup(false, true)
	reel.set_scope("Luce Spider", "暮光公路")
	for i in 3:
		await process_frame
	_expect(not reel.visible, "reel hidden before first view")
	_expect(absf(reel.size.x - 300.8) < 0.6, "desktop reel width anchors to the right column: %.1f" % reel.size.x)
	# The scope line must fit every car + track name combination at 1280 width.
	var scope_font := RaceUI.body_font()
	var scope_right := scope_font.get_string_size("同车同图", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var worst_scope := 0.0
	for car: CarSpec in CarCatalog.CARS:
		for track: TrackSpec in TrackCatalog.TRACKS:
			var scope_line := "%s · %s" % [car.display_name, track.display_name]
			var needed := scope_font.get_string_size(scope_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 8.0 + scope_right
			worst_scope = maxf(worst_scope, needed)
	_expect(worst_scope <= reel.size.x - 13.0 - 11.0, "scope line fits all cars/tracks: %.1f <= %.1f" % [worst_scope, reel.size.x - 24.0])

	var pool := _linear_pool(50, 60000, 200)
	var a := LapRankHistory.compare_at(pool, 30000, 0.5, 5)
	_expect(int(a["rank"]) == 1 and int(a["equal"]) == 1, "fixture A: tied leader")
	reel.show_view(a, false, 5)
	_expect(reel.visible and reel._animating, "first view enters with animation")
	await create_timer(0.55).timeout
	_expect(not reel._animating and reel._rows.size() == 5, "first view settles to 5 rows")
	_expect(absf(reel.size.y - _expected_reel_height(5)) < 0.6, "5-row card height compact (%.1f)" % reel.size.y)
	var before := _rows_by_key(reel)
	var curr_a: float = float(before[LapRankHistory.CURRENT_KEY]["y"])
	var p0_a: float = float(before["p000"]["y"])

	# B: rank 3 -> the current row slides down, faster rows slide up.
	var b := LapRankHistory.compare_at(pool, 30150, 0.5, 5)
	_expect(int(b["rank"]) == 3, "fixture B rank 3")
	reel.show_view(b, false, 5)
	_expect(reel._animating, "rank change starts row animation")
	var live_b := _rows_by_key(reel)
	var curr_b: Dictionary = live_b[LapRankHistory.CURRENT_KEY]
	_expect(float(curr_b["to_y"]) > curr_a and float(curr_b["from_y"]) <= curr_a + 0.01
		and float(curr_b["y"]) < float(curr_b["to_y"]),
		"current row animates downward from its old slot")
	var p0_b: Dictionary = live_b["p000"]
	_expect(float(p0_b["to_y"]) < p0_a and float(p0_b["from_y"]) >= p0_a - 0.01,
		"overtaking row animates upward")
	await create_timer(0.08).timeout
	live_b = _rows_by_key(reel)
	var mid_y := float((live_b[LapRankHistory.CURRENT_KEY] as Dictionary)["y"])
	_expect(mid_y > curr_a and mid_y < float(curr_b["to_y"]),
		"row position is interpolated mid-animation (%.1f)" % mid_y)
	await create_timer(0.45).timeout
	_expect(not reel._animating, "swap animation settles")
	live_b = _rows_by_key(reel)
	_expect(absf(float(live_b[LapRankHistory.CURRENT_KEY]["y"]) - float(curr_b["to_y"])) < 0.01,
		"current row lands in its new slot")

	# C: mid-field rank jump scrolls the window: new rows enter from below,
	# leaving rows roll out upward, current stays centered while the reel moves.
	var c := LapRankHistory.compare_at(pool, 33250, 0.5, 5)
	_expect(int(c["rank"]) == 34, "fixture C rank 34")
	reel.show_view(c, false, 5)
	await create_timer(0.05).timeout
	var live_c := _rows_by_key(reel)
	var entering: Dictionary = live_c["p033"]
	_expect(float(entering["from_y"]) > float(entering["to_y"]),
		"new slower row enters from below when the reel scrolls down")
	var leaving_found := false
	for row: Dictionary in reel._rows:
		if bool(row.get("leaving", false)):
			leaving_found = true
			_expect(float(row["to_y"]) < float(row["from_y"]) - 1.0,
				"old faster row leaves upward while the reel scrolls down")
			_expect(float(row["to_alpha"]) == 0.0, "leaving row fades out")
	_expect(leaving_found, "scrolling window keeps leaving rows in flight")
	var c_curr: Dictionary = live_c[LapRankHistory.CURRENT_KEY]
	_expect(absf(float(c_curr["to_y"]) - float(c_curr["from_y"])) < 0.01,
		"mid-field current entry stays centered while neighbours reel past")
	await create_timer(0.6).timeout
	_expect(not reel._animating and reel._rows.size() == 5, "mid-field swap settles at 5 rows")
	var keys_after: Array = []
	for row: Dictionary in reel._rows:
		keys_after.append(str(row["key"]))
	_expect(keys_after == ["p031", "p032", LapRankHistory.CURRENT_KEY, "p033", "p034"],
		"settled row order: %s" % str(keys_after))

	# Out-of-top-50: current drops one row below the threshold rows and shows 50+.
	var out_view := LapRankHistory.compare_at(pool, 40000, 0.5, 5)
	_expect(bool(out_view["out_of_top50"]), "fixture out-of-top-50")
	reel.show_view(out_view, false, 5)
	await create_timer(0.6).timeout
	var live_out := _rows_by_key(reel)
	var out_curr: Dictionary = live_out[LapRankHistory.CURRENT_KEY]
	_expect(bool(out_curr["rank_out"]) and str(out_curr["rank_label"]) == "50+",
		"out-of-top-50 current row shows 50+")
	_expect(absf(float(out_curr["to_y"]) - (float(live_out["p049"]["to_y"]) + 27.0)) < 0.01,
		"out-of-top-50 current row is pinned below rank 50")
	_expect(reel._last_out, "reel remembers out state")

	# Back into rank 50: 50+ marker clears after rolling back in.
	var back50 := LapRankHistory.compare_at(pool, 34850, 0.5, 5)
	reel.show_view(back50, false, 5)
	_expect(reel._animating, "re-entering top 50 animates")
	await create_timer(0.6).timeout
	live_b = _rows_by_key(reel)
	_expect(not bool(live_b[LapRankHistory.CURRENT_KEY]["rank_out"])
		and str(live_b[LapRankHistory.CURRENT_KEY]["rank_label"]) == "50",
		"rank 50 clears the 50+ mark")

	# Gap copy.
	_expect(reel._gap_text(out_view) == "距前 50 门槛 +5.10 秒", "out gap text: " + reel._gap_text(out_view))
	_expect(reel._gap_text(LapRankHistory.compare_at(pool, 29950, 0.5, 5)) == "领先第 2 名 0.05 秒",
		"leader gap text")
	_expect(reel._gap_text(LapRankHistory.compare_at(pool, 30000, 0.5, 5)) == "并列第 1 名",
		"tie leader gap text")
	_expect(reel._gap_text(LapRankHistory.compare_at(pool, 30005, 0.5, 5)) == "与第 1 名几乎持平",
		"almost gap text")
	_expect(reel._gap_text(c) == "落后第 33 名 0.05 秒", "trailing gap text")

	# Pool change to first-lap resets rows with a fresh entrance.
	var small := _linear_pool(2, 60000, 200)
	var small_view := LapRankHistory.compare_at(small, 99999, 0.5, 5)
	reel.show_view(small_view, true, 5)
	_expect(reel._pool_first and reel._animating and reel._reveal < 0.4,
		"pool change resets the reel with an entrance")
	await create_timer(0.6).timeout
	_expect(reel._rows.size() == 3 and not reel._animating, "3-entry pool renders 3 rows")
	_expect(absf(reel.size.y - _expected_reel_height(3)) < 0.6,
		"3-row card height shrinks (%.1f)" % reel.size.y)

	# Hide, loading placeholder, then live from an empty pool.
	reel.hide_reel()
	_expect(not reel.visible, "hide_reel hides card")
	reel.show_loading(true)
	await create_timer(0.25).timeout
	_expect(reel.visible and reel._loading and absf(reel.size.y - 64.0) < 0.5,
		"loading placeholder uses compact height")
	var empty := LapRankHistory.compare_at([], 12340, 0.4, 5)
	reel.show_view(empty, true, 5)
	await create_timer(0.6).timeout
	_expect(not reel._loading and reel._rows.size() == 1 and reel._view_initialized,
		"empty pool shows one live row")
	_expect(reel._gap_text(empty) == "暂无历史圈速", "empty pool gap text")
	_expect(absf(reel.size.y - _expected_reel_height(1)) < 0.6,
		"one-row card shrinks (%.1f)" % reel.size.y)

	# Mobile: compact 3 rows under durability on the left, clear of touch pedals.
	reel.setup(true, true)
	var mobile_view := LapRankHistory.compare_at(pool, 33250, 0.5, 3)
	reel.show_view(mobile_view, false, 3)
	await create_timer(0.6).timeout
	_expect(reel._rows.size() == 3 and absf(reel.get_global_rect().position.x - 40.96) < 0.7,
		"mobile reel anchors under durability on the left")
	_expect(absf(reel.size.x - 332.8) < 0.7, "mobile reel width: %.1f" % reel.size.x)
	host.queue_free()
	await process_frame

# ---------- profile persistence ----------

func _profile_checks() -> void:
	var backup := _backup(PROFILE_PATH)
	var p := DriverProfile.new()
	p.load_local()
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	_wipe_root()
	_expect(_seed_lap(store, "profile_best", {"track": "twilight_ridge",
		"car": "yangwang_u9x", "official_ms": 20013}),
		"seed saved official local best lap")
	p.laps = {"yangwang_u9x": 20.061041916887007}
	p.reconcile_laps(store)
	_expect(roundi(p.best_lap("twilight_ridge", "yangwang_u9x") * 1000.0) == 20013,
		"reconcile stale profile best from faster official replay lap")
	p.record_lap("twilight_ridge", "yangwang_u9x", 20.014)
	_expect(roundi(p.best_lap("twilight_ridge", "yangwang_u9x") * 1000.0) == 20013,
		"millisecond precision keeps faster best when later lap is slower")
	_expect(p.best_lap("twilight_ridge", "luce_spider") == 0.0,
		"best lap reconciliation remains scoped to the recorded car")
	var original := p.show_lap_rank
	p.set_show_lap_rank(not original)
	p.save_local()
	var q := DriverProfile.new()
	q.load_local()
	_expect(q.show_lap_rank == (not original), "show_lap_rank persists through driver.cfg")
	p.set_show_lap_rank(original)
	p.save_local()
	var r := DriverProfile.new()
	r.load_local()
	_expect(r.show_lap_rank == original, "show_lap_rank restored")
	_restore(PROFILE_PATH, backup)

# ---------- RoadRace wiring ----------

func _race_integration_checks() -> void:
	var profile_backup := _backup(PROFILE_PATH)
	var settings_backup := _backup(SETTINGS_PATH)
	_wipe_root()
	var spec := TrackCatalog.get_track("twilight_ridge")
	var tmp_track := spec.course.instantiate() as RaceTrack
	var track_len := tmp_track.length
	tmp_track.free()
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	var seeded := true
	for i in 4:
		seeded = seeded and _seed_lap(store, "int_f%d" % i, {
			"track": "twilight_ridge", "is_start": true, "lap_number": 0,
			"length": track_len, "official_ms": 60000 + i * 100, "recorded_at": 1000 + i})
	for i in 6:
		seeded = seeded and _seed_lap(store, "int_n%d" % i, {
			"track": "twilight_ridge", "is_start": false, "lap_number": 1,
			"length": track_len, "official_ms": 50000 + i * 100, "recorded_at": 2000 + i})
	_expect(seeded, "integration fixtures committed")
	ReplayStore.root_override = ROOT
	var game: DuskGame = preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4:
		await process_frame
	# Home settings toggle writes through the shared profile.
	game.choose("settings")
	await process_frame
	var menu_toggle: CheckButton = null
	for node in game.menu.find_children("*", "CheckButton", true, false):
		if (node as CheckButton).text == "显示圈速排名":
			menu_toggle = node
			break
	_expect(menu_toggle != null, "home settings exposes 显示圈速排名")
	if menu_toggle != null:
		menu_toggle.button_pressed = false
		await process_frame
		_expect(not game.profile.show_lap_rank, "home settings toggle turns the reel off in the profile")
		menu_toggle.button_pressed = true
		await process_frame
		_expect(game.profile.show_lap_rank, "home settings toggle turns the reel back on")
	game.choose("back")
	await process_frame
	game.profile.car_id = "luce_spider"
	game.profile.show_lap_rank = true
	game.choose("practice_start", "twilight_ridge")
	await process_frame
	var deadline := Time.get_ticks_msec() + 20000
	while (game.race == null or not game.race.ready_to_render) and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(game.race != null and game.race.ready_to_render, "practice race launched")
	if game.race == null or not game.race.ready_to_render:
		root.remove_child(game)
		game.queue_free()
		_restore(PROFILE_PATH, profile_backup)
		_restore(SETTINGS_PATH, settings_backup)
		ReplayStore.root_override = ""
		return
	var race := game.race
	race.set_physics_process(false)
	_expect(race._lap_rank_available, "reel is available in normal practice")
	deadline = Time.get_ticks_msec() + 15000
	while not race._lap_rank_ready and Time.get_ticks_msec() < deadline:
		race._service_lap_rank()
		await process_frame
	_expect(race._lap_rank_ready, "background worker loads pools")
	_expect(race._lap_rank_first.size() == 4 and race._lap_rank_nonfirst.size() == 6,
		"race uses same-car same-track first/non-first pools (4 / 6), got %d / %d" % [
			race._lap_rank_first.size(), race._lap_rank_nonfirst.size()])
	_expect(race.hud.lap_rank != null and race.hud.lap_rank._car_name == "Luce Spider"
		and race.hud.lap_rank._track_name == spec.display_name, "reel scope names wired")

	var car: RacerSim.Car = race.cars[race.id]
	race.stage = RoadRace.Stage.RUNNING
	race.elapsed = 100.9
	car.started_lap = true
	car.laps = 0
	car.lap_started_at = 100.0
	car.penalty = 0.0
	car.finished_at = 0.0
	car.retired = false
	car.progress = 0.5 * race.track.length
	race._lap_rank_force = true
	race._update_lap_rank(car)
	await process_frame
	_expect(race.hud.lap_rank.visible, "first live update shows the reel")
	_expect(race.hud.lap_rank._pool_first, "lap 0 compares against first-lap pool")
	_expect(int(race.hud.lap_rank._view.get("pool_size", -1)) == 4, "first-lap view pool size 4")
	var expected := LapRankHistory.compare_at(race._lap_rank_first, 900, 0.5, 5)
	_expect(int(race.hud.lap_rank._view["rank"]) == int(expected["rank"])
		and int(race.hud.lap_rank._view["current_ms"]) == 900, "HUD view matches live comparison at 0.9s / 50%")
	await create_timer(0.45).timeout
	_expect(not race.hud.lap_rank._animating, "entrance animation settles")

	# Once-per-second cadence: same integer second does not recompute; next does.
	race.elapsed = 100.95
	car.progress = 0.52 * race.track.length
	race._update_lap_rank(car)
	_expect(int(race.hud.lap_rank._view["current_ms"]) == 900, "same second keeps last computed view")
	race.elapsed = 102.1
	car.progress = 0.56 * race.track.length
	race._update_lap_rank(car)
	_expect(int(race.hud.lap_rank._view["current_ms"]) == 2100, "next second recomputes live time (penalty-free)")
	_expect(absf(float(race.hud.lap_rank._view["progress"]) - 0.56) < 0.002, "progress uses current lap section")

	# Penalty is included in live official time.
	car.penalty = 2.0
	race.elapsed = 103.2
	race._update_lap_rank(car)
	_expect(int(race.hud.lap_rank._view["current_ms"]) == 5200, "penalty counts in the live lap time")
	car.penalty = 0.0

	# Crossing the line freezes on the completed lap's official final rank for a
	# moment (still in the first-lap pool), then rolls into the new lap live.
	car.penalty = 0.0
	car.last_lap = 5.2
	car.laps = 1
	car.lap_started_at = 103.25
	race.elapsed = 104.2
	car.progress = 1.5 * race.track.length
	race._update_lap_rank(car)
	_expect(race.hud.lap_rank._pool_first and bool(race.hud.lap_rank._view.get("finished_lap", false)),
		"finish hold shows the completed lap in the first-lap pool")
	_expect(int(race.hud.lap_rank._view["current_ms"]) == 5200
		and absf(float(race.hud.lap_rank._view["progress"]) - 1.0) < 0.001,
		"finish hold uses official last_lap at 100%")
	await create_timer(1.25).timeout
	race._update_lap_rank(car)
	_expect(not race.hud.lap_rank._pool_first
		and not bool(race.hud.lap_rank._view.get("finished_lap", false)),
		"after the hold the live view switches to the non-first-lap pool")
	_expect(int(race.hud.lap_rank._view.get("pool_size", -1)) == 6
		and int(race.hud.lap_rank._view.get("total", -1)) == 7,
		"non-first live total includes current lap (pool 6 + current)")
	_expect(int(race.hud.lap_rank._view.get("current_ms", -1)) == 950,
		"new lap live time starts from its own lap_started_at, got %s" % str(race.hud.lap_rank._view.get("current_ms")))

	# Pause menu settings toggle hides and stops computation, then resumes it.
	race._hud_action("settings")
	await process_frame
	var toggle: CheckButton = null
	for node in race.hud.overlay.find_children("*", "CheckButton", true, false):
		if (node as CheckButton).text == "显示圈速排名":
			toggle = node
			break
	_expect(toggle != null, "pause settings exposes 显示圈速排名")
	var settings_panel: PanelContainer = null
	for node in race.hud.overlay.find_children("*", "PanelContainer", true, false):
		settings_panel = node
		break
	_expect(settings_panel != null and settings_panel.get_global_rect().position.y >= 0.0
		and settings_panel.get_global_rect().end.y <= 720.5,
		"settings overlay still fits 1280x720, rect=%s" % (str(settings_panel.get_global_rect()) if settings_panel else "none"))
	if toggle != null:
		var previous_ms := int(race.hud.lap_rank._view["current_ms"])
		toggle.button_pressed = false
		await process_frame
		_expect(not game.profile.show_lap_rank and not race.hud.lap_rank.visible,
			"disabling hides the reel immediately")
		race.elapsed = 108.0
		car.progress = 1.8 * race.track.length
		race._lap_rank_force = true
		race._update_lap_rank(car)
		_expect(int(race.hud.lap_rank._view["current_ms"]) == previous_ms,
			"disabled reel performs no live comparison updates")
		toggle.button_pressed = true
		await process_frame
		_expect(game.profile.show_lap_rank and race.hud.lap_rank.visible,
			"re-enabling shows the reel again")
		race._update_lap_rank(car)
		_expect(int(race.hud.lap_rank._view["current_ms"]) == 4750,
			"re-enabled reel catches up on the current lap, got %d" % int(race.hud.lap_rank._view["current_ms"]))
	race.hud.clear_overlay()

	# Finished / non-running states hide the reel.
	race.stage = RoadRace.Stage.RESULTS
	race._update_lap_rank(car)
	_expect(not race.hud.lap_rank.visible, "reel hides once the race is no longer running")

	root.remove_child(game)
	game.queue_free()
	await process_frame
	await process_frame
	_restore(PROFILE_PATH, profile_backup)
	_restore(SETTINGS_PATH, settings_backup)
	ReplayStore.root_override = ""
	_wipe_root()

func _backup(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "bytes": PackedByteArray()}
	return {"exists": true, "bytes": FileAccess.get_file_as_bytes(path)}

func _restore(path: String, backup: Dictionary) -> void:
	if not bool(backup.get("exists", false)):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_buffer(backup["bytes"])
		f.close()
